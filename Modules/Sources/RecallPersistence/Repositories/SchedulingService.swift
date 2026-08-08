import Foundation
import SwiftData
import RecallCore
import os

/// Движок учёбы поверх SwiftData: считает «карточки на сегодня», строит очередь
/// и применяет оценки через активный `Scheduler` колоды. Не знает деталей алгоритма.
@MainActor
public struct SchedulingService {
    /// Read-пути возвращают дефолты (очередь обязана строиться) — ошибки сюда.
    private static let log = Logger(subsystem: "com.recall.app", category: "scheduling")

    private let context: ModelContext
    private let schedulers: SchedulerRegistry

    public init(context: ModelContext, schedulers: SchedulerRegistry = .shared) {
        self.context = context
        self.schedulers = schedulers
    }

    // MARK: Статистика

    public func statistics(for deck: Deck, now: Date = .now) -> DeckStatistics {
        // Состав колоды считаем ПОКАРТОЧНО (по основному — forward — направлению),
        // чтобы сумма плиток совпадала с deck.cards.count. Reverse-направление даёт
        // второе ReviewState, поэтому пофактовый счёт состояний завышал бы числа.
        let total = deck.cards.count
        var notStudied = 0, learning = 0, mastered = 0
        for card in deck.cards {
            switch primaryBucket(of: card) {
            case .notStudied: notStudied += 1
            case .learning:   learning += 1
            case .mastered:   mastered += 1
            }
        }

        // «Cards for today» — из того же плана, по которому строится todayQueue:
        // по состояниям (направлениям), иначе reverse-колоды показывали бы 0
        // при непустой очереди. Архивная колода не учится — план пустой,
        // но состав (корзины состояний) остаётся видимым.
        let plan = deck.isArchived ? DailyQueuePlan.none : queuePlan(for: deck, now: now)

        return DeckStatistics(
            totalCards: total,
            notStudied: notStudied,
            learning: learning,
            mastered: mastered,
            todayNew: plan.new,
            todayLearning: plan.learning,
            todayReview: plan.review
        )
    }

    /// Основное состояние карточки — по forward-направлению (как в списке карточек).
    private func primaryBucket(of card: Card) -> CardLearningState.Bucket {
        let state = card.reviewStates.first { $0.direction == .forward }?.state
            ?? card.reviewStates.first?.state ?? .notStudied
        return state.bucket
    }

    // MARK: Общий план очереди (статистика == очередь)

    /// Сегменты очереди «на сегодня». Единственное место с предикатами по
    /// ReviewState: статистика (fetchCount) и очередь (fetch) используют одни
    /// и те же дескрипторы — числа не могут разойтись с реальной сессией.
    private enum QueueSegment {
        case learning, review, new
    }

