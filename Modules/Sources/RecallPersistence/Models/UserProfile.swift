import Foundation
import SwiftData

/// Профиль пользователя — единственная строка в хранилище (как UserSettings).
/// Это ЛОКАЛЬНАЯ сессия: офлайн-профиль работает без сервера; когда появится
/// облачный бэкенд, строка станет кэшем серверного аккаунта — сама модель
/// не меняется, поэтому переход не потребует миграции.
@Model
public final class UserProfile {
    public var id: UUID = UUID()
    public var displayName: String = ""
    public var avatarEmoji: String = "🦊"
    /// Цвет аватара как hex «RRGGBB» — Color не хранится в SwiftData.
    public var avatarColorRaw: String = "2E75F5"
    public var bio: String?
    public var joinedAt: Date = Date.now

    /// Активна ли сессия. signOut деактивирует профиль, но данные сохраняются —
    /// повторный вход возвращает того же пользователя.
    public var isSignedIn: Bool = false
    /// Email, введённый при входе. Для офлайн-профиля — просто метка,
    /// пароль намеренно НЕ хранится (локальной сессии он не нужен).
    public var email: String?

    public init(
        id: UUID = UUID(),
        displayName: String,
        avatarEmoji: String = "🦊",
        avatarColorRaw: String = "2E75F5",
        bio: String? = nil,
        joinedAt: Date = .now,
        isSignedIn: Bool = false,
        email: String? = nil
    ) {
        self.id = id
        self.displayName = displayName
        self.avatarEmoji = avatarEmoji
        self.avatarColorRaw = avatarColorRaw
        self.bio = bio
        self.joinedAt = joinedAt
        self.isSignedIn = isSignedIn
        self.email = email
    }
}
