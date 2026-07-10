import Foundation

/// Стрики занятий поверх множества «активных дней» (startOfDay).
/// Извлечено из StatsDigest, чтобы один и тот же расчёт питал и экран
/// статистики, и лидерборд — цифры не могут разойтись.
public struct StreakSummary: Sendable, Equatable {
    public let current: Int
    public let longest: Int

    public init(current: Int, longest: Int) {
        self.current = current
        self.longest = longest
    }
}

public enum StreakCalculator {
    /// `activeDays` — дни (нормализованные к startOfDay) с хотя бы одним повторением.
    public static func streaks(
        activeDays: Set<Date>,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> StreakSummary {
        let todayStart = calendar.startOfDay(for: now)

        // Текущий стрик: подряд идущие дни назад от сегодня (сегодня без занятий
        // стрик ещё не рвёт — он «жив» до конца дня).
        var streak = 0
        var cursor = todayStart
        if !activeDays.contains(cursor) {
            cursor = calendar.date(byAdding: .day, value: -1, to: cursor) ?? cursor
        }
        while activeDays.contains(cursor) {
            streak += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = previous
        }

        // Самый длинный стрик за всю историю.
        var longest = 0
        var run = 0
        var expected: Date?
        for day in activeDays.sorted() {
            if let expected, calendar.isDate(day, inSameDayAs: expected) {
                run += 1
            } else {
                run = 1
            }
            longest = max(longest, run)
            expected = calendar.date(byAdding: .day, value: 1, to: day)
        }

        return StreakSummary(current: streak, longest: max(longest, streak))
    }
}
