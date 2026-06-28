import Foundation

/// Текст карточки для сравнения (front+back трактуются как одна сторона, как просил продукт).
public struct CardText: Identifiable, Sendable, Hashable {
    public let id: UUID
    public let front: String
    public let back: String
    public init(id: UUID, front: String, back: String) {
        self.id = id
        self.front = front
        self.back = back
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

    public static func tokens(_ text: String) -> Set<String> {
        let lowered = text.lowercased()
        let parts = lowered.split { !$0.isLetter && !$0.isNumber }
        return Set(parts.map(String.init).filter { $0.count >= 2 })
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
        let existingTokens = existing.map { (card: $0, tokens: tokens($0.front + " " + $0.back)) }
        var seenCandidates: [(card: CardText, tokens: Set<String>)] = []
        var matches: [DuplicateMatch] = []

        for candidate in candidates {
            let ct = tokens(candidate.front + " " + candidate.back)
            var best: DuplicateMatch?

            for other in existingTokens + seenCandidates {
                guard other.card.id != candidate.id else { continue }
                let sim = similarity(ct, other.tokens)
                if sim.score >= threshold, sim.score > (best?.score ?? 0) {
                    best = DuplicateMatch(candidate: candidate, match: other.card,
                                          score: sim.score, overlappingWords: sim.shared)
                }
            }
            if let best { matches.append(best) }
            seenCandidates.append((candidate, ct))
        }
        return matches.sorted { $0.score > $1.score }
    }
}
