import Foundation
import SwiftData
import RecallCore

/// Состояние повторения по одному «направлению» карточки (forward/reverse).
///
/// `deckID` и `isSuspended` денормализованы из карточки/колоды, чтобы горячий
/// запрос «карточки на сегодня» был простым предикатом по индексированным
/// примитивам, без обхода связей (важно для тысяч карточек).
@Model
public final class ReviewState {
    #Index<ReviewState>([\.dueDate], [\.deckID, \.dueDate], [\.deckID, \.stateRaw])

    public var id: UUID = UUID()

    public var directionRaw: String = ReviewDirection.forward.rawValue
    public var stateRaw: String = CardLearningState.notStudied.rawValue
    public var dueDate: Date = Date.now

    public var interval: Double = 0          // секунды
    public var easeFactor: Double = 2.5
    public var repetitions: Int = 0
    public var lapses: Int = 0
    public var lastReviewedAt: Date?

    private var schedulerStateData: Data = Data()

    // Денормализованные поля для запросов:
    public var deckID: UUID = UUID()
    public var isSuspended: Bool = false

    public var card: Card?

    public init(
        id: UUID = UUID(),
        direction: ReviewDirection,
        deckID: UUID,
        snapshot: ReviewStateSnapshot
    ) {
        self.id = id
        self.directionRaw = direction.rawValue
        self.deckID = deckID
        apply(snapshot)
    }

    // MARK: Типизированные аксессоры

    public var direction: ReviewDirection {
        get { ReviewDirection(rawValue: directionRaw) ?? .forward }
        set { directionRaw = newValue.rawValue }
    }

    public var state: CardLearningState {
        get { CardLearningState(rawValue: stateRaw) ?? .notStudied }
        set { stateRaw = newValue.rawValue }
    }

    public var schedulerState: [String: Double] {
        get { (try? JSONDecoder().decode([String: Double].self, from: schedulerStateData)) ?? [:] }
        set { schedulerStateData = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }

    // MARK: Маппинг <-> доменный снимок

    public var snapshot: ReviewStateSnapshot {
        ReviewStateSnapshot(
            state: state,
            dueDate: dueDate,
            interval: interval,
            easeFactor: easeFactor,
            repetitions: repetitions,
            lapses: lapses,
            lastReviewedAt: lastReviewedAt,
            schedulerState: schedulerState
        )
    }

    public func apply(_ snapshot: ReviewStateSnapshot) {
        state = snapshot.state
        dueDate = snapshot.dueDate
        interval = snapshot.interval
        easeFactor = snapshot.easeFactor
        repetitions = snapshot.repetitions
        lapses = snapshot.lapses
        lastReviewedAt = snapshot.lastReviewedAt
        schedulerState = snapshot.schedulerState
    }
}
