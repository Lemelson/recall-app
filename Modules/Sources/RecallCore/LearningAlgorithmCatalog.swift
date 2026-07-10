import Foundation

/// Витрина алгоритмов обучения для экрана «Choose learning algorithm».
///
/// Каталог намеренно отделён от `SchedulerRegistry`: он описывает ВСЕ алгоритмы,
/// которые видит пользователь (включая премиум-пресеты, реализация которых придёт
/// в фазе 2-3), тогда как реестр содержит только зарегистрированные реализации.
/// Доступность пресета = наличие его планировщика в реестре. Добавление нового
/// пресета — одна запись здесь + (для доступных) регистрация Scheduler.
public struct LearningAlgorithmPreset: Identifiable, Sendable, Equatable {
    public let id: SchedulerIdentifier
    public let title: String
    public let summary: String
    public let systemImage: String
    /// Базовое семейство-чип (напр. «Spaced repetition» у вариаций). nil — если пресет самодостаточен.
    public let baseFamily: String?
    /// Премиум-пресет (показывается с замком, пока недоступен).
    public let isPremium: Bool
    /// Рекомендованный дневной лимит новых карточек (nil — оставить лимит колоды как есть).
    public let recommendedNewCardsPerDay: Int?

    public init(
        id: SchedulerIdentifier,
        title: String,
        summary: String,
        systemImage: String,
        baseFamily: String? = nil,
        isPremium: Bool = false,
        recommendedNewCardsPerDay: Int? = nil
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.systemImage = systemImage
        self.baseFamily = baseFamily
        self.isPremium = isPremium
        self.recommendedNewCardsPerDay = recommendedNewCardsPerDay
    }

    /// Реализация зарегистрирована и пресет можно выбрать.
    public var isAvailable: Bool {
        SchedulerRegistry.shared.scheduler(for: id) != nil
    }

    /// Заблокирован для выбора (премиум либо ещё не реализован).
    public var isLocked: Bool { isPremium || !isAvailable }

    /// Текст рекомендации дневного лимита — общий для обоих пикеров,
    /// чтобы формулировки не расходились. ≥ 9999 значит «снять лимит» (Medical).
    public static func recommendedLimitText(_ limit: Int) -> String {
        limit >= 9_999 ? "Removes the daily new-card limit" : "Recommended: \(limit) new cards per day"
    }
}

public enum LearningAlgorithmCatalog {
    /// Порядок соответствует референсу: Fast review → General → вариации.
    public static let all: [LearningAlgorithmPreset] = [
        LearningAlgorithmPreset(
            id: .fastReview,
            title: "Fast review",
            summary: "Review cards without any schedules, just one-by-one. Cards are always available to study on demand, letting you refresh material at your own pace without following spaced repetition intervals.",
            systemImage: "rectangle.on.rectangle.angled"
        ),
        LearningAlgorithmPreset(
            id: .sm2,
            title: "General spaced repetition",
            summary: "An intelligent system that schedules reviews based on how well you remember each card. Easier cards appear less often, while challenging ones are shown more often—helping you learn efficiently and retain knowledge over the long term.",
            systemImage: "arrow.triangle.2.circlepath"
        ),
        LearningAlgorithmPreset(
            id: .fsrs,
            title: "Adaptive (FSRS)",
            summary: "The latest memory-model algorithm. It tracks how stable each card is in your memory and schedules the review for the exact moment you're about to forget — the same retention with noticeably fewer reviews than classic spaced repetition.",
            systemImage: "brain.head.profile",
            baseFamily: "Spaced repetition"
        ),
        LearningAlgorithmPreset(
            id: .language,
            title: "Language learning",
            summary: "A spaced repetition variation designed for learning new words. New cards are shown frequently at first, then reviewed at longer intervals to help you remember them long term.",
            systemImage: "character.book.closed.fill",
            baseFamily: "Spaced repetition"
        ),
        LearningAlgorithmPreset(
            id: .medical,
            title: "Medical learning",
            summary: "This spaced repetition preset is based on techniques used by top-performing medical students. It removes daily limits and avoids over-repeating cards, helping you cover large volumes of material efficiently in the short term.",
            systemImage: "cross.case.fill",
            baseFamily: "Spaced repetition",
            recommendedNewCardsPerDay: 9_999
        ),
        LearningAlgorithmPreset(
            id: .math,
            title: "Problem solving",
            summary: "Built for math and other exact sciences where every review means re-deriving a solution. Fewer, further-spaced repetitions: a quick check right away, re-solve the problem the next day, then growing intervals.",
            systemImage: "function",
            baseFamily: "Spaced repetition",
            recommendedNewCardsPerDay: 10
        ),
    ]

    public static func preset(for id: SchedulerIdentifier) -> LearningAlgorithmPreset? {
        all.first { $0.id == id }
    }
}
