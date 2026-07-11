import Testing
import Foundation
@testable import RecallScheduling
import RecallCore

@Suite("Fast review scheduler")
struct FastReviewSchedulerTests {
    let sut = FastReviewScheduler()
    let now = Date(timeIntervalSince1970: 1_000_000)

    @Test("Карточка доступна всегда, независимо от состояния")
    func alwaysDue() {
        let new = sut.newReviewState(now: now)
        #expect(sut.isDue(new, on: now))
        #expect(sut.isDue(new, on: now.addingTimeInterval(-10_000)))
        #expect(sut.isDue(new, on: now.addingTimeInterval(10_000)))
    }

    @Test("Оценка не строит долгосрочный интервал, карточка остаётся доступной")
    func gradingKeepsCardAvailable() {
        let new = sut.newReviewState(now: now)
        for rating in Rating.allCases {
            let next = sut.apply(rating: rating, to: new, config: sut.defaultConfig, now: now)
            #expect(next.interval == 0)
            #expect(next.dueDate == now)
            #expect(sut.isDue(next, on: now))
        }
    }

    @Test("Новая карточка стартует notStudied, после первого ответа — review")
    func startsNotStudiedGraduatesOnFirstAnswer() {
        let new = sut.newReviewState(now: now)
        #expect(new.state == .notStudied)   // неизученная остаётся «новой» и в cram-режиме

        let first = sut.apply(rating: .good, to: new, config: sut.defaultConfig, now: now)
        #expect(first.state == .review)
        // Повторные ответы — уже не «введение новой»: stateBefore держится review.
        let second = sut.apply(rating: .again, to: first, config: sut.defaultConfig, now: now)
        #expect(second.state == .review)
    }

    @Test("Превью интервалов — нулевое (показ по запросу)")
    func previewIsOnDemand() {
        let preview = sut.previewIntervals(for: sut.newReviewState(now: now), config: sut.defaultConfig, now: now)
        #expect(Rating.allCases.allSatisfy { preview[$0] == 0 })
    }

    @Test("Новые карточки не дозируются дневным лимитом")
    func newCardsAreUnmetered() {
        // Cram переопределяет протокольный дефолт: новые доступны все сразу.
        #expect(sut.metersNewCards == false)
        // У планировщиков с расписанием остаётся дефолт true из расширения протокола.
        #expect(SM2Scheduler().metersNewCards)
    }
}
