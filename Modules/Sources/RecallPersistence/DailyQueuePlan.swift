import Foundation

/// Дневной план очереди: сколько ReviewState показать в каждом сегменте.
/// Чистая арифметика лимитов, отделённая от SwiftData: статистика и очередь
/// строятся по ОДНОМУ плану, поэтому «N cards for today» в UI всегда совпадает
/// с тем, что реально покажет сессия. Считается по состояниям (направлениям),
/// не по карточкам — reverse-карточка даёт два независимых состояния.
public struct DailyQueuePlan: Sendable, Equatable {
    public var learning: Int
    public var review: Int
    public var new: Int

    /// - Parameters:
    ///   - dueLearning/dueReview/notStudied: доступные (не suspended) состояния.
    ///   - newLimit: 0 — новые сегодня не вводим вовсе.
    ///   - introducedToday: сегодняшние ответы со stateBefore == notStudied.
    ///   - reviewLimit: 0 — повторы без лимита.
    ///   - reviewsDoneToday: сегодняшние ответы по не-новым состояниям.
    public init(
        dueLearning: Int,
        dueReview: Int,
        notStudied: Int,
        newLimit: Int,
        introducedToday: Int,
        reviewLimit: Int,
        reviewsDoneToday: Int
    ) {
        learning = max(0, dueLearning)
        review = reviewLimit > 0
            ? min(max(0, dueReview), max(0, reviewLimit - reviewsDoneToday))
            : max(0, dueReview)
        new = newLimit > 0
            ? min(max(0, notStudied), max(0, newLimit - introducedToday))
            : 0
    }

    public var total: Int { learning + review + new }

    /// Пустой план — для колод, исключённых из учёбы (архив).
    public static let none = DailyQueuePlan(
        dueLearning: 0, dueReview: 0, notStudied: 0,
        newLimit: 0, introducedToday: 0, reviewLimit: 0, reviewsDoneToday: 0
    )
}
