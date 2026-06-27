import Foundation
import RecallCore

/// SM-2 с learning-шагами — планировщик MVP.
///
/// Воспроизводит интервалы референса для новой карточки:
/// Again 1m / Hard 8m / Good 15m / Easy 4d, далее — классический SM-2
/// (interval × easeFactor) с фазой relearning при провале.
///
/// Все вычисления — чистые функции над `ReviewStateSnapshot`, без побочных
/// эффектов и обращения к БД, поэтому полностью покрываются юнит-тестами.
public struct SM2Scheduler: Scheduler {
    public let identifier: SchedulerIdentifier = .sm2
    public let displayName = "Spaced repetition"
    public let explanation = """
    Классический интервальный алгоритм (SM-2). Новые карточки проходят короткие \
    learning-шаги, затем интервал растёт пропорционально тому, насколько легко \
    вы их вспоминаете. Промах возвращает карточку на короткое повторение.
    """

    public init() {}

    // MARK: Config

    private enum Key {
        static let startingEase = "startingEase"
        static let minEase = "minEase"
        static let easyBonus = "easyBonus"
        static let hardMultiplier = "hardMultiplier"
        static let hardEaseDelta = "hardEaseDelta"
        static let easyEaseDelta = "easyEaseDelta"
        static let lapseEaseDelta = "lapseEaseDelta"
        static let graduatingInterval = "graduatingIntervalDays"
        static let easyInterval = "easyIntervalDays"
        static let masteredThreshold = "masteredThresholdDays"
        static let lapseNewIntervalFactor = "lapseNewIntervalFactor"
        static let maxInterval = "maxIntervalDays"
        static let learningSteps = "learningSteps"        // секунды
        static let relearningSteps = "relearningSteps"    // секунды
    }

    private enum StateKey {
        static let step = "step"                  // индекс в шагах (re)learning
        static let lapsedInterval = "lapsedInterval"  // интервал до промаха (сек)
    }

    private static let day: TimeInterval = 86_400

    public var defaultConfig: SchedulerConfig {
        SchedulerConfig(
            values: [
                Key.startingEase: 2.5,
                Key.minEase: 1.3,
                Key.easyBonus: 1.3,
                Key.hardMultiplier: 1.2,
                Key.hardEaseDelta: 0.15,
                Key.easyEaseDelta: 0.15,
                Key.lapseEaseDelta: 0.20,
                Key.graduatingInterval: 1,
                Key.easyInterval: 4,
                Key.masteredThreshold: 21,
                Key.lapseNewIntervalFactor: 0.0,
                Key.maxInterval: 365 * 10,
            ],
            intervals: [
                Key.learningSteps: [60, 900],     // 1m, 15m
                Key.relearningSteps: [600],       // 10m
            ]
        )
    }

    public var configSchema: SchedulerConfigSchema {
        SchedulerConfigSchema(fields: [
            SchedulerConfigField(key: Key.learningSteps, displayName: "Learning steps", kind: .durationList),
            SchedulerConfigField(key: Key.graduatingInterval, displayName: "Graduating interval", kind: .number(min: 1, max: 30, step: 1)),
            SchedulerConfigField(key: Key.easyInterval, displayName: "Easy interval", kind: .number(min: 1, max: 60, step: 1)),
            SchedulerConfigField(key: Key.startingEase, displayName: "Starting ease", kind: .number(min: 1.3, max: 4.0, step: 0.1)),
            SchedulerConfigField(key: Key.masteredThreshold, displayName: "Mastered after", kind: .number(min: 7, max: 180, step: 1)),
        ])
    }

    // MARK: Lifecycle

    public func newReviewState(now: Date) -> ReviewStateSnapshot {
        ReviewStateSnapshot(
            state: .notStudied,
            dueDate: now,                       // новые карточки доступны сразу
            interval: 0,
            easeFactor: defaultConfig.double(Key.startingEase, default: 2.5),
            repetitions: 0,
            lapses: 0,
            lastReviewedAt: nil,
            schedulerState: [StateKey.step: 0]
        )
    }

    // MARK: Apply

    public func apply(rating: Rating, to state: ReviewStateSnapshot, config: SchedulerConfig, now: Date) -> ReviewStateSnapshot {
        switch state.state {
        case .notStudied, .learning:
            return applyLearning(rating: rating, to: state, config: config, now: now)
        case .review, .mastered:
            return applyReview(rating: rating, to: state, config: config, now: now)
        }
    }