    private func segmentDescriptor(_ segment: QueueSegment, deckID id: UUID, now: Date) -> FetchDescriptor<ReviewState> {
        let learningRaw = CardLearningState.learning.rawValue
        let reviewRaw = CardLearningState.review.rawValue
        let masteredRaw = CardLearningState.mastered.rawValue
        let notStudiedRaw = CardLearningState.notStudied.rawValue

        switch segment {
        case .learning:
            return FetchDescriptor<ReviewState>(
                predicate: #Predicate {
                    $0.deckID == id && !$0.isSuspended && $0.stateRaw == learningRaw && $0.dueDate <= now
                },
                sortBy: [SortDescriptor(\.dueDate)]
            )
        case .review:
            return FetchDescriptor<ReviewState>(
                predicate: #Predicate {
                    $0.deckID == id && !$0.isSuspended && $0.dueDate <= now
                        && ($0.stateRaw == reviewRaw || $0.stateRaw == masteredRaw)
                },
                sortBy: [SortDescriptor(\.dueDate)]
            )
        case .new:
            return FetchDescriptor<ReviewState>(
                predicate: #Predicate { $0.deckID == id && !$0.isSuspended && $0.stateRaw == notStudiedRaw },
                sortBy: [SortDescriptor(\.dueDate)]
            )
        }
    }

    /// План на сегодня: счёт доступных состояний + дневные лимиты по ReviewLog.
    private func queuePlan(for deck: Deck, now: Date) -> DailyQueuePlan {
        let id = deck.id
        let startOfDay = Calendar.current.startOfDay(for: now)
        let notStudiedRaw = CardLearningState.notStudied.rawValue
        let reviewRaw = CardLearningState.review.rawValue
        let masteredRaw = CardLearningState.mastered.rawValue

        // Введение новой карточки логируется со stateBefore == notStudied.
        let introducedToday = countLogs(FetchDescriptor<ReviewLog>(
            predicate: #Predicate {
                $0.deckID == id && $0.timestamp >= startOfDay && $0.stateBeforeRaw == notStudiedRaw
            }))
        // Лимит повторов расходуют только ответы по due-повторам
        // (stateBefore == review/mastered). Learning/relearning-шаги — не повторы:
        // их короткие интервалы попадают в горизонт перепоказа сессии, и 20 новых
        // карточек иначе выжигали бы весь дневной бюджет, блокируя реальные повторы.
        let reviewsDoneToday = countLogs(FetchDescriptor<ReviewLog>(
            predicate: #Predicate {
                $0.deckID == id && $0.timestamp >= startOfDay
                    && ($0.stateBeforeRaw == reviewRaw || $0.stateBeforeRaw == masteredRaw)
            }))

        // Планировщик решает, дозируется ли ввод новых: cram-режимы обещают
        // «карточки всегда доступны по запросу» — дневной лимит новых для них не действует.
        let scheduler = schedulers.schedulerOrDefault(for: deck.schedulerType)

        return DailyQueuePlan(
            dueLearning: count(segmentDescriptor(.learning, deckID: id, now: now)),
            dueReview: count(segmentDescriptor(.review, deckID: id, now: now)),
            notStudied: count(segmentDescriptor(.new, deckID: id, now: now)),
            newLimit: deck.newCardsPerDayLimit,
            introducedToday: introducedToday,
            reviewLimit: deck.reviewsPerDayLimit,
            reviewsDoneToday: reviewsDoneToday,
            metersNewCards: scheduler.metersNewCards
        )
    }

    // MARK: Очередь на сегодня

    /// Упорядоченная очередь состояний к показу: сперва learning (по времени),
    /// затем review, затем новые — сегменты в пределах дневных лимитов плана.
    public func todayQueue(for deck: Deck, now: Date = .now) -> [ReviewState] {
        // Архивная колода исключена из учёбы целиком (симметрично statistics).
        guard !deck.isArchived else { return [] }
        let id = deck.id
        let plan = queuePlan(for: deck, now: now)

        let learning = fetch(segmentDescriptor(.learning, deckID: id, now: now))

        var review: [ReviewState] = []
        if plan.review > 0 {
            var descriptor = segmentDescriptor(.review, deckID: id, now: now)
            descriptor.fetchLimit = plan.review
            review = fetch(descriptor)
        }

        var news: [ReviewState] = []
        if plan.new > 0 {
            var descriptor = segmentDescriptor(.new, deckID: id, now: now)
            descriptor.fetchLimit = plan.new
            news = fetch(descriptor)
        }

        return learning + review + news
    }

    private func fetch(_ descriptor: FetchDescriptor<ReviewState>) -> [ReviewState] {
        do { return try context.fetch(descriptor) }
        catch {
            Self.log.error("ReviewState fetch failed: \(String(describing: error))")
            return []
        }
    }

    private func count(_ descriptor: FetchDescriptor<ReviewState>) -> Int {
        do { return try context.fetchCount(descriptor) }
        catch {
            Self.log.error("ReviewState count failed: \(String(describing: error))")
            return 0
        }
    }

    private func countLogs(_ descriptor: FetchDescriptor<ReviewLog>) -> Int {
        do { return try context.fetchCount(descriptor) }
        catch {
            Self.log.error("ReviewLog count failed: \(String(describing: error))")
            return 0
        }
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
            stateBefore: before.state,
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

        do {
            try context.save()
            return log
        } catch {
            // `grade` has already mutated ReviewState/session and inserted a log.
            // Roll all of it back before the UI offers a retry; otherwise the
            // same tap would grade an already-advanced state a second time.
            context.rollback()
            throw error
        }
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
        do {
            try context.save()
            return session
        } catch {
            context.rollback()
            throw error
        }
    }

    public func endSession(_ session: StudySession, now: Date = .now) throws {
        session.endedAt = now
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }
}
