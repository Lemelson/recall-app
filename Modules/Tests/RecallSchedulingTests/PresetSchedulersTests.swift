import Testing
import Foundation
@testable import RecallScheduling
import RecallCore

@Suite("Language learning preset")
struct LanguageLearningSchedulerTests {
    let sut = LanguageLearningScheduler()
    let now = Date(timeIntervalSince1970: 1_000_000)
    var config: SchedulerConfig { sut.defaultConfig }

    private let minute: TimeInterval = 60
    private let hour: TimeInterval = 3_600
    private let day: TimeInterval = 86_400

    @Test("Три learning-шага: новая карточка показывается часто (1m / ~6m / 10m)")
    func frequentEarlySteps() {
        let new = sut.newReviewState(now: now)
        let preview = sut.previewIntervals(for: new, config: config, now: now)
        #expect(preview[.again] == 1 * minute)
        #expect(preview[.good] == 10 * minute)        // второй шаг
        #expect(preview[.easy] == 3 * day)            // easyInterval = 3
    }

    @Test("Good проходит все три шага до выпуска в review")
    func graduatesAfterThreeSteps() {
        var s = sut.newReviewState(now: now)
        s = sut.apply(rating: .good, to: s, config: config, now: now)   // -> 10m
        #expect(s.state == .learning && s.interval == 10 * minute)
        s = sut.apply(rating: .good, to: s, config: config, now: now)   // -> 1h
        #expect(s.state == .learning && s.interval == 1 * hour)
        s = sut.apply(rating: .good, to: s, config: config, now: now)   // -> выпуск
        #expect(s.state == .review)
        #expect(s.interval == 1 * day)
    }
}

@Suite("Medical learning preset")
struct MedicalLearningSchedulerTests {
    let sut = MedicalLearningScheduler()
    let now = Date(timeIntervalSince1970: 1_000_000)
    var config: SchedulerConfig { sut.defaultConfig }

    private let minute: TimeInterval = 60
    private let day: TimeInterval = 86_400

    @Test("Один learning-шаг: Good сразу выпускает (без переповтора)")
    func graduatesFast() {
        let new = sut.newReviewState(now: now)
        let next = sut.apply(rating: .good, to: new, config: config, now: now)
        #expect(next.state == .review)
        #expect(next.interval == 1 * day)
    }

    @Test("Короткий горизонт: интервал не превышает maxInterval (90 дней)")
    func cappedHorizon() {
        var review = sut.newReviewState(now: now)
        review.state = .review
        review.interval = 60 * day
        review.easeFactor = 2.5
        let next = sut.apply(rating: .good, to: review, config: config, now: now)
        #expect(next.interval <= 90 * day)            // 60*2.5=150 -> ограничено 90
    }
}

@Suite("Problem solving preset")
struct MathLearningSchedulerTests {
    let sut = MathLearningScheduler()
    let now = Date(timeIntervalSince1970: 1_000_000)
    var config: SchedulerConfig { sut.defaultConfig }

    private let minute: TimeInterval = 60
    private let day: TimeInterval = 86_400

    @Test("Шаги 10m / 1d: перерешать сразу и на следующий день, выпуск на 3 дня")
    func spacedLearningSteps() {
        var s = sut.newReviewState(now: now)
        s = sut.apply(rating: .good, to: s, config: config, now: now)     // -> 1d
        #expect(s.state == .learning && s.interval == 1 * day)
        s = sut.apply(rating: .good, to: s, config: config, now: now)     // -> выпуск
        #expect(s.state == .review)
        #expect(s.interval == 3 * day)                 // graduatingInterval = 3
    }

    @Test("Интервалы растут медленнее: стартовый ease 2.2")
    func slowerGrowth() {
        let new = sut.newReviewState(now: now)
        #expect(new.easeFactor == 2.2)
        var review = new
        review.state = .review
        review.interval = 10 * day
        let next = sut.apply(rating: .good, to: review, config: config, now: now)
        #expect(next.interval == 22 * day)             // 10 × 2.2
    }
}
