import Foundation
import RecallCore

/// FSRS-5 (Free Spaced Repetition Scheduler) — современный алгоритм на модели памяти.
///
/// Вместо эвристики SM-2 хранит для каждой карточки «стабильность» (S, дни до падения
/// вероятности припоминания до 90%) и «сложность» (D, 1…10) и планирует показ на момент,
/// когда вероятность припоминания опустится до желаемого уровня (`desiredRetention`).
/// Формулы и веса по умолчанию — из открытой реализации FSRS-5
/// (github.com/open-spaced-repetition), без per-user оптимизации весов
/// (журнал `ReviewLog` уже пишется и позволит откалибровать веса позже).
///
/// Learning-фаза устроена как в SM-2 (короткие шаги до «выпуска»), чтобы UX новых
/// карточек совпадал с остальными алгоритмами; внутри шагов стабильность обновляется
/// short-term-формулой FSRS. Все вычисления — чистые функции над `ReviewStateSnapshot`.
public struct FSRSScheduler: Scheduler {
    public let identifier: SchedulerIdentifier = .fsrs
    public let displayName = "Adaptive (FSRS)"
    public let explanation = """
    Планировщик на модели памяти FSRS: карточка показывается ровно тогда, когда вы \
    вот-вот её забудете. Даёт то же удержание при заметно меньшем числе повторений, \
    чем классический SM-2.
    """

    public init() {}

    // MARK: Константы модели (FSRS-5)

    /// Веса w0…w18 по умолчанию (FSRS-5).
    static let weights: [Double] = [
        0.40255, 1.18385, 3.173, 15.69105, 7.1949,
        0.5345, 1.4604, 0.0046, 1.54575, 0.1192,
        1.01925, 1.9395, 0.11, 0.29605, 2.2698,
        0.2315, 2.9898, 0.51655, 0.6621,
    ]
    /// Показатель степени кривой забывания R(t) = (1 + FACTOR·t/S)^DECAY.
    private static let decay: Double = -0.5
    /// Нормировка: при t = S вероятность припоминания ровно 0.9.
    private static let factor: Double = pow(0.9, 1 / decay) - 1   // = 19/81

    private static let day: TimeInterval = 86_400

    // MARK: Config

    private enum Key {
        static let desiredRetention = "desiredRetention"
        static let masteredThreshold = "masteredThresholdDays"
        static let maxInterval = "maxIntervalDays"
        static let learningSteps = "learningSteps"        // секунды
        static let relearningSteps = "relearningSteps"    // секунды
    }

    private enum StateKey {
        static let stability = "stability"     // S, дни
        static let difficulty = "difficulty"   // D, 1…10
        static let step = "step"               // индекс learning-шага
        static let relearning = "relearning"   // 1 = фаза relearning после промаха
    }

    public var defaultConfig: SchedulerConfig {
        SchedulerConfig(
            values: [
                Key.desiredRetention: 0.9,
                Key.masteredThreshold: 21,
                Key.maxInterval: 365 * 10,
            ],
            intervals: [
                Key.learningSteps: [60, 600],     // 1m, 10m
                Key.relearningSteps: [600],       // 10m
            ]
        )
    }

    public var configSchema: SchedulerConfigSchema {
        SchedulerConfigSchema(fields: [
            SchedulerConfigField(key: Key.desiredRetention, displayName: "Desired retention", kind: .number(min: 0.7, max: 0.97, step: 0.01)),
            SchedulerConfigField(key: Key.learningSteps, displayName: "Learning steps", kind: .durationList),
            SchedulerConfigField(key: Key.masteredThreshold, displayName: "Mastered after", kind: .number(min: 7, max: 180, step: 1)),
            SchedulerConfigField(key: Key.maxInterval, displayName: "Maximum interval", kind: .number(min: 30, max: 36_500, step: 1)),
        ])
    }

    // MARK: Lifecycle

    public func newReviewState(now: Date) -> ReviewStateSnapshot {
        ReviewStateSnapshot(
            state: .notStudied,
            dueDate: now,
            interval: 0,
            easeFactor: 2.5,               // FSRS не использует ease; поле остаётся дефолтным
            repetitions: 0,
            lapses: 0,
            lastReviewedAt: nil,
            schedulerState: [StateKey.step: 0]
        )
    }

    // MARK: Apply

    public func apply(rating: Rating, to state: ReviewStateSnapshot, config: SchedulerConfig, now: Date) -> ReviewStateSnapshot {
        switch state.state {
        case .notStudied:
            return applyFirstRating(rating, to: state, config: config, now: now)
        case .learning:
            return applyLearning(rating, to: state, config: config, now: now)
        case .review, .mastered:
            return applyReview(rating, to: state, config: config, now: now)
        }
    }

