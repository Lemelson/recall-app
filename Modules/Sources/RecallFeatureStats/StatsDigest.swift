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

        // Стрики считает общий калькулятор (он же питает лидерборд) —
        // цифры на экранах статистики и лидерборда не могут разойтись.
        let streaks = StreakCalculator.streaks(activeDays: Set(byDay.keys), now: now, calendar: calendar)
        currentStreak = streaks.current
        longestStreak = streaks.longest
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
