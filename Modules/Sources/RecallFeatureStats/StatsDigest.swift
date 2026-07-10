import Foundation
import RecallCore
import RecallPersistence

/// Чистые вычисления статистики поверх журнала повторений и состояний карточек.
/// Отделены от view, чтобы body оставался дешёвым и логику можно было читать отдельно.
/// Работает на ОКНЕ логов (16 недель теплокарты). Стриков здесь нет: их считает
/// StreakCalculator по всей истории (StatsView.refreshAllTime — тот же движок,
/// что у лидерборда, поэтому цифры не расходятся), окно бы их обрезало.
struct StatsDigest {
    let reviewsToday: Int
    let studyMinutesToday: Int
    /// День (startOfDay) → число повторений. Для теплокарты.
    let reviewsByDay: [Date: Int]
    /// Ответы за последние 30 дней.
    let recentByRating: [Rating: Int]
    let recentTotal: Int
    /// Доля успешных (не Again) за 30 дней; nil, если повторений не было.
    let retention: Double?

    /// «Minutes today» для плитки: повторения были, но меньше минуты → "<1",
    /// а не лживое "0".
    var studyMinutesTodayDisplay: String {
        reviewsToday > 0 && studyMinutesToday == 0 ? "<1" : "\(studyMinutesToday)"
    }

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
