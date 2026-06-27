import Foundation

/// Короткое человекочитаемое представление интервала повторения (Anki-стиль):
/// «1m», «8m», «15m», «2h», «4d», «1.2mo». Чистая функция — удобно тестировать,
/// и одна и та же логика используется на кнопках оценки и в превью.
public enum IntervalFormatter {
    public static func short(_ interval: TimeInterval) -> String {
        let seconds = max(0, interval)
        let minute: TimeInterval = 60
        let hour: TimeInterval = 60 * minute
        let day: TimeInterval = 24 * hour
        let month: TimeInterval = 30 * day
        let year: TimeInterval = 365 * day

        switch seconds {
        case ..<minute:
            let s = Int(seconds.rounded())
            return "\(max(s, 1))s"
        case ..<hour:
            return "\(Int((seconds / minute).rounded()))m"
        case ..<day:
            return "\(Int((seconds / hour).rounded()))h"
        case ..<month:
            return "\(Int((seconds / day).rounded()))d"
        case ..<year:
            return trimmed(seconds / month) + "mo"
        default:
            return trimmed(seconds / year) + "y"
        }
    }

    private static func trimmed(_ value: Double) -> String {
        if value >= 10 || value.rounded() == value {
            return String(Int(value.rounded()))
        }
        return String(format: "%.1f", value)
    }
}
