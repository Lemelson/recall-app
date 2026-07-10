import Foundation
import SwiftData

/// Тема оформления.
public enum AppTheme: String, Codable, Sendable, CaseIterable, Identifiable {
    case system, light, dark
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .system: return "System"
        case .light:  return "Light"
        case .dark:   return "Dark"
        }
    }
}

/// Профиль/настройки пользователя. Единственная строка в хранилище.
/// Стрики здесь НЕ хранятся: они производные от ReviewLog (см. StatsDigest),
/// хранение дублировало бы источник правды и расходилось бы с ним.
@Model
public final class UserSettings {
    public var id: UUID = UUID()

    /// Дефолт — .system: единая точка правды с fallback в `theme` и RootTabView.
    public var themeRaw: String = AppTheme.system.rawValue

    public var hapticsEnabled: Bool = true
    public var remindersEnabled: Bool = false
    public var reminderHour: Int = 20
    public var reminderMinute: Int = 0

    /// Разрешить публикацию своих колод в библиотеку сообщества (фаза 3 — сервер).
    public var allowPublishing: Bool = false

    public init() {}

    public var theme: AppTheme {
        get { AppTheme(rawValue: themeRaw) ?? .system }
        set { themeRaw = newValue.rawValue }
    }
}
