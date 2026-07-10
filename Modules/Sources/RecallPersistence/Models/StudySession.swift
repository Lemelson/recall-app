import Foundation
import SwiftData
import RecallCore

/// Учебная сессия по колоде. Завершается экраном итогов.
@Model
public final class StudySession {
    public var id: UUID = UUID()
    public var deckID: UUID = UUID()
    public var startedAt: Date = Date.now
    public var endedAt: Date?
    public var cardsReviewed: Int = 0
    public var cardsLearned: Int = 0     // выпущено в review/mastered за сессию

    public var deck: Deck?

    public init(id: UUID = UUID(), deckID: UUID, startedAt: Date = .now) {
        self.id = id
        self.deckID = deckID
        self.startedAt = startedAt
    }
}

/// Лог одного ответа. Источник правды для статистики и будущей калибровки FSRS.
@Model
public final class ReviewLog {
    #Index<ReviewLog>([\.timestamp], [\.deckID, \.timestamp], [\.cardID])

    public var id: UUID = UUID()
    public var cardID: UUID = UUID()
    public var deckID: UUID = UUID()
    public var reviewStateID: UUID?
    public var sessionID: UUID?

    public var ratingRaw: String = Rating.good.rawValue
    public var directionRaw: String = ReviewDirection.forward.rawValue
    /// Состояние ДО оценки: notStudied == «введение новой карточки». По этому полю
    /// считаются дневные лимиты (новые/повторы) — без эвристик по интервалу.
    public var stateBeforeRaw: String = CardLearningState.notStudied.rawValue
    public var timestamp: Date = Date.now
    public var intervalBefore: Double = 0
    public var intervalAfter: Double = 0
    public var responseTimeMs: Int = 0

    public init(
        cardID: UUID,
        deckID: UUID,
        reviewStateID: UUID?,
        sessionID: UUID?,
        rating: Rating,
        direction: ReviewDirection,
        stateBefore: CardLearningState,
        timestamp: Date = .now,
        intervalBefore: Double,
        intervalAfter: Double,
        responseTimeMs: Int
    ) {
        self.cardID = cardID
        self.deckID = deckID
        self.reviewStateID = reviewStateID
        self.sessionID = sessionID
        self.ratingRaw = rating.rawValue
        self.directionRaw = direction.rawValue
        self.stateBeforeRaw = stateBefore.rawValue
        self.timestamp = timestamp
        self.intervalBefore = intervalBefore
        self.intervalAfter = intervalAfter
        self.responseTimeMs = responseTimeMs
    }

    public var rating: Rating {
        get { Rating(rawValue: ratingRaw) ?? .good }
        set { ratingRaw = newValue.rawValue }
    }

    public var stateBefore: CardLearningState {
        get { CardLearningState(rawValue: stateBeforeRaw) ?? .notStudied }
        set { stateBeforeRaw = newValue.rawValue }
    }
}
