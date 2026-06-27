import Foundation

/// Направление повторения карточки. Reverse-карточка имеет два состояния.
public enum ReviewDirection: String, Codable, Sendable, Hashable, CaseIterable {
    case forward
    case reverse
}

/// Состояние изучения, общее для всех алгоритмов (используется в UI:
/// «Not studied / Learning / Mastered»). Конкретные алгоритмы решают,
/// когда карточка переходит между состояниями.
public enum CardLearningState: String, Codable, Sendable, Hashable, CaseIterable {
    case notStudied
    case learning
    case review
    case mastered

    /// Группировка для счётчиков в деталке колоды (3 корзины как в референсе).
    public enum Bucket: String, Sendable, CaseIterable {
        case notStudied
        case learning
        case mastered
    }

    public var bucket: Bucket {
        switch self {
        case .notStudied:       return .notStudied
        case .learning, .review: return .learning
        case .mastered:         return .mastered
        }
    }
}

/// Чистый value-снимок состояния повторения, на котором работают планировщики.
///
/// Намеренно отделён от SwiftData-модели `ReviewState`: алгоритмы остаются
/// чистыми функциями над значениями и тестируются без БД и симулятора.
/// Persistence отвечает за маппинг @Model <-> snapshot.
public struct ReviewStateSnapshot: Sendable, Equatable, Codable {
    public var state: CardLearningState
    public var dueDate: Date

    // Общие поля алгоритмов SM-2 / FSRS.
    public var interval: TimeInterval     // текущий запланированный интервал, сек
    public var easeFactor: Double         // «лёгкость» (SM-2 стартует с 2.5)
    public var repetitions: Int           // успешных повторений подряд
    public var lapses: Int                // сколько раз забыли (Again в review)
    public var lastReviewedAt: Date?

    /// Произвольное числовое состояние под конкретный алгоритм
    /// (напр. SM-2 хранит здесь индекс learning-шага). Сериализуется в JSON.
    public var schedulerState: [String: Double]

    public init(
        state: CardLearningState = .notStudied,
        dueDate: Date,
        interval: TimeInterval = 0,
        easeFactor: Double = 2.5,
        repetitions: Int = 0,
        lapses: Int = 0,
        lastReviewedAt: Date? = nil,
        schedulerState: [String: Double] = [:]
    ) {
        self.state = state
        self.dueDate = dueDate
        self.interval = interval
        self.easeFactor = easeFactor
        self.repetitions = repetitions
        self.lapses = lapses
        self.lastReviewedAt = lastReviewedAt
        self.schedulerState = schedulerState
    }
}
