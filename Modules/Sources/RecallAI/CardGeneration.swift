import Foundation
import RecallCore

public typealias GenerationField = FieldDefinition

/// Generated card values keyed by the destination NoteType field keys.
public struct GeneratedCard: Identifiable, Sendable, Hashable {
    public let id: UUID
    public var fields: [String: String]

    public init(id: UUID = UUID(), fields: [String: String]) {
        self.id = id
        self.fields = fields
    }

    /// Compatibility convenience for Basic cards and duplicate-review tests.
    public init(id: UUID = UUID(), front: String, back: String) {
        self.init(id: id, fields: ["front": front, "back": back])
    }

    public var front: String { fields["front"] ?? "" }
    public var back: String { fields["back"] ?? "" }
}

public struct CardGenerationResult: Sendable {
    public let cards: [GeneratedCard]
    public let usage: AIUsageStat
}

public struct CardGenerationRequest: Sendable {
    public enum Mode: Sendable {
        case prompt(String)
        case sourceText(String)
    }

    public var mode: Mode
    public var desiredCount: Int
    public var fields: [GenerationField]
    public var existingPrompts: [String]

    public init(
        mode: Mode,
        desiredCount: Int = 20,
        fields: [GenerationField],
        existingPrompts: [String] = []
    ) {
        self.mode = mode
        self.desiredCount = max(1, min(desiredCount, 100))
        self.fields = fields
        self.existingPrompts = existingPrompts
    }

    /// Backward-compatible Basic-card initializer.
    public init(
        mode: Mode,
        desiredCount: Int = 20,
        frontFieldName: String = "Front",
        backFieldName: String = "Back",
        existingFronts: [String] = []
    ) {
        self.init(
            mode: mode,
            desiredCount: desiredCount,
            fields: [
                GenerationField(key: "front", displayName: frontFieldName, isRequired: true),
                GenerationField(key: "back", displayName: backFieldName, isRequired: true),
            ],
            existingPrompts: existingFronts
        )
    }
}

public struct CardGenerationService: Sendable {
    private let client: OpenRouterClient

    public init(client: OpenRouterClient = OpenRouterClient()) {
        self.client = client
    }

    public func generate(_ request: CardGenerationRequest) async throws -> CardGenerationResult {
        let result = try await client.chatJSON(
            system: AIPrompts.system(fields: request.fields),
            user: AIPrompts.user(for: request),
            fields: request.fields
        )
        let cards = try AIPrompts.parseCards(from: result.content, fields: request.fields)
        return CardGenerationResult(cards: cards, usage: result.usage)
    }
}

public enum AIPrompts {
    public static func system(front: String, back: String) -> String {
        system(fields: [
            GenerationField(key: "front", displayName: front, isRequired: true),
            GenerationField(key: "back", displayName: back, isRequired: true),
        ])
    }

    public static func system(fields: [GenerationField]) -> String {
        let fieldLines = fields.map { field in
            let required = field.isRequired ? "required" : "optional"
            let hint = field.placeholder.map { "; expected content: \($0)" } ?? ""
            return "- \(field.key): \(field.displayName) (\(required)\(hint))"
        }.joined(separator: "\n")
        let shape = fields.map { "\"\($0.key)\":\"...\"" }.joined(separator: ",")
        let serbianRules = isSerbianTravel(fields) ? """

        Serbian travel-card requirements:
        - Fill all six fields: Russian meaning, English meaning, accurate Serbian Cyrillic, \
          matching Serbian Latinica, pronunciation, and practical usage/context.
        - Write usage/context in Russian, the primary learner language; use English only in cueEN.
        - Pronunciation is a phonetic reading of the Serbian sounds in Russian Cyrillic. \
          Never translate the meaning into Russian. Example: Serbian "Молим вас, поновите." → \
          pronunciation "Мо́лим вас, понови́те." Mark every stressed word with the Unicode \
          combining acute accent U+0301. Do not merely copy the unmarked Serbian Cyrillic field.
        - Cyrillic and Latinica must express exactly the same Serbian phrase.
        """ : ""

        return """
        You are an expert flashcard author for a spaced-repetition app. Write atomic, unambiguous cards.

        Destination fields:
        \(fieldLines)

        Rules:
        - Fill every required field. Fill optional fields whenever the requested information exists.
        - Never produce two cards that test the same thing.
        - For language learning, preserve correct native spelling and diacritics. If separate Cyrillic and Latin fields exist, write the same Serbian phrase accurately in both scripts. A pronunciation field is a short learner-friendly reading hint, not a translation.
        - Keep usage notes short and practical.
        - Safe inline Markdown is allowed inside string values only: **bold**, _italic_, and \
          ***bold italic***. Use it sparingly to emphasize the most useful fragments.
        - No outer Markdown fences and no HTML.
        \(serbianRules)
        - Respond with ONLY valid minified JSON, no surrounding prose, exactly in this shape:
          {"cards":[{"fields":{\(shape)}}]}
        """
    }

    public static func user(for request: CardGenerationRequest) -> String {
        var lines: [String] = []
        switch request.mode {
        case .prompt(let instruction):
            lines.append("Create up to \(request.desiredCount) flashcards.")
            lines.append("Request: \(instruction)")
        case .sourceText(let text):
            lines.append("Convert the following notes/text into up to \(request.desiredCount) flashcards.")
            lines.append("Extract the key facts; do not copy the text verbatim.")
            lines.append("---\n\(text)\n---")
        }
        if !request.existingPrompts.isEmpty {
            lines.append("Avoid duplicating these existing prompts: \(request.existingPrompts.prefix(40).joined(separator: " | "))")
        }
        return lines.joined(separator: "\n")
    }

