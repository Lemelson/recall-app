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
    /// UI не собирается) остаётся тёмный вариант. fileprivate — цвета Rating
    /// в этом же файле строятся тем же механизмом.
    fileprivate static func adaptive(light: Color, dark: Color) -> Color {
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
/// Все токены привязаны к системным text style — масштабируются Dynamic Type.
/// Базовые кегли прежние: 22=title2, 28=title, 20=title3, 17=headline,
/// 16=callout, 13=footnote (дефолтная шкала Apple), поэтому рендеринг
/// при стандартном размере текста не меняется.
public extension Font {
    /// 64pt — своего text style нет; масштабируем базу по кривой largeTitle
    /// через UIFontMetrics (пересчитывается при перестроении body).
    static var dsBigNumber: Font {
        #if canImport(UIKit)
        let size = UIFontMetrics(forTextStyle: .largeTitle).scaledValue(for: 64)
        return .system(size: size, weight: .bold, design: .rounded)
        #else
        return .system(size: 64, weight: .bold, design: .rounded)
        #endif
    }
    static let dsStatNumber = Font.system(.title2, design: .rounded, weight: .semibold)
    static let dsScreenTitle = Font.system(.title, weight: .bold)
    static let dsSectionTitle = Font.system(.title3, weight: .semibold)
    static let dsCardTitle = Font.system(.headline)
    /// callout (16pt), а не body (17pt): сохраняем прежний базовый кегль.
    static let dsBody = Font.system(.callout)
    static let dsCaption = Font.system(.footnote, weight: .medium)
}

public extension Rating {
    /// Цвет подсветки кнопки оценки. Адаптивная пара, как у остальных DS-токенов:
    /// в светлой теме тона темнее ради контраста с белыми поверхностями.
    /// Единая палитра для кнопок учёбы и разбивки ответов в статистике.
    var color: Color {
        switch self {
        case .again: return .adaptive(
            light: Color(red: 0.83, green: 0.24, blue: 0.27),
            dark: Color(red: 0.94, green: 0.36, blue: 0.38)
        )
        case .hard: return .adaptive(
            light: Color(red: 0.85, green: 0.48, blue: 0.09),
            dark: Color(red: 0.96, green: 0.62, blue: 0.26)
        )
        case .good: return .adaptive(
            light: Color(red: 0.12, green: 0.55, blue: 0.82),
            dark: Color(red: 0.30, green: 0.72, blue: 0.95)
        )
        case .easy: return .adaptive(
            light: Color(red: 0.15, green: 0.60, blue: 0.34),
            dark: Color(red: 0.30, green: 0.80, blue: 0.50)
        )
        }
    }
}
