import Testing
import RecallPersistence

// Чистая арифметика дневного плана — без SwiftData, гоняется на хосте всегда.
@Suite("Daily queue plan")
struct DailyQueuePlanTests {
    private func plan(
        dueLearning: Int = 0,
        dueReview: Int = 0,
        notStudied: Int = 0,
        newLimit: Int = 20,
        introducedToday: Int = 0,
        reviewLimit: Int = 0,
        reviewsDoneToday: Int = 0,
        metersNewCards: Bool = true
    ) -> DailyQueuePlan {
        DailyQueuePlan(
            dueLearning: dueLearning,
            dueReview: dueReview,
            notStudied: notStudied,
            newLimit: newLimit,
            introducedToday: introducedToday,
            reviewLimit: reviewLimit,
            reviewsDoneToday: reviewsDoneToday,
            metersNewCards: metersNewCards
        )
    }

    @Test("Новые: минимум из доступных состояний и остатка лимита")
    func newAllowance() {
        // Reverse-колода: 3 карточки дают 6 состояний — считаем по состояниям.
        #expect(plan(notStudied: 6, newLimit: 10, introducedToday: 2).new == 6)
        #expect(plan(notStudied: 6, newLimit: 4, introducedToday: 1).new == 3)
        #expect(plan(notStudied: 1, newLimit: 4, introducedToday: 2).new == 1)
    }

    @Test("Лимит новых 0 — новые сегодня не вводятся")
    func zeroNewLimitBlocksIntroductions() {
        #expect(plan(notStudied: 5, newLimit: 0).new == 0)
    }

    @Test("Перебор интро не уводит остаток в минус")
    func overIntroducedClampsToZero() {
        #expect(plan(notStudied: 5, newLimit: 4, introducedToday: 9).new == 0)
    }

    @Test("Лимит повторов 0 — без ограничения")
    func zeroReviewLimitIsUnlimited() {
        #expect(plan(dueReview: 42, reviewLimit: 0, reviewsDoneToday: 100).review == 42)
    }

    @Test("Лимит повторов режет due-повторы по остатку дня")
    func reviewLimitCaps() {
        #expect(plan(dueReview: 10, reviewLimit: 3, reviewsDoneToday: 1).review == 2)
        #expect(plan(dueReview: 10, reviewLimit: 3, reviewsDoneToday: 3).review == 0)
        #expect(plan(dueReview: 10, reviewLimit: 3, reviewsDoneToday: 5).review == 0)
        #expect(plan(dueReview: 1, reviewLimit: 3, reviewsDoneToday: 0).review == 1)
    }

    @Test("metersNewCards == false: новые без дозирования (cram)")
    func unmeteredNewIgnoresLimit() {
        // Режим без расписания: ни лимит, ни сегодняшние интро не режут новый сегмент.
        #expect(plan(notStudied: 100, newLimit: 20, metersNewCards: false).new == 100)
        #expect(plan(notStudied: 100, newLimit: 0, metersNewCards: false).new == 100)
        #expect(plan(notStudied: 3, newLimit: 2, introducedToday: 2, metersNewCards: false).new == 3)
        // Лимит повторов при этом продолжает действовать.
        #expect(plan(dueReview: 10, reviewLimit: 3, reviewsDoneToday: 1, metersNewCards: false).review == 2)
    }

    @Test("Лимиты независимы: повторы не трогают новые и наоборот")
    func limitsAreIndependent() {
        let p = plan(dueReview: 5, notStudied: 5, newLimit: 3, introducedToday: 1, reviewLimit: 4, reviewsDoneToday: 2)
        #expect(p.new == 2)      // 3 − 1, повторы не в счёт
        #expect(p.review == 2)   // 4 − 2, интро не в счёт
    }

    @Test("learning не лимитируется, total — сумма сегментов")
    func learningUncappedAndTotal() {
        let p = plan(dueLearning: 7, dueReview: 2, notStudied: 3, newLimit: 2, reviewLimit: 1)
        #expect(p.learning == 7)
        #expect(p.total == 7 + 1 + 2)
    }
}
