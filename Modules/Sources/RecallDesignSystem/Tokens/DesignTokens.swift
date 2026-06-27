import SwiftUI
import RecallCore

/// Дизайн-токены: 8pt-сетка, радиусы, длительности анимаций.
public enum DS {
    public enum Spacing {
        public static let xxs: CGFloat = 4
        public static let xs: CGFloat = 8
        public static let s: CGFloat = 12
        public static let m: CGFloat = 16
        public static let l: CGFloat = 20
        public static let xl: CGFloat = 24
        public static let xxl: CGFloat = 32
    }

    public enum Radius {
        public static let small: CGFloat = 12
        public static let control: CGFloat = 16
        public static let card: CGFloat = 20
        public static let sheet: CGFloat = 28
    }

    public enum Motion {
        public static let spring: Animation = .spring(response: 0.35, dampingFraction: 0.82)
        public static let snappy: Animation = .snappy(duration: 0.28)
        public static let reveal: Animation = .spring(response: 0.4, dampingFraction: 0.78)
    }
}

/// Семантическая палитра. Тёмная тема по умолчанию (как в референсе); текст —
/// явно светлый, чтобы быть читаемым на тёмных поверхностях независимо от схемы.
/// Полноценная светлая палитра подключается здесь же (одна точка изменения).
public extension Color {
    static let dsBackground = Color(red: 0.043, green: 0.047, blue: 0.055)
    static let dsSurface = Color(red: 0.106, green: 0.110, blue: 0.125)
    static let dsSurfaceElevated = Color(red: 0.149, green: 0.153, blue: 0.169)
    static let dsSeparator = Color.white.opacity(0.08)

    static let dsTextPrimary = Color.white.opacity(0.95)
    static let dsTextSecondary = Color.white.opacity(0.58)
    static let dsTextTertiary = Color.white.opacity(0.38)

    static let dsAccent = Color(red: 0.380, green: 0.620, blue: 1.0)

    // Цветовое кодирование состояний.
    static let dsNotStudied = Color(red: 0.56, green: 0.57, blue: 0.60)
    static let dsLearning = Color(red: 0.30, green: 0.80, blue: 0.42)
    static let dsMastered = Color(red: 0.32, green: 0.60, blue: 1.0)
}

public extension CardLearningState.Bucket {
    var color: Color {
        switch self {
        case .notStudied: return .dsNotStudied
        case .learning:   return .dsLearning
        case .mastered:   return .dsMastered
        }
    }

    var title: String {
        switch self {
        case .notStudied: return "Not studied"
        case .learning:   return "Learning"
        case .mastered:   return "Mastered"
        }
    }

    var systemImage: String {
        switch self {
        case .notStudied: return "plus.square.dashed"
        case .learning:   return "clock"
        case .mastered:   return "graduationcap"
        }
    }
}

/// Типографика. Крупные числа — SF Rounded (дружелюбный тон), остальное — SF Pro.
public extension Font {
    static let dsBigNumber = Font.system(size: 64, weight: .bold, design: .rounded)
    static let dsStatNumber = Font.system(size: 22, weight: .semibold, design: .rounded)
    static let dsScreenTitle = Font.system(size: 28, weight: .bold)
    static let dsSectionTitle = Font.system(size: 20, weight: .semibold)
    static let dsCardTitle = Font.system(size: 17, weight: .semibold)
    static let dsBody = Font.system(size: 16, weight: .regular)
    static let dsCaption = Font.system(size: 13, weight: .medium)
}

public extension Rating {
    /// Цвет подсветки кнопки оценки.
    var color: Color {
        switch self {
        case .again: return Color(red: 0.94, green: 0.36, blue: 0.38)
        case .hard:  return Color(red: 0.96, green: 0.62, blue: 0.26)
        case .good:  return Color(red: 0.30, green: 0.72, blue: 0.95)
        case .easy:  return Color(red: 0.30, green: 0.80, blue: 0.50)
        }
    }
}
