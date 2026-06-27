import Foundation

/// Сводка по колоде для деталки и списка. Sendable value-тип — можно отдавать из сервиса.
public struct DeckStatistics: Sendable, Equatable {
    // Всего по колоде (корзины состояний).
    public var totalCards: Int
    public var notStudied: Int
    public var learning: Int     // learning + review
    public var mastered: Int

    // «Cards for today» — разбивка очереди на сегодня.
    public var todayNew: Int
    public var todayLearning: Int
    public var todayReview: Int

    public var todayTotal: Int { todayNew + todayLearning + todayReview }

    public static let empty = DeckStatistics(
        totalCards: 0, notStudied: 0, learning: 0, mastered: 0,
        todayNew: 0, todayLearning: 0, todayReview: 0
    )

    public init(
        totalCards: Int, notStudied: Int, learning: Int, mastered: Int,
        todayNew: Int, todayLearning: Int, todayReview: Int
    ) {
        self.totalCards = totalCards
        self.notStudied = notStudied
        self.learning = learning
        self.mastered = mastered
        self.todayNew = todayNew
        self.todayLearning = todayLearning
        self.todayReview = todayReview
    }
}
