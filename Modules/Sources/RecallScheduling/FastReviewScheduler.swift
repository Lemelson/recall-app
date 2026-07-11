import Foundation
import RecallCore

/// «Fast review» — режим без расписания (cram). Карточки всегда доступны к показу
/// и не уходят в долгосрочное планирование: оценка лишь фиксирует факт повторения.
/// Полезно для разовой освежающей прогонки перед экзаменом.
///
/// Реализован как полноценный `Scheduler`, поэтому движок учёбы и UI работают с ним
/// через тот же протокол — никаких ветвлений «если cram».
public struct FastReviewScheduler: Scheduler {
    public let identifier: SchedulerIdentifier = .fastReview
    public let displayName = "Fast review"
    public let explanation = """
    Прогон карточек без расписания, по одной. Карточки всегда доступны для повторения \
    по запросу — освежайте материал в своём темпе, без интервалов.
    """

    public init() {}

    public var defaultConfig: SchedulerConfig { SchedulerConfig() }
    public var configSchema: SchedulerConfigSchema { SchedulerConfigSchema(fields: []) }

    /// Cram обещает «карточки всегда доступны по запросу»: дневной лимит новых
    /// не применяется. Иначе импортированная сотня изучалась бы по 20 в день,
    /// а лимит 0 блокировал бы её навсегда — при этом сами карточки остаются
    /// notStudied (см. newReviewState), чтобы счётчики «новых» были честными.
    public var metersNewCards: Bool { false }

    public func newReviewState(now: Date) -> ReviewStateSnapshot {
        // Старт с notStudied: неизученная карточка остаётся «новой» и в cram-режиме,
        // иначе счётчики новых и дневной лимит ввода считали бы её изученной.
        ReviewStateSnapshot(state: .notStudied, dueDate: now, interval: 0, easeFactor: 2.5,
                            repetitions: 0, lapses: 0, lastReviewedAt: nil, schedulerState: [:])
    }

    public func apply(rating: Rating, to state: ReviewStateSnapshot, config: SchedulerConfig, now: Date) -> ReviewStateSnapshot {
        var next = state
        next.lastReviewedAt = now
        next.repetitions = state.repetitions + 1
        next.state = .review
        next.interval = 0
        next.dueDate = now            // снова доступна для следующего прогона
        return next
    }

    public func previewIntervals(for state: ReviewStateSnapshot, config: SchedulerConfig, now: Date) -> [Rating: TimeInterval] {
        // Расписания нет — все оценки оставляют карточку доступной (0 = «по запросу»).
        Dictionary(uniqueKeysWithValues: Rating.allCases.map { ($0, TimeInterval(0)) })
    }

    /// Без расписания карточка доступна всегда.
    public func isDue(_ state: ReviewStateSnapshot, on date: Date) -> Bool { true }
}
