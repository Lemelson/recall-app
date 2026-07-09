import SwiftUI
import RecallCore
#if canImport(UIKit)
import UIKit
#endif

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

/// Семантическая палитра. Каждый токен — динамическая пара «светлая/тёмная»,
/// схему выбирает система по `preferredColorScheme` (Settings → Appearance).
/// Компоненты используют только эти токены, поэтому темы живут в одной точке.
public extension Color {
    static let dsBackground = adaptive(
        light: Color(red: 0.958, green: 0.960, blue: 0.972),
        dark: Color(red: 0.043, green: 0.047, blue: 0.055)
    )
    static let dsSurface = adaptive(
        light: .white,
        dark: Color(red: 0.106, green: 0.110, blue: 0.125)
    )
    static let dsSurfaceElevated = adaptive(
        light: Color(red: 0.922, green: 0.928, blue: 0.945),
        dark: Color(red: 0.149, green: 0.153, blue: 0.169)
    )
    static let dsSeparator = adaptive(
        light: Color.black.opacity(0.10),
        dark: Color.white.opacity(0.08)
    )

    static let dsTextPrimary = adaptive(
        light: Color.black.opacity(0.88),
        dark: Color.white.opacity(0.95)
    )
    static let dsTextSecondary = adaptive(
        light: Color.black.opacity(0.55),
        dark: Color.white.opacity(0.58)
    )
    static let dsTextTertiary = adaptive(
        light: Color.black.opacity(0.36),
        dark: Color.white.opacity(0.38)
    )

    static let dsAccent = adaptive(
        light: Color(red: 0.180, green: 0.460, blue: 0.960),
        dark: Color(red: 0.380, green: 0.620, blue: 1.0)
    )

    // Цветовое кодирование состояний.
    static let dsNotStudied = adaptive(
        light: Color(red: 0.50, green: 0.51, blue: 0.55),
        dark: Color(red: 0.56, green: 0.57, blue: 0.60)
    )
    static let dsLearning = adaptive(
        light: Color(red: 0.13, green: 0.62, blue: 0.29),
        dark: Color(red: 0.30, green: 0.80, blue: 0.42)
    )
    static let dsMastered = adaptive(
        light: Color(red: 0.13, green: 0.44, blue: 0.92),
        dark: Color(red: 0.32, green: 0.60, blue: 1.0)
    )

    // Семантические цвета обратной связи (успех / ошибка).
    static let dsSuccess = adaptive(
        light: Color(red: 0.13, green: 0.62, blue: 0.29),
        dark: Color(red: 0.30, green: 0.80, blue: 0.42)
    )
    static let dsError = adaptive(
        light: Color(red: 0.86, green: 0.20, blue: 0.20),
        dark: Color(red: 1.0, green: 0.42, blue: 0.42)
    )

    /// Динамический цвет из пары light/dark. На macOS (только хост-тесты,
    /// UI не собирается) остаётся тёмный вариант.
    private static func adaptive(light: Color, dark: Color) -> Color {
        #if canImport(UIKit)
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(light)
        })
        #else
        dark
        #endif
    }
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
