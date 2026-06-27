import Foundation
import SwiftData
import RecallCore

/// Движок учёбы поверх SwiftData: считает «карточки на сегодня», строит очередь
/// и применяет оценки через активный `Scheduler` колоды. Не знает деталей алгоритма.
@MainActor
public struct SchedulingService {
    private let context: ModelContext
    private let schedulers: SchedulerRegistry

    public init(context: ModelContext, schedulers: SchedulerRegistry = .shared) {
        self.context = context
        self.schedulers = schedulers
    }

    // MARK: Статистика

    public func statistics(for deck: Deck, now: Date = .now) -> DeckStatistics {
        let id = deck.id
        let notStudiedRaw = CardLearningState.notStudied.rawValue
        let learningRaw = CardLearningState.learning.rawValue
        let reviewRaw = CardLearningState.review.rawValue
        let masteredRaw = CardLearningState.mastered.rawValue

        let total = (try? context.fetchCount(FetchDescriptor<ReviewState>(
            predicate: #Predicate { $0.deckID == id }))) ?? 0
        let notStudied = count(deckID: id, stateRaw: notStudiedRaw)
        let learningOnly = count(deckID: id, stateRaw: learningRaw)
        let reviewOnly = count(deckID: id, stateRaw: reviewRaw)
        let mastered = count(deckID: id, stateRaw: masteredRaw)

        // Очередь на сегодня.
        let todayLearning = (try? context.fetchCount(FetchDescriptor<ReviewState>(
            predicate: #Predicate {
                $0.deckID == id && !$0.isSuspended && $0.stateRaw == learningRaw && $0.dueDate <= now
            }))) ?? 0
        let todayReview = (try? context.fetchCount(FetchDescriptor<ReviewState>(
            predicate: #Predicate {
                $0.deckID == id && !$0.isSuspended && $0.dueDate <= now
                    && ($0.stateRaw == reviewRaw || $0.stateRaw == masteredRaw)
            }))) ?? 0
        let todayNew = availableNewCount(deckID: id, limit: deck.newCardsPerDayLimit, notStudiedTotal: notStudied, now: now)

        return DeckStatistics(
            totalCards: total,
            notStudied: notStudied,
            learning: learningOnly + reviewOnly,
            mastered: mastered,
            todayNew: todayNew,
            todayLearning: todayLearning,
            todayReview: todayReview
        )
    }

    private func count(deckID id: UUID, stateRaw: String) -> Int {
        (try? context.fetchCount(FetchDescriptor<ReviewState>(
            predicate: #Predicate { $0.deckID == id && $0.stateRaw == stateRaw }))) ?? 0
    }

    /// Сколько новых карточек ещё можно показать сегодня (лимит минус уже введённые).
    private func availableNewCount(deckID id: UUID, limit: Int, notStudiedTotal: Int, now: Date) -> Int {
        guard limit > 0 else { return 0 }   // лимит 0 → новые карточки сегодня не вводим
        let startOfDay = Calendar.current.startOfDay(for: now)
        // Первый показ новой карточки логируется с intervalBefore == 0.
        let introducedToday = (try? context.fetchCount(FetchDescriptor<ReviewLog>(
            predicate: #Predicate { $0.deckID == id && $0.timestamp >= startOfDay && $0.intervalBefore == 0 }))) ?? 0
        let remaining = max(0, limit - introducedToday)
        return min(remaining, notStudiedTotal)
    }

    // MARK: Очередь на сегодня

    /// Упорядоченная очередь состояний к показу: сперва learning (по времени),
    /// затем review, затем новые (в пределах дневного лимита).
    public func todayQueue(for deck: Deck, now: Date = .now) -> [ReviewState] {
        let id = deck.id
        let notStudiedRaw = CardLearningState.notStudied.rawValue
        let learningRaw = CardLearningState.learning.rawValue
        let reviewRaw = CardLearningState.review.rawValue
        let masteredRaw = CardLearningState.mastered.rawValue

        let learning = fetch(FetchDescriptor<ReviewState>(
            predicate: #Predicate {
                $0.deckID == id && !$0.isSuspended && $0.stateRaw == learningRaw && $0.dueDate <= now
            },
            sortBy: [SortDescriptor(\.dueDate)]
        ))
        let review = fetch(FetchDescriptor<ReviewState>(
            predicate: #Predicate {
                $0.deckID == id && !$0.isSuspended && $0.dueDate <= now
                    && ($0.stateRaw == reviewRaw || $0.stateRaw == masteredRaw)
            },
            sortBy: [SortDescriptor(\.dueDate)]
        ))

        let notStudiedTotal = count(deckID: id, stateRaw: notStudiedRaw)
        let newAllowance = availableNewCount(deckID: id, limit: deck.newCardsPerDayLimit, notStudiedTotal: notStudiedTotal, now: now)
        var newDescriptor = FetchDescriptor<ReviewState>(
            predicate: #Predicate { $0.deckID == id && !$0.isSuspended && $0.stateRaw == notStudiedRaw },
            sortBy: [SortDescriptor(\.dueDate)]
        )
        newDescriptor.fetchLimit = newAllowance
        let news = newAllowance > 0 ? fetch(newDescriptor) : []

        return learning + review + news
    }

    private func fetch(_ descriptor: FetchDescriptor<ReviewState>) -> [ReviewState] {
        (try? context.fetch(descriptor)) ?? []
    }

    // MARK: Применение оценки

    /// Применяет оценку: обновляет состояние через Scheduler, пишет лог, обновляет сессию.
    /// Возвращает созданный лог — движок учёбы использует его для undo.
    @discardableResult
    public func grade(
        _ reviewState: ReviewState,
        rating: Rating,
        in deck: Deck,
        session: StudySession?,
        responseTimeMs: Int = 0,
        now: Date = .now
    ) throws -> ReviewLog {
        let scheduler = schedulers.schedulerOrDefault(for: deck.schedulerType)
        let config = deck.schedulerConfig.values.isEmpty ? scheduler.defaultConfig : deck.schedulerConfig

        let before = reviewState.snapshot
        let after = scheduler.apply(rating: rating, to: before, config: config, now: now)
        reviewState.apply(after)

        let log = ReviewLog(
            cardID: reviewState.card?.id ?? UUID(),
            deckID: deck.id,
            reviewStateID: reviewState.id,
            sessionID: session?.id,
            rating: rating,
            direction: reviewState.direction,
            timestamp: now,
            intervalBefore: before.interval,
            intervalAfter: after.interval,
            responseTimeMs: responseTimeMs
        )
        context.insert(log)

        if let session {
            session.cardsReviewed += 1
            let wasLearning = before.state == .notStudied || before.state == .learning
            let nowGraduated = after.state == .review || after.state == .mastered
            if wasLearning && nowGraduated { session.cardsLearned += 1 }
        }

        try context.save()
        return log
    }

    public func previewIntervals(for reviewState: ReviewState, in deck: Deck, now: Date = .now) -> [Rating: TimeInterval] {
        let scheduler = schedulers.schedulerOrDefault(for: deck.schedulerType)
        let config = deck.schedulerConfig.values.isEmpty ? scheduler.defaultConfig : deck.schedulerConfig
        return scheduler.previewIntervals(for: reviewState.snapshot, config: config, now: now)
    }

    // MARK: Сессии

    @discardableResult
    public func startSession(for deck: Deck, now: Date = .now) throws -> StudySession {
        let session = StudySession(deckID: deck.id, startedAt: now)
        session.deck = deck
        context.insert(session)
        try context.save()
        return session
    }

    public func endSession(_ session: StudySession, now: Date = .now) throws {
        session.endedAt = now
        try context.save()
    }
}
