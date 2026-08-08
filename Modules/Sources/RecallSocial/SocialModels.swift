import Foundation
import RecallSharing

/// Пользователь социального слоя. Единый DTO для локального (офлайн) профиля
/// и будущего серверного аккаунта — UI не различает источники по типу.
public struct SocialUser: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    /// Email запоминается при «входе»; для офлайн-профиля это просто метка.
    public var email: String?
    public var displayName: String
    public var avatarEmoji: String
    /// Цвет аватара как hex «RRGGBB» — Color нельзя в DTO (модуль без UI).
    public var avatarColorRaw: String
    public var bio: String?
    public var joinedAt: Date
    /// true — аккаунт живёт на сервере; false — офлайн-профиль на устройстве.
    public var isRemote: Bool

    public init(
        id: UUID = UUID(),
        email: String? = nil,
        displayName: String,
        avatarEmoji: String = SocialUser.defaultAvatarEmoji,
        avatarColorRaw: String = SocialUser.defaultAvatarColorRaw,
        bio: String? = nil,
        joinedAt: Date = .now,
        isRemote: Bool = false
    ) {
        self.id = id
        self.email = email
        self.displayName = displayName
        self.avatarEmoji = avatarEmoji
        self.avatarColorRaw = avatarColorRaw
        self.bio = bio
        self.joinedAt = joinedAt
        self.isRemote = isRemote
    }

    public static let defaultAvatarEmoji = "🦊"
    public static let defaultAvatarColorRaw = "2E75F5"

    /// Имя по умолчанию из email («maria@…» → «maria») — чтобы профиль
    /// не рождался безымянным, а пользователь мог сразу переименовать.
    public static func suggestedName(fromEmail email: String) -> String {
        let local = email.split(separator: "@").first.map(String.init) ?? email
        return local.isEmpty ? "Learner" : local
    }
}

/// Правки профиля. nil — поле не меняется (частичный апдейт, как PATCH).
public struct ProfileUpdate: Sendable, Equatable {
    public var displayName: String?
    public var avatarEmoji: String?
    public var avatarColorRaw: String?
    public var bio: String??

    public init(
        displayName: String? = nil,
        avatarEmoji: String? = nil,
        avatarColorRaw: String? = nil,
        bio: String?? = nil
    ) {
        self.displayName = displayName
        self.avatarEmoji = avatarEmoji
        self.avatarColorRaw = avatarColorRaw
        self.bio = bio
    }
}

/// Публикация колоды: то, что уходит в каталог. Без выдуманных метрик —
/// скачивания/подписчики появятся только с реальным сервером.
public struct DeckPublication: Codable, Sendable, Equatable, Identifiable {
    public var deckID: UUID
    public var title: String
    public var cardCount: Int
    public var authorName: String?
    public var shareCode: String?
    public var category: String
    public var symbol: String
    public var tintHex: UInt32
    public var summary: String?
    /// Complete versioned install payload stored by the community catalog.
    public var payload: SharedDeck?
    public var publishedAt: Date

    public var id: UUID { deckID }

    public init(
        deckID: UUID,
        title: String,
        cardCount: Int,
        authorName: String? = nil,
        shareCode: String? = nil,
        category: String = "Community",
        symbol: String = "rectangle.stack.fill",
        tintHex: UInt32 = 0x6C5CE7,
        summary: String? = nil,
        payload: SharedDeck? = nil,
        publishedAt: Date = .now
    ) {
        self.deckID = deckID
        self.title = title
        self.cardCount = cardCount
        self.authorName = authorName
        self.shareCode = shareCode
        self.category = category
        self.symbol = symbol
        self.tintHex = tintHex
        self.summary = summary
        self.payload = payload
        self.publishedAt = publishedAt
    }
}

/// Сводка рейтинга колоды каталога.
public struct RatingSummary: Codable, Sendable, Equatable {
    public var average: Double
    public var count: Int
    /// Оценка текущего пользователя (nil — ещё не оценивал).
    public var yourStars: Int?

    public init(average: Double = 0, count: Int = 0, yourStars: Int? = nil) {
        self.average = average
        self.count = count
        self.yourStars = yourStars
    }
}

/// Комментарий к колоде каталога.
public struct SocialComment: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var deckID: String
    public var authorName: String
    public var text: String
    public var createdAt: Date
    /// true — комментарий текущего пользователя (для удаления/подсветки).
    public var isMine: Bool

    public init(
        id: UUID = UUID(),
        deckID: String,
        authorName: String,
        text: String,
        createdAt: Date = .now,
        isMine: Bool = false
    ) {
        self.id = id
        self.deckID = deckID
        self.authorName = authorName
        self.text = text
        self.createdAt = createdAt
        self.isMine = isMine
    }
}

/// Строка лидерборда стриков. `isSample` — честная пометка демо-записи:
/// настоящие соперники появятся только с серверным сообществом.
public struct LeaderboardEntry: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var displayName: String
    public var avatarEmoji: String
    public var streakDays: Int
    public var isYou: Bool
    public var isSample: Bool

    public init(
        id: String,
        displayName: String,
        avatarEmoji: String,
        streakDays: Int,
        isYou: Bool = false,
        isSample: Bool = false
    ) {
        self.id = id
        self.displayName = displayName
        self.avatarEmoji = avatarEmoji
        self.streakDays = streakDays
        self.isYou = isYou
        self.isSample = isSample
    }
}

/// Ошибки социального слоя (зеркало SharingError — единый тон сообщений).
public enum SocialError: LocalizedError, Equatable {
    case notConfigured
    case notSignedIn
    case emailConfirmationRequired
    case secureStorage
    case invalidResponse
    case http(Int, String?)

    public var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "Cloud accounts need the community backend, which isn't set up in this build. The offline profile works without it."
        case .notSignedIn:
            return "Sign in to do this."
        case .emailConfirmationRequired:
            return "Check your email to confirm the account, then sign in."
        case .secureStorage:
            return "Recall couldn't access the secure account session in Keychain."
        case .invalidResponse:
            return "The community server returned something unexpected."
        case .http(let status, let message):
            return "Community server error (\(status))\(message.map { ": \($0)" } ?? "")."
        }
    }
}

/// Валидация учётных данных — общая для UI и бэкендов, чтобы правила
/// «что такое валидный email/пароль» не расходились между экранами.
public enum CredentialsValidator {
    public static let minimumPasswordLength = 8

    /// Локальная проверка формы email (не доставляемости): непустые части
    /// вокруг @, точка в домене, без пробелов.
    public static func isValidEmail(_ email: String) -> Bool {
        let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty else { return false }
        let domain = parts[1]
        guard domain.contains("."), !domain.hasPrefix("."), !domain.hasSuffix(".") else { return false }
        return !trimmed.contains(" ")
    }

    public static func isValidPassword(_ password: String) -> Bool {
        password.count >= minimumPasswordLength
    }
}
