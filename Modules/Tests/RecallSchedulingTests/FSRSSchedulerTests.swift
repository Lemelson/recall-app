import Testing
import Foundation
@testable import RecallScheduling
import RecallCore

@Suite("FSRS scheduler")
struct FSRSSchedulerTests {
    let sut = FSRSScheduler()
    let now = Date(timeIntervalSince1970: 1_000_000)
    var config: SchedulerConfig { sut.defaultConfig }

    private let minute: TimeInterval = 60
    private let day: TimeInterval = 86_400

    /// Review-состояние с заданной памятью (S дней, D) и просроченностью t дней.
    private func reviewState(stability: Double, difficulty: Double, elapsedDays: Double) -> ReviewStateSnapshot {
        ReviewStateSnapshot(
            state: .review,
            dueDate: now,
            interval: stability * day,
            easeFactor: 2.5,
            repetitions: 3,
            lapses: 0,
            lastReviewedAt: now.addingTimeInterval(-elapsedDays * day),
            schedulerState: ["stability": stability, "difficulty": difficulty]
        )
    }

    @Test("Первая оценка Good: второй learning-шаг (10m), S = w2, D = D0(3)")
    func firstGoodInitialisesMemory() {
        let new = sut.newReviewState(now: now)
        let next = sut.apply(rating: .good, to: new, config: config, now: now)
        #expect(next.state == .learning)
        #expect(next.interval == 10 * minute)
        // S0(good) = w2 = 3.173; D0(good) = w4 - e^(2*w5) + 1 ≈ 5.2825
        #expect(abs((next.schedulerState["stability"] ?? 0) - 3.173) < 0.0001)
        #expect(abs((next.schedulerState["difficulty"] ?? 0) - 5.2825) < 0.001)
    }

    @Test("Easy на новой карточке сразу выпускает: interval = round(S0(easy)) = 16 дней")
    func firstEasyGraduates() {
        let new = sut.newReviewState(now: now)
        let next = sut.apply(rating: .easy, to: new, config: config, now: now)
        // При retention 0.9 интервал численно равен стабильности: round(15.69105) = 16.
        #expect(next.state == .review)                 // 16 < 21 (порог mastered)
        #expect(abs(next.interval - 16 * day) < 1)
    }

    @Test("Again → Good → Good: short-term рост S, выпуск с минимальным интервалом 1 день")
    func learningPathShortTermStability() {
        var s = sut.newReviewState(now: now)
        s = sut.apply(rating: .again, to: s, config: config, now: now)
        #expect(s.state == .learning && s.interval == 1 * minute)
        // S = w0 = 0.40255
        s = sut.apply(rating: .good, to: s, config: config, now: now)
        #expect(s.state == .learning && s.interval == 10 * minute)
        // short-term: S · e^(w17·(0+w18)) ≈ 0.40255 · 1.40777 ≈ 0.5667
        #expect(abs((s.schedulerState["stability"] ?? 0) - 0.5667) < 0.001)
        s = sut.apply(rating: .good, to: s, config: config, now: now)
        #expect(s.state == .review)
        #expect(abs(s.interval - 1 * day) < 1)          // round(0.798) → кламп к 1 дню
    }

    @Test("Успешный review при R=0.9: Good умножает стабильность ≈ ×3.3 (10 → 33 дня)")
    func recallStabilityGrowth() {
        let state = reviewState(stability: 10, difficulty: 5, elapsedDays: 10)
        let next = sut.apply(rating: .good, to: state, config: config, now: now)
        // t = S → R = 0.9 точно; S' = 10·(1 + e^w8·(11−5)·10^−w9·(e^(w10·0.1)−1)) ≈ 32.96 → 33.
        #expect(abs(next.interval - 33 * day) < 1)
        #expect(next.state == .mastered)                // 33 ≥ 21
        #expect(next.repetitions == 4)
    }

    @Test("Again в review: relearning-шаг, стабильность падает по формуле забывания")
    func lapseDropsStability() {
        let state = reviewState(stability: 10, difficulty: 5, elapsedDays: 10)
        let next = sut.apply(rating: .again, to: state, config: config, now: now)
        #expect(next.state == .learning)
        #expect(next.lapses == 1)
        #expect(next.repetitions == 0)
        #expect(next.interval == 10 * minute)           // relearningSteps = [600]
        // S_f = w11·5^−w12·(11^w13 − 1)·e^(w14·0.1) ≈ 2.108
        #expect(abs((next.schedulerState["stability"] ?? 0) - 2.108) < 0.005)
        // Сложность растёт: D' ≈ 6.607
        #expect(abs((next.schedulerState["difficulty"] ?? 0) - 6.607) < 0.005)
    }

    @Test("Порядок кнопок в review: Hard < Good < Easy, Again — короткий relearning")
    func previewMonotonicity() {
        let state = reviewState(stability: 10, difficulty: 5, elapsedDays: 10)
        let preview = sut.previewIntervals(for: state, config: config, now: now)
        #expect(preview[.again] == 10 * minute)
        #expect(preview[.hard]! < preview[.good]!)
        #expect(preview[.good]! < preview[.easy]!)
        #expect(preview[.hard]! >= 1 * day)
    }

    @Test("Меньшее желаемое удержание даёт более длинные интервалы")
    func desiredRetentionStretchesIntervals() {
        var relaxed = config
        relaxed.values["desiredRetention"] = 0.8
        let atNinety = sut.intervalDays(stability: 10, config: config)
        let atEighty = sut.intervalDays(stability: 10, config: relaxed)
        #expect(atNinety == 10)                          // при 0.9 интервал = стабильность
        #expect(atEighty > atNinety)
    }

    @Test("Карточка с другого алгоритма (без S/D) обрабатывается без сбоев")
    func migratedCardFallback() {
        var state = ReviewStateSnapshot(
            state: .review,
            dueDate: now,
            interval: 5 * day,
            easeFactor: 2.5,
            repetitions: 2,
            lapses: 0,
            lastReviewedAt: now.addingTimeInterval(-5 * day),
            schedulerState: ["step": 0]                  // SM-2-состояние, S/D нет
        )
        state = sut.apply(rating: .good, to: state, config: config, now: now)
        #expect(state.interval > 5 * day)                // S оценена из интервала и выросла
        #expect(state.state == .review || state.state == .mastered)
        #expect(state.schedulerState["stability"] != nil)
    }

    @Test("dueDate всегда сдвигается ровно на рассчитанный интервал")
    func dueDateMatchesInterval() {
        var s = sut.newReviewState(now: now)
        for rating in [Rating.good, .good, .good, .easy] {
            s = sut.apply(rating: rating, to: s, config: config, now: now)
            #expect(s.dueDate == now.addingTimeInterval(s.interval))
        }
    }
}
