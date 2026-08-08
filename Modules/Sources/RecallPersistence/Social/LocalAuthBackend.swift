import Foundation
import SwiftData
import RecallSocial

/// Локальная авторизация: офлайн-профиль в единственной строке UserProfile.
/// «Вход»/«регистрация» создают/активируют профиль на устройстве (email
/// запоминается как метка, пароль намеренно НЕ хранится — облачная проверка
/// появится вместе с сервером). UI честно подписывает такой профиль
/// «Offline profile». @MainActor: ModelContext не Sendable.
@MainActor
public final class LocalAuthBackend: AuthBackend {
    private let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    public nonisolated var isRemote: Bool { false }

    public func currentUser() async throws -> SocialUser? {
        guard let profile = try fetchProfile(), profile.isSignedIn else { return nil }
        return Self.user(from: profile)
    }

    public func signIn(email: String, password: String) async throws -> SocialUser {
        try activateProfile(email: email)
    }

    /// Локально регистрация эквивалентна входу: сервера аккаунтов нет,
    /// профиль в обоих случаях живёт только на устройстве.
    public func signUp(email: String, password: String) async throws -> SocialUser {
        try activateProfile(email: email)
    }

    public func signOut() async throws {
        guard let profile = try fetchProfile() else { return }
        // Данные профиля сохраняются — повторный вход возвращает того же пользователя.
        profile.isSignedIn = false
        try save()
    }

    public func deleteAccount() async throws {
        guard let profile = try fetchProfile(), profile.isSignedIn else {
            throw SocialError.notSignedIn
        }
        context.delete(profile)
        try save()
    }

    @discardableResult
    public func updateProfile(_ update: ProfileUpdate) async throws -> SocialUser {
        guard let profile = try fetchProfile(), profile.isSignedIn else {
            throw SocialError.notSignedIn
        }
        if let name = update.displayName {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { profile.displayName = trimmed }
        }
        if let emoji = update.avatarEmoji { profile.avatarEmoji = emoji }
        if let color = update.avatarColorRaw { profile.avatarColorRaw = color }
        if let bio = update.bio {
            let trimmed = bio?.trimmingCharacters(in: .whitespacesAndNewlines)
            profile.bio = (trimmed?.isEmpty ?? true) ? nil : trimmed
        }
        try save()
        return Self.user(from: profile)
    }

    // MARK: Внутреннее

    /// Единственная строка профиля (создаётся при первом входе).
    private func fetchProfile() throws -> UserProfile? {
        var descriptor = FetchDescriptor<UserProfile>(sortBy: [SortDescriptor(\.joinedAt)])
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    private func activateProfile(email: String) throws -> SocialUser {
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let profile: UserProfile
        if let existing = try fetchProfile() {
            profile = existing
        } else {
            profile = UserProfile(displayName: SocialUser.suggestedName(fromEmail: trimmedEmail))
            context.insert(profile)
        }
        profile.isSignedIn = true
        profile.email = trimmedEmail
        try save()
        return Self.user(from: profile)
    }

    private func save() throws {
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    static func user(from profile: UserProfile) -> SocialUser {
        SocialUser(
            id: profile.id,
            email: profile.email,
            displayName: profile.displayName,
            avatarEmoji: profile.avatarEmoji,
            avatarColorRaw: profile.avatarColorRaw,
            bio: profile.bio,
            joinedAt: profile.joinedAt,
            isRemote: false
        )
    }
}
