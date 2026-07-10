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

    /// Обратный разбор короткой записи («10m», «2h», «4d», «1.5mo», «1y») в секунды.
    /// Число без суффикса трактуется как минуты (привычка Anki для learning-шагов).
    /// nil — запись не распознана; отрицательные значения не принимаются.
    public static func parseShort(_ text: String) -> TimeInterval? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return nil }

        let multipliers: [(suffix: String, seconds: TimeInterval)] = [
            ("mo", 30 * 86_400),   // «mo» раньше «m»: иначе «1mo» разобралось бы как минуты
            ("s", 1),
            ("m", 60),
            ("h", 3_600),
            ("d", 86_400),
            ("y", 365 * 86_400),
        ]

        for (suffix, seconds) in multipliers where trimmed.hasSuffix(suffix) {
            let number = String(trimmed.dropLast(suffix.count))
            guard let value = parseNumber(number), value >= 0 else { return nil }
            return value * seconds
        }
        // Голое число — минуты.
        guard let value = parseNumber(trimmed), value >= 0 else { return nil }
        return value * 60
    }

    /// Число с точкой или запятой (локали с «,» как разделителем).
    private static func parseNumber(_ text: String) -> Double? {
        Double(text.replacingOccurrences(of: ",", with: "."))
    }
}
