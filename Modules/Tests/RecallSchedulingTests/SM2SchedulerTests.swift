import Testing
import Foundation
@testable import RecallScheduling
import RecallCore

@Suite("SM-2 scheduler")
struct SM2SchedulerTests {
    let sut = SM2Scheduler()
    let now = Date(timeIntervalSince1970: 1_000_000)
    var config: SchedulerConfig { sut.defaultConfig }

    private let minute: TimeInterval = 60
    private let day: TimeInterval = 86_400

    // MARK: Превью новой карточки = интервалы референса

    @Test("Новая карточка показывает Again 1m / Hard 8m / Good 15m / Easy 4d")
    func newCardPreviewMatchesReference() {
        let new = sut.newReviewState(now: now)
        let preview = sut.previewIntervals(for: new, config: config, now: now)

        #expect(preview[.again] == 1 * minute)
        #expect(preview[.hard] == 8 * minute)
        #expect(preview[.good] == 15 * minute)
        #expect(preview[.easy] == 4 * day)
    }

    // MARK: Learning steps

    @Test("Good на новой карточке двигает на второй learning-шаг (15m), без выпуска")
    func goodAdvancesLearningStep() {
        let new = sut.newReviewState(now: now)
        let next = sut.apply(rating: .good, to: new, config: config, now: now)

        #expect(next.state == .learning)
        #expect(next.interval == 15 * minute)
        #expect(next.repetitions == 0)
    }

    @Test("Good с последнего learning-шага выпускает карточку в review (1 день)")
    func goodGraduatesAfterLastStep() {
        let new = sut.newReviewState(now: now)
        let atSecondStep = sut.apply(rating: .good, to: new, config: config, now: now)
        let graduated = sut.apply(rating: .good, to: atSecondStep, config: config, now: now)

        #expect(graduated.state == .review)
        #expect(graduated.interval == 1 * day)
        #expect(graduated.repetitions == 1)
    }

    @Test("Easy на новой карточке сразу выпускает в review на 4 дня")
    func easyGraduatesImmediately() {
        let new = sut.newReviewState(now: now)
        let next = sut.apply(rating: .easy, to: new, config: config, now: now)

        #expect(next.state == .review)
        #expect(next.interval == 4 * day)
    }

    @Test("Again на learning-карточке сбрасывает на первый шаг (1m)")
    func againResetsLearning() {
        let new = sut.newReviewState(now: now)
        let advanced = sut.apply(rating: .good, to: new, config: config, now: now)
        let reset = sut.apply(rating: .again, to: advanced, config: config, now: now)

        #expect(reset.state == .learning)
        #expect(reset.interval == 1 * minute)
    }

    // MARK: Review-фаза (классический SM-2)

    @Test("Good в review умножает интервал на easeFactor")
    func goodInReviewMultipliesByEase() {
        var review = sut.newReviewState(now: now)
        review.state = .review
        review.interval = 10 * day
        review.easeFactor = 2.5
        review.repetitions = 1

        let next = sut.apply(rating: .good, to: review, config: config, now: now)
        #expect(next.interval == 25 * day)      // 10 * 2.5
        #expect(next.repetitions == 2)
    }

    @Test("Easy в review повышает ease и применяет easy-бонус")
    func easyInReviewAppliesBonus() {
        var review = sut.newReviewState(now: now)
        review.state = .review
        review.interval = 10 * day
        review.easeFactor = 2.5

        let next = sut.apply(rating: .easy, to: review, config: config, now: now)
        #expect(next.easeFactor == 2.65)                     // 2.5 + 0.15
        #expect(abs(next.interval - (10 * 2.65 * 1.3 * day)) < 1)
    }

    @Test("Again в review = промах: ease падает, lapses+1, уход в relearning")
    func againInReviewIsLapse() {
        var review = sut.newReviewState(now: now)
        review.state = .review
        review.interval = 20 * day
        review.easeFactor = 2.5
        review.lapses = 0

        let next = sut.apply(rating: .again, to: review, config: config, now: now)
        #expect(next.state == .learning)
        #expect(next.lapses == 1)
        #expect(next.easeFactor == 2.3)            // 2.5 - 0.20
        #expect(next.interval == 10 * minute)      // первый relearning-шаг
    }

    @Test("easeFactor не опускается ниже минимума")
    func easeFactorHasFloor() {
        var review = sut.newReviewState(now: now)
        review.state = .review
        review.interval = 5 * day
        review.easeFactor = 1.3

        let next = sut.apply(rating: .again, to: review, config: config, now: now)
        #expect(next.easeFactor == 1.3)            // не уходит ниже minEase
    }

    @Test("Длинный интервал помечает карточку как mastered")
    func longIntervalBecomesMastered() {
        var review = sut.newReviewState(now: now)
        review.state = .review
        review.interval = 15 * day
        review.easeFactor = 2.5

        let next = sut.apply(rating: .good, to: review, config: config, now: now)
        #expect(next.interval == 37.5 * day)       // 15 * 2.5 = 37.5 >= 21
        #expect(next.state == .mastered)
    }

    @Test("dueDate всегда сдвигается ровно на рассчитанный интервал")
    func dueDateMatchesInterval() {
        let new = sut.newReviewState(now: now)
        let next = sut.apply(rating: .good, to: new, config: config, now: now)
        #expect(next.dueDate == now.addingTimeInterval(next.interval))
    }

    // MARK: Устойчивость к пустым learning-шагам (конфиг мог обнулить список)

    @Test("Пустой список learning-шагов не роняет планировщик — берётся дефолт")
    func emptyLearningStepsDoesNotCrash() {
        var brokenConfig = config
        brokenConfig.intervals["learningSteps"] = []
        let new = sut.newReviewState(now: now)

        for rating in Rating.allCases {
            let next = sut.apply(rating: rating, to: new, config: brokenConfig, now: now)
            #expect(next.interval > 0)
        }
    }
}