    /// Первая оценка: инициализация S и D из весов, дальше — learning-шаги.
    private func applyFirstRating(_ rating: Rating, to state: ReviewStateSnapshot, config: SchedulerConfig, now: Date) -> ReviewStateSnapshot {
        var next = state
        next.lastReviewedAt = now
        next.schedulerState[StateKey.stability] = initialStability(rating)
        next.schedulerState[StateKey.difficulty] = initialDifficulty(rating)

        let steps = config.list(Key.learningSteps, default: [60, 600])
        switch rating {
        case .again:
            moveToStep(&next, steps: steps, step: 0, now: now)
        case .hard:
            // Между первым и вторым шагом (как SM-2: среднее).
            let second = steps.count > 1 ? steps[1] : steps[0]
            scheduleLearning(&next, interval: (steps[0] + second) / 2, step: 0, now: now)
        case .good:
            if steps.count > 1 {
                moveToStep(&next, steps: steps, step: 1, now: now)
            } else {
                graduate(&next, config: config, now: now)
            }
        case .easy:
            graduate(&next, config: config, now: now)
        }
        return next
    }

    /// Learning/relearning-шаги: короткие повторы, стабильность обновляется short-term-формулой.
    private func applyLearning(_ rating: Rating, to state: ReviewStateSnapshot, config: SchedulerConfig, now: Date) -> ReviewStateSnapshot {
        var next = state
        next.lastReviewedAt = now

        let (s, d) = memoryState(of: state, config: config)
        next.schedulerState[StateKey.stability] = shortTermStability(s, rating: rating)
        next.schedulerState[StateKey.difficulty] = nextDifficulty(d, rating: rating)

        let isRelearning = state.schedulerState[StateKey.relearning] != nil
        let steps = isRelearning
            ? config.list(Key.relearningSteps, default: [600])
            : config.list(Key.learningSteps, default: [60, 600])
        let step = Int(state.schedulerState[StateKey.step] ?? 0)

        switch rating {
        case .again:
            moveToStep(&next, steps: steps, step: 0, now: now)
        case .hard:
            let current = steps[min(step, steps.count - 1)]
            let following = (step + 1 < steps.count) ? steps[step + 1] : current
            scheduleLearning(&next, interval: (current + following) / 2, step: step, now: now)
        case .good:
            if step + 1 < steps.count {
                moveToStep(&next, steps: steps, step: step + 1, now: now)
            } else {
                graduate(&next, config: config, now: now)
            }
        case .easy:
            graduate(&next, config: config, now: now)
        }
        return next
    }