    public static func parseCards(from content: String) throws -> [GeneratedCard] {
        try parseCards(
            from: content,
            fields: [
                GenerationField(key: "front", displayName: "Front", isRequired: true),
                GenerationField(key: "back", displayName: "Back", isRequired: true),
            ],
            allowsOuterFences: true
        )
    }

    public static func parseCards(from content: String, fields: [GenerationField]) throws -> [GeneratedCard] {
        try parseCards(from: content, fields: fields, allowsOuterFences: false)
    }

    private static func parseCards(
        from content: String,
        fields: [GenerationField],
        allowsOuterFences: Bool
    ) throws -> [GeneratedCard] {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        if !allowsOuterFences, trimmed.hasPrefix("```") {
            throw AIError.decoding("Outer Markdown fences are not allowed.")
        }
        let json = allowsOuterFences ? stripFences(trimmed) : trimmed
        guard let data = json.data(using: .utf8) else { throw AIError.decoding("not utf8") }
        let payload: CardsPayload
        do { payload = try JSONDecoder().decode(CardsPayload.self, from: data) }
        catch { throw AIError.decoding(String(describing: error)) }

        let knownKeys = Set(fields.map(\.key))
        let requiredKeys = fields.filter(\.isRequired).map(\.key)
        guard !payload.cards.isEmpty else { throw AIError.empty }

        var cards: [GeneratedCard] = []
        cards.reserveCapacity(payload.cards.count)
        for (offset, row) in payload.cards.enumerated() {
            let cardNumber = offset + 1
            var source = row.fields ?? [:]
            // Accept the old two-key response during a rolling app/model upgrade.
            if source.isEmpty, fields.count >= 2, let front = row.front, let back = row.back {
                source[fields[0].key] = front
                source[fields[1].key] = back
            }
            let cleaned = source.reduce(into: [String: String]()) { result, pair in
                guard knownKeys.contains(pair.key) else { return }
                let value = pair.value.trimmingCharacters(in: .whitespacesAndNewlines)
                if !value.isEmpty { result[pair.key] = value }
            }
            if let missing = requiredKeys.first(where: { cleaned[$0]?.isEmpty != false }) {
                throw AIError.invalidCard(index: cardNumber, reason: "missing required field “\(missing)”")
            }
            if let htmlField = cleaned.first(where: { containsHTML($0.value) })?.key {
                throw AIError.invalidCard(index: cardNumber, reason: "HTML is not allowed in field “\(htmlField)”")
            }
            if isSerbianTravel(fields) {
                try validateSerbianTravel(cleaned, cardNumber: cardNumber)
            }
            cards.append(GeneratedCard(fields: cleaned))
        }
        return cards
    }

    static func stripFences(_ text: String) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if result.hasPrefix("```") {
            if let firstNewline = result.firstIndex(of: "\n") {
                result = String(result[result.index(after: firstNewline)...])
            }
            if let fence = result.range(of: "```", options: .backwards) {
                result = String(result[..<fence.lowerBound])
            }
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private struct CardsPayload: Decodable {
        struct Row: Decodable {
            let fields: [String: String]?
            let front: String?
            let back: String?
        }
        let cards: [Row]
    }

    private static let serbianTravelFieldKeys: Set<String> = [
        "cueRU", "cueEN", "serbianCyrillic", "serbianLatin", "pronunciation", "usage",
    ]

    private static func isSerbianTravel(_ fields: [GenerationField]) -> Bool {
        Set(fields.map(\.key)) == serbianTravelFieldKeys
    }

    private static func validateSerbianTravel(
        _ values: [String: String],
        cardNumber: Int
    ) throws {
        let pronunciation = values["pronunciation"] ?? ""
        let hasCyrillic = pronunciation.unicodeScalars.contains { scalar in
            (0x0400...0x052F).contains(Int(scalar.value))
        }
        guard hasCyrillic else {
            throw AIError.invalidCard(
                index: cardNumber,
                reason: "pronunciation must be a learner-friendly Russian Cyrillic reading hint"
            )
        }
        guard pronunciation.unicodeScalars.contains(where: { $0.value == 0x0301 }) else {
            throw AIError.invalidCard(
                index: cardNumber,
                reason: "pronunciation must include a marked stress using the combining acute accent"
            )
        }
        let russianCue = values["cueRU"] ?? ""
        let serbianCyrillic = values["serbianCyrillic"] ?? ""
        if comparableText(pronunciation) == comparableText(russianCue),
           comparableText(serbianCyrillic) != comparableText(russianCue) {
            throw AIError.invalidCard(
                index: cardNumber,
                reason: "pronunciation must represent Serbian sounds, not repeat the Russian translation"
            )
        }
    }

    private static func comparableText(_ value: String) -> String {
        value.decomposedStringWithCanonicalMapping.unicodeScalars.compactMap { scalar in
            guard scalar.value != 0x0301 else { return nil }
            return CharacterSet.alphanumerics.contains(scalar) ? String(scalar) : nil
        }
        .joined()
        .lowercased()
    }

    private static func containsHTML(_ value: String) -> Bool {
        value.range(
            of: #"</?[A-Za-z][^>]*>"#,
            options: .regularExpression
        ) != nil
    }
}
