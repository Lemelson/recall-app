import SwiftUI

public extension Color {
    /// Инициализация из 0xRRGGBB — для каталога колод и аватаров профиля.
    init(dsHex: UInt32) {
        self.init(
            .sRGB,
            red: Double((dsHex >> 16) & 0xFF) / 255,
            green: Double((dsHex >> 8) & 0xFF) / 255,
            blue: Double(dsHex & 0xFF) / 255,
            opacity: 1
        )
    }

    /// Из строки «RRGGBB» (так цвет аватара хранится в профиле).
    /// Нечитаемое значение — акцентный цвет, а не крэш.
    init(dsHexString: String) {
        let cleaned = dsHexString.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "#", with: "")
        self.init(dsHex: UInt32(cleaned, radix: 16) ?? 0x2E75F5)
    }
}

/// Палитра цветов аватара (выбор в профиле). Строки «RRGGBB» — в том же
/// формате, в котором цвет хранится в UserProfile.avatarColorRaw.
public enum DSAvatarPalette {
    public static let hexStrings: [String] = [
        "2E75F5",  // синий (акцент)
        "E8537A",  // розовый
        "2ECC71",  // зелёный
        "B14CE0",  // фиолетовый
        "1FA2A6",  // бирюзовый
        "F5A623",  // янтарный
        "6C5CE7",  // индиго
        "E17055",  // терракотовый
    ]
}