    /// Review-фаза: обновление D и S по полной модели с учётом фактической задержки.
    private func applyReview(_ rating: Rating, to state: ReviewStateSnapshot, config: SchedulerConfig, now: Date) -> ReviewStateSnapshot {
        var next = state
        let (s, d) = memoryState(of: state, config: config)
        let elapsedDays = max(0, now.timeIntervalSince(state.lastReviewedAt ?? now) / Self.day)
        let retrievability = pow(1 + Self.factor * elapsedDays / s, Self.decay)

        next.lastReviewedAt = now
        next.schedulerState[StateKey.difficulty] = nextDifficulty(d, rating: rating)

        if rating == .again {
            let lapsedStability = min(s, forgetStability(s: s, d: d, r: retrievability))
            next.schedulerState[StateKey.stability] = lapsedStability
            next.schedulerState[StateKey.relearning] = 1
            next.lapses = state.lapses + 1
            next.repetitions = 0
            next.state = .learning
            let relearn = config.list(Key.relearningSteps, default: [600])
            moveToStep(&next, steps: relearn, step: 0, now: now)
        } else {
            next.schedulerState[StateKey.stability] = recallStability(s: s, d: d, r: retrievability, rating: rating)
            next.repetitions = state.repetitions + 1
            finishReview(&next, config: config, now: now)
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

    // MARK: Формулы FSRS-5

    private var w: [Double] { Self.weights }

    /// S0(G) — стартовая стабильность после первой оценки.
    func initialStability(_ rating: Rating) -> Double {
        switch rating {
        case .again: return w[0]
        case .hard:  return w[1]
        case .good:  return w[2]
        case .easy:  return w[3]
        }
    }

    /// D0(G) = w4 − e^(w5·(G−1)) + 1, клamp в [1, 10].
    func initialDifficulty(_ rating: Rating) -> Double {
        let g = Double(gradeValue(rating))
        return clampDifficulty(w[4] - exp(w[5] * (g - 1)) + 1)
    }

    /// Обновление сложности: линейный сдвиг с демпфированием + возврат к среднему.
    func nextDifficulty(_ d: Double, rating: Rating) -> Double {
        let g = Double(gradeValue(rating))
        let delta = -w[6] * (g - 3)
        let damped = d + delta * (10 - d) / 9
        let target = clampDifficulty(w[4] - exp(w[5] * 3) + 1)   // D0(easy)
        return clampDifficulty(w[7] * target + (1 - w[7]) * damped)
    }

    /// Стабильность после успешного review (Hard/Good/Easy).
    func recallStability(s: Double, d: Double, r: Double, rating: Rating) -> Double {
        let hardPenalty = rating == .hard ? w[15] : 1
        let easyBonus = rating == .easy ? w[16] : 1
        let growth = exp(w[8]) * (11 - d) * pow(s, -w[9]) * (exp(w[10] * (1 - r)) - 1)
        return s * (1 + growth * hardPenalty * easyBonus)
    }

    /// Стабильность после промаха (Again в review).
    func forgetStability(s: Double, d: Double, r: Double) -> Double {
        w[11] * pow(d, -w[12]) * (pow(s + 1, w[13]) - 1) * exp(w[14] * (1 - r))
    }

    /// Минимальная стабильность (S_MIN в референсной реализации FSRS): не даём S
    /// схлопнуться в 0 после серии Again, иначе кривая забывания вырождается.
    private static let minStability: Double = 0.01

    /// Short-term-обновление стабильности внутри learning-шагов (same-day reviews).
    func shortTermStability(_ s: Double, rating: Rating) -> Double {
        let g = Double(gradeValue(rating))
        return max(Self.minStability, s * exp(w[17] * (g - 3 + w[18])))
    }

    /// Интервал (в днях), при котором припоминание падает до желаемого уровня.
    func intervalDays(stability: Double, config: SchedulerConfig) -> Double {
        let retention = config.double(Key.desiredRetention, default: 0.9)
        let raw = stability / Self.factor * (pow(retention, 1 / Self.decay) - 1)
        let maxDays = config.double(Key.maxInterval, default: 3650)
        return min(max(raw.rounded(), 1), maxDays)
    }

    // MARK: Helpers

    private func gradeValue(_ rating: Rating) -> Int {
        switch rating {
        case .again: return 1
        case .hard:  return 2
        case .good:  return 3
        case .easy:  return 4
        }
    }

    private func clampDifficulty(_ d: Double) -> Double { min(max(d, 1), 10) }

    /// Текущие S и D; для карточек, переехавших с другого алгоритма, — разумная оценка.
    private func memoryState(of state: ReviewStateSnapshot, config: SchedulerConfig) -> (s: Double, d: Double) {
        let s = state.schedulerState[StateKey.stability]
            ?? max(state.interval / Self.day, initialStability(.good))
        let d = state.schedulerState[StateKey.difficulty] ?? initialDifficulty(.good)
        return (max(s, 0.01), d)
    }

    private func moveToStep(_ snapshot: inout ReviewStateSnapshot, steps: [Double], step: Int, now: Date) {
        let bounded = min(step, max(steps.count - 1, 0))
        scheduleLearning(&snapshot, interval: steps.isEmpty ? 60 : steps[bounded], step: bounded, now: now)
    }

    private func scheduleLearning(_ snapshot: inout ReviewStateSnapshot, interval: TimeInterval, step: Int, now: Date) {
        snapshot.state = .learning
        snapshot.interval = interval
        snapshot.dueDate = now.addingTimeInterval(interval)
        snapshot.schedulerState[StateKey.step] = Double(step)
    }

    /// Выпуск из learning либо планирование следующего review-интервала.
    private func graduate(_ snapshot: inout ReviewStateSnapshot, config: SchedulerConfig, now: Date) {
        snapshot.repetitions = max(1, snapshot.repetitions + 1)
        finishReview(&snapshot, config: config, now: now)
    }

    private func finishReview(_ snapshot: inout ReviewStateSnapshot, config: SchedulerConfig, now: Date) {
        let stability = snapshot.schedulerState[StateKey.stability] ?? initialStability(.good)
        let days = intervalDays(stability: stability, config: config)
        snapshot.interval = days * Self.day
        snapshot.dueDate = now.addingTimeInterval(snapshot.interval)
        snapshot.state = days >= config.double(Key.masteredThreshold, default: 21) ? .mastered : .review
        snapshot.schedulerState.removeValue(forKey: StateKey.step)
        snapshot.schedulerState.removeValue(forKey: StateKey.relearning)
    }
}