    private func applyLearning(rating: Rating, to state: ReviewStateSnapshot, config: SchedulerConfig, now: Date) -> ReviewStateSnapshot {
        var next = state
        next.lastReviewedAt = now

        let isRelearning = state.schedulerState[StateKey.lapsedInterval] != nil
        let steps = isRelearning
            ? config.list(Key.relearningSteps, default: [600])
            : config.list(Key.learningSteps, default: [60, 900])
        let stepCount = max(steps.count, 1)
        var step = Int(state.schedulerState[StateKey.step] ?? 0)

        switch rating {
        case .again:
            step = 0
            next.state = .learning
            scheduleLearning(&next, interval: steps[0], step: step, now: now)

        case .hard:
            let current = steps[min(step, stepCount - 1)]
            let following = (step + 1 < stepCount) ? steps[step + 1] : current
            let interval = (current + following) / 2     // даёт ровно 8m для шагов [1m,15m]
            next.state = .learning
            scheduleLearning(&next, interval: interval, step: step, now: now)

        case .good:
            if step + 1 < stepCount {
                step += 1
                next.state = .learning
                scheduleLearning(&next, interval: steps[step], step: step, now: now)
            } else {
                graduate(&next, intervalDays: graduatingIntervalDays(for: state, config: config), config: config, now: now)
            }

        case .easy:
            graduate(&next, intervalDays: config.double(Key.easyInterval, default: 4), config: config, now: now)
        }
        return next
    }

    private func applyReview(rating: Rating, to state: ReviewStateSnapshot, config: SchedulerConfig, now: Date) -> ReviewStateSnapshot {
        var next = state
        next.lastReviewedAt = now
        let minEase = config.double(Key.minEase, default: 1.3)
        let intervalDays = state.interval / Self.day

        switch rating {
        case .again:
            // Промах → фаза relearning.
            next.easeFactor = max(minEase, state.easeFactor - config.double(Key.lapseEaseDelta, default: 0.20))
            next.lapses = state.lapses + 1
            next.repetitions = 0
            next.state = .learning
            let relearn = config.list(Key.relearningSteps, default: [600])
            next.schedulerState = [
                StateKey.step: 0,
                StateKey.lapsedInterval: state.interval,
            ]
            next.interval = relearn[0]
            next.dueDate = now.addingTimeInterval(relearn[0])

        case .hard:
            next.easeFactor = max(minEase, state.easeFactor - config.double(Key.hardEaseDelta, default: 0.15))
            let days = intervalDays * config.double(Key.hardMultiplier, default: 1.2)
            finishReview(&next, intervalDays: days, repetitions: state.repetitions + 1, config: config, now: now)

        case .good:
            let days = intervalDays * state.easeFactor
            finishReview(&next, intervalDays: days, repetitions: state.repetitions + 1, config: config, now: now)

        case .easy:
            next.easeFactor = state.easeFactor + config.double(Key.easyEaseDelta, default: 0.15)
            let days = intervalDays * next.easeFactor * config.double(Key.easyBonus, default: 1.3)
            finishReview(&next, intervalDays: days, repetitions: state.repetitions + 1, config: config, now: now)
        }
        return next
    }

    // MARK: Preview

    public func previewIntervals(for state: ReviewStateSnapshot, config: SchedulerConfig, now: Date) -> [Rating: TimeInterval] {
        var result: [Rating: TimeInterval] = [:]
        for rating in Rating.allCases {
            let next = apply(rating: rating, to: state, config: config, now: now)
            result[rating] = max(0, next.dueDate.timeIntervalSince(now))
        }
        return result
    }

    // MARK: Helpers

    private func scheduleLearning(_ snapshot: inout ReviewStateSnapshot, interval: TimeInterval, step: Int, now: Date) {
        snapshot.interval = interval
        snapshot.dueDate = now.addingTimeInterval(interval)
        snapshot.schedulerState[StateKey.step] = Double(step)
        // lapsedInterval сохраняется, пока идёт relearning.
    }

    private func graduatingIntervalDays(for state: ReviewStateSnapshot, config: SchedulerConfig) -> Double {
        if let lapsed = state.schedulerState[StateKey.lapsedInterval] {
            // Выход из relearning: новый интервал от интервала до промаха.
            let factor = config.double(Key.lapseNewIntervalFactor, default: 0.0)
            return max(1, (lapsed / Self.day) * factor)
        }
        return config.double(Key.graduatingInterval, default: 1)
    }

    private func graduate(_ snapshot: inout ReviewStateSnapshot, intervalDays: Double, config: SchedulerConfig, now: Date) {
        finishReview(&snapshot, intervalDays: intervalDays, repetitions: max(1, snapshot.repetitions + 1), config: config, now: now)
    }

    private func finishReview(_ snapshot: inout ReviewStateSnapshot, intervalDays: Double, repetitions: Int, config: SchedulerConfig, now: Date) {
        let maxDays = config.double(Key.maxInterval, default: 3650)
        let clampedDays = min(max(intervalDays, 1), maxDays)
        let interval = clampedDays * Self.day
        snapshot.interval = interval
        snapshot.repetitions = repetitions
        snapshot.dueDate = now.addingTimeInterval(interval)
        snapshot.state = clampedDays >= config.double(Key.masteredThreshold, default: 21) ? .mastered : .review
        snapshot.schedulerState.removeValue(forKey: StateKey.step)
        snapshot.schedulerState.removeValue(forKey: StateKey.lapsedInterval)
    }
}
