import Foundation

/// Сгенерированная карточка (front/back — два основных поля шаблона).
/// `back` может быть многострочным (перевод + произношение для языковых колод).
public struct GeneratedCard: Identifiable, Sendable, Hashable {
    public let id: UUID
    public var front: String
    public var back: String
    public init(id: UUID = UUID(), front: String, back: String) {
        self.id = id
        self.front = front
        self.back = back
    }
}

public struct CardGenerationResult: Sendable {
    public let cards: [GeneratedCard]
    public let usage: AIUsageStat
}

/// Запрос на генерацию карточек.
public struct CardGenerationRequest: Sendable {
    public enum Mode: Sendable {
        case prompt(String)        // «Я учу сербский, сделай 50 базовых фраз»
        case sourceText(String)    // вставленный текст для нарезки на карточки
    }
    public var mode: Mode
    public var desiredCount: Int
    public var frontFieldName: String
    public var backFieldName: String
    /// Существующие лицевые стороны — модель старается их не дублировать.
    public var existingFronts: [String]

    public init(mode: Mode, desiredCount: Int = 20,
                frontFieldName: String = "Front", backFieldName: String = "Back",
                existingFronts: [String] = []) {
        self.mode = mode
        self.desiredCount = max(1, min(desiredCount, 100))
        self.frontFieldName = frontFieldName
        self.backFieldName = backFieldName
        self.existingFronts = existingFronts
    }
}

/// Генерация карточек через DeepSeek (reasoning effort из конфигурации, ответ в JSON).
public struct CardGenerationService: Sendable {
    private let client: OpenRouterClient

    public init(client: OpenRouterClient = OpenRouterClient()) {
        self.client = client
    }

    public func generate(_ request: CardGenerationRequest) async throws -> CardGenerationResult {
        let result = try await client.chatJSON(
            system: AIPrompts.system(front: request.frontFieldName, back: request.backFieldName),
            user: AIPrompts.user(for: request)
        )
        let cards = try AIPrompts.parseCards(from: result.content)
        return CardGenerationResult(cards: cards, usage: result.usage)
    }
}

/// Промпты и парсинг JSON-ответа. Выделено отдельно — чисто тестируется.
public enum AIPrompts {
    public static func system(front: String, back: String) -> String {
        """
        You are an expert flashcard author for a spaced-repetition app. You write atomic, \
        high-quality cards that are unambiguous and easy to recall.

        Rules:
        - Each card has two sides: "\(front)" (the prompt) and "\(back)" (the answer).
        - Keep each card focused on ONE fact. Split compound facts into separate cards.
        - Never produce two cards that test the same thing. Avoid duplicates.
        - If the request is LANGUAGE learning, put the target-language text on "\(front)" and on \
          "\(back)" put, on separate lines: (1) the translation in the learner's native language, \
          (2) a pronunciation hint in square brackets approximating the sounds using the learner's \
          native alphabet. Example back: "How do I get to…?\\n[KA-ko da STIG-nem do]".
        - Match the language and script the user is studying. Preserve correct diacritics.
        - Respond with ONLY valid minified JSON, no prose, no markdown fences, in exactly this shape:
          {"cards":[{"front":"...","back":"..."}]}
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
        if !request.existingFronts.isEmpty {
            let sample = request.existingFronts.prefix(40).joined(separator: " | ")
            lines.append("Avoid duplicating these existing card fronts: \(sample)")
        }
        return lines.joined(separator: "\n")
    }

    /// Парсит JSON-ответ модели в карточки. Терпим к обёрткам/markdown-фенсам.
    public static func parseCards(from content: String) throws -> [GeneratedCard] {
        let json = stripFences(content)
        guard let data = json.data(using: .utf8) else { throw AIError.decoding("not utf8") }
        let payload: CardsPayload
        do { payload = try JSONDecoder().decode(CardsPayload.self, from: data) }
        catch { throw AIError.decoding(String(describing: error)) }

        let cards = payload.cards.compactMap { row -> GeneratedCard? in
            let f = row.front.trimmingCharacters(in: .whitespacesAndNewlines)
            let b = row.back.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !f.isEmpty, !b.isEmpty else { return nil }
            return GeneratedCard(front: f, back: b)
        }
        guard !cards.isEmpty else { throw AIError.empty }
        return cards
    }

    /// Убирает ```json … ``` обёртки, если модель их добавила.
    static func stripFences(_ text: String) -> String {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasPrefix("```") {
            if let firstNewline = t.firstIndex(of: "\n") { t = String(t[t.index(after: firstNewline)...]) }
            if let fenceRange = t.range(of: "```", options: .backwards) { t = String(t[..<fenceRange.lowerBound]) }
        }
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private struct CardsPayload: Decodable {
        struct Row: Decodable { let front: String; let back: String }
        let cards: [Row]
    }
}
