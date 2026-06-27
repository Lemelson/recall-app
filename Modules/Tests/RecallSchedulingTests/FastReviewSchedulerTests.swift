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

    @Test("Превью интервалов — нулевое (показ по запросу)")
    func previewIsOnDemand() {
        let preview = sut.previewIntervals(for: sut.newReviewState(now: now), config: sut.defaultConfig, now: now)
        #expect(Rating.allCases.allSatisfy { preview[$0] == 0 })
    }
}
