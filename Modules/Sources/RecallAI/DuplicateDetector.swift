import Foundation

/// Текст карточки для сравнения.
///
/// `prompts`/`answers` сохраняют альтернативные языки и письменности отдельно:
/// совпадение English/Latinica не должно теряться только потому, что первое поле
/// карточки написано по-русски. Старые front/back-вызовы остаются совместимыми.
public struct CardText: Identifiable, Sendable, Hashable {
    public let id: UUID
    public let front: String
    public let back: String
    public let prompts: [String]
    public let answers: [String]

    public init(id: UUID, front: String, back: String) {
        self.id = id
        self.front = front
        self.back = back
        self.prompts = [front]
        self.answers = [back]
    }

    public init(id: UUID, prompts: [String], answers: [String]) {
        self.id = id
        self.prompts = prompts
        self.answers = answers
        self.front = prompts.joined(separator: "\n")
        self.back = answers.joined(separator: "\n")
    }
}

/// Найденное похожее: карточка-кандидат и максимально близкая к ней (существующая или другой кандидат).
public struct DuplicateMatch: Identifiable, Sendable {
    public let id: UUID                 // = candidate.id
    public let candidate: CardText
    public let match: CardText
    public let score: Double            // 0…1 (overlap coefficient)
    public let overlappingWords: [String]

    public init(candidate: CardText, match: CardText, score: Double, overlappingWords: [String]) {
        self.id = candidate.id
        self.candidate = candidate
        self.match = match
        self.score = score
        self.overlappingWords = overlappingWords
    }
}

/// Поиск почти-дубликатов по пересечению слов. Чистые функции — полностью тестируемо.
///
/// Сходство = overlap coefficient |A∩B| / min(|A|,|B|): чувствителен к тому, что
/// меньшая карточка целиком «содержится» в большей (типичный кейс дубля).
public enum DuplicateDetector {
    /// Порог по умолчанию, выше которого карточку стоит перепроверить.
    public static let defaultThreshold = 0.6

    /// Function words are weak evidence: without this guard, “Where is the bank?”
    /// and “Where is the station?” exceed the old 0.6 overlap threshold.
    private static let stopwords: Set<String> = [
        // English
        "a", "an", "am", "are", "at", "can", "could", "do", "does", "how",
        "in", "is", "of", "on", "please", "the", "to", "what", "where",
        // Russian
        "в", "во", "вы", "где", "да", "и", "или", "как", "к", "ко", "ли",
        "мне", "на", "что", "это", "я",
        // Serbian, both scripts
        "da", "gde", "je", "kako", "li", "molim", "šta", "sto",
        "где", "да", "је", "како", "ли", "молим", "шта",
    ]

    public static func tokens(_ text: String) -> Set<String> {
        let lowered = text
            .folding(options: [.caseInsensitive, .widthInsensitive], locale: .current)
            .lowercased()
        let parts = lowered.split { !$0.isLetter && !$0.isNumber }
        return Set(parts.map(String.init).filter {
            $0.count >= 2 && !stopwords.contains($0)
        })
    }

    public static func similarity(_ a: Set<String>, _ b: Set<String>) -> (score: Double, shared: [String]) {
        guard !a.isEmpty, !b.isEmpty else { return (0, []) }
        let shared = a.intersection(b)
        guard !shared.isEmpty else { return (0, []) }
        let score = Double(shared.count) / Double(min(a.count, b.count))
        return (score, Array(shared))
    }

    /// Для каждого кандидата ищет ближайшую карточку среди существующих и среди ранее
    /// рассмотренных кандидатов (чтобы ловить и внутренние дубли пачки). Возвращает только
    /// совпадения со score >= threshold, по убыванию score.
    public static func findDuplicates(
        candidates: [CardText],
        existing: [CardText],
        threshold: Double = defaultThreshold
    ) -> [DuplicateMatch] {
        let existingPrepared = existing.map(Prepared.init)
        var seenCandidates: [Prepared] = []
        var matches: [DuplicateMatch] = []

        for candidate in candidates {
            let preparedCandidate = Prepared(card: candidate)
            var best: DuplicateMatch?

            for other in existingPrepared + seenCandidates {
                guard other.card.id != candidate.id else { continue }
                let sim = comparison(preparedCandidate, other)
                if sim.score >= threshold, sim.score > (best?.score ?? 0) {
                    best = DuplicateMatch(candidate: candidate, match: other.card,
                                          score: sim.score, overlappingWords: sim.shared)
                }
            }
            if let best { matches.append(best) }
            seenCandidates.append(preparedCandidate)
        }
        return matches.sorted { $0.score > $1.score }
    }

    private static func comparison(
        _ candidate: Prepared,
        _ other: Prepared
    ) -> (score: Double, shared: [String]) {
        // Exact normalized content is decisive even for one-character cards,
        // which intentionally have no lexical tokens.
        if candidate.combined == other.combined,
           !candidate.combined.isEmpty {
            return (1, Array(candidate.tokens).sorted())
        }

        // Any exact prompt or answer variant catches multilingual duplicates
        // through a secondary language/script, not only through the first field.
        let exactVariants = candidate.variants.intersection(other.variants)
        if !exactVariants.isEmpty {
            return (1, Array(exactVariants).sorted())
        }

        return similarity(candidate.tokens, other.tokens)
    }

    private static func normalized(_ text: String) -> String {
        text
            .folding(options: [.caseInsensitive, .widthInsensitive], locale: .current)
            .lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .joined(separator: " ")
    }

    private struct Prepared {
        let card: CardText
        let combined: String
        let variants: Set<String>
        let tokens: Set<String>

        init(card: CardText) {
            self.card = card
            let rawVariants = card.prompts + card.answers
            self.variants = Set(rawVariants.map(normalized).filter { !$0.isEmpty })
            self.combined = normalized(rawVariants.joined(separator: "\n"))
            self.tokens = DuplicateDetector.tokens(rawVariants.joined(separator: "\n"))
        }
    }
}
