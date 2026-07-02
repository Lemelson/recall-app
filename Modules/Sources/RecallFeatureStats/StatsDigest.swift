import Foundation
import RecallCore
import RecallPersistence

/// Чистые вычисления статистики поверх журнала повторений и состояний карточек.
/// Отделены от view, чтобы body оставался дешёвым и логику можно было читать отдельно.
struct StatsDigest {
    let reviewsToday: Int
    let studyMinutesToday: Int
    let currentStreak: Int
    let longestStreak: Int
    /// День (startOfDay) → число повторений. Для теплокарты.
    let reviewsByDay: [Date: Int]
    /// Ответы за последние 30 дней.
    let recentByRating: [Rating: Int]
    let recentTotal: Int
    /// Доля успешных (не Again) за 30 дней; nil, если повторений не было.
    let retention: Double?

    init(logs: [ReviewLog], now: Date = .now, calendar: Calendar = .current) {
        let todayStart = calendar.startOfDay(for: now)

        var byDay: [Date: Int] = [:]
        var todayCount = 0
        var todayMs = 0
        var recent: [Rating: Int] = [:]
        let recentCutoff = calendar.date(byAdding: .day, value: -30, to: todayStart) ?? todayStart

        for log in logs {
            let day = calendar.startOfDay(for: log.timestamp)
            byDay[day, default: 0] += 1
            if log.timestamp >= todayStart {
                todayCount += 1
                todayMs += log.responseTimeMs
            }
            if log.timestamp >= recentCutoff {
                recent[log.rating, default: 0] += 1
            }
        }

        reviewsToday = todayCount
        studyMinutesToday = todayMs / 60_000
        reviewsByDay = byDay
        recentByRating = recent
        recentTotal = recent.values.reduce(0, +)
        if recentTotal > 0 {
            let successes = recentTotal - (recent[.again] ?? 0)
            retention = Double(successes) / Double(recentTotal)
        } else {
            retention = nil
        }

        // Стрик: подряд идущие дни с хотя бы одним повторением, назад от сегодня
        // (сегодня без занятий стрик ещё не рвёт — он «жив» до конца дня).
        var streak = 0
        var cursor = todayStart
        if byDay[cursor] == nil {
            cursor = calendar.date(byAdding: .day, value: -1, to: cursor) ?? cursor
        }
        while byDay[cursor] != nil {
            streak += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = previous
        }
        currentStreak = streak

        // Самый длинный стрик за всю историю.
        var longest = 0
        var run = 0
        var expected: Date?
        for day in byDay.keys.sorted() {
            if let expected, calendar.isDate(day, inSameDayAs: expected) {
                run += 1
            } else {
                run = 1
            }
            longest = max(longest, run)
            expected = calendar.date(byAdding: .day, value: 1, to: day)
        }
        longestStreak = max(longest, streak)
    }

    /// Прогноз: сколько карточек созреет в каждый из ближайших `days` дней.
    /// Просроченные попадают в «сегодня».
    static func forecast(dueDates: [Date], days: Int, now: Date = .now, calendar: Calendar = .current) -> [Int] {
        let todayStart = calendar.startOfDay(for: now)
        var buckets = [Int](repeating: 0, count: days)
        for due in dueDates {
            let day = calendar.startOfDay(for: due)
            let offset = calendar.dateComponents([.day], from: todayStart, to: day).day ?? 0
            let index = max(0, offset)
            guard index < days else { continue }
            buckets[index] += 1
        }
        return buckets
    }
}
