import Testing
import Foundation
@testable import RecallCore

@Suite("Streak calculator")
struct StreakCalculatorTests {
    private let calendar = Calendar.current

    private func days(_ offsets: [Int], from now: Date) -> Set<Date> {
        Set(offsets.map {
            calendar.startOfDay(for: calendar.date(byAdding: .day, value: $0, to: now)!)
        })
    }

    @Test("Пустая история — нулевые стрики")
    func emptyHistory() {
        let summary = StreakCalculator.streaks(activeDays: [])
        #expect(summary == StreakSummary(current: 0, longest: 0))
    }

    @Test("Сегодня без занятий стрик ещё жив (вчера занимался — стрик 1)")
    func todayGraceDoesNotBreakStreak() {
        let now = Date.now
        let summary = StreakCalculator.streaks(activeDays: days([-1, -2, -3], from: now), now: now)
        #expect(summary.current == 3)
    }

    @Test("Разрыв в день обнуляет текущий, но не самый длинный")
    func gapBreaksCurrentStreak() {
        let now = Date.now
        // Занимался 5 дней подряд неделю назад, потом пауза, вчера снова.
        let summary = StreakCalculator.streaks(
            activeDays: days([-1, -7, -8, -9, -10, -11], from: now), now: now
        )
        #expect(summary.current == 1)
        #expect(summary.longest == 5)
    }

    @Test("Сегодняшнее занятие входит в текущий стрик")
    func todayCounts() {
        let now = Date.now
        let summary = StreakCalculator.streaks(activeDays: days([0, -1], from: now), now: now)
        #expect(summary.current == 2)
        #expect(summary.longest == 2)
    }
}
