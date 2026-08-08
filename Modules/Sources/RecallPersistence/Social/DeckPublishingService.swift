import Foundation
import SwiftData
import RecallCore
import RecallSharing
import RecallSocial

/// Публикация колоды в библиотеку: одна операция для обоих экранов
/// (контекстное меню Home и деталка колоды), чтобы штампы на Deck и запись
/// каталога не могли разъехаться. Также владеет минтингом кода обмена —
/// ShareDeckSheet идёт через тот же путь, дубликатов логики нет.
@MainActor
public struct DeckPublishingService {
    private let context: ModelContext
    private let social: any SocialBackend
    private let sharing: any SharingBackend

    public init(context: ModelContext, social: any SocialBackend, sharing: any SharingBackend) {
        self.context = context
        self.social = social
        self.sharing = sharing
    }

    /// Итог публикации для UI: код (если бэкенд кодов настроен) и честный флаг
    /// «запись только локальная» для подписи в интерфейсе.
    public struct PublishOutcome: Sendable {
        public let shareCode: String?
        public let isLocalOnly: Bool
    }

    /// Публикует полный template-aware снимок колоды и метаданные каталога.
    /// Обычная публикация НЕ создаёт share-code: это отдельное явное действие
    /// пользователя (`ensureShareCode` / `refreshShareCode`).
    @discardableResult
    public func publish(_ deck: Deck, now: Date = .now) async throws -> PublishOutcome {
        let profile = signedInProfile()
        let payload = DeckSharingService(context: context).export(
            deck,
            authorName: profile?.displayName
        )
        try await social.publishDeck(publication(
            for: deck,
            payload: payload,
            shareCode: deck.shareCode,
            publishedAt: now,
            profile: profile
        ))

        deck.isPublished = true
        deck.publishedAt = now
        deck.authorProfileID = profile?.id ?? deck.authorProfileID
        deck.updatedAt = now
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        return PublishOutcome(shareCode: deck.shareCode, isLocalOnly: !social.isRemote)
    }

    /// Снимает колоду с публикации. Код обмена не отзывается: уже разданные
    /// коды продолжают работать, честнее их не «ломать» молча.
    public func unpublish(_ deck: Deck, now: Date = .now) async throws {
        try await social.unpublishDeck(deckID: deck.id)
        deck.isPublished = false
        deck.publishedAt = nil
        deck.updatedAt = now
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Код обмена колоды: существующий переиспользуется (повторный шаринг не
    /// плодит строки на сервере), новый минтится и персистится в deck.shareCode.
    /// Общий путь ShareDeckSheet и публикации.
    public func ensureShareCode(for deck: Deck, now: Date = .now) async throws -> String {
        if let code = deck.shareCode { return code }
        return try await mintShareCode(for: deck, now: now)
    }

    /// Явное обновление кода: минтит НОВЫЙ код для текущего снимка колоды.
    /// Строки шаринга insert-only: старый код продолжает отдавать прежний
    /// снимок (уже разданные коды не ломаем), его строка просто перестаёт
    /// быть привязанной к колоде. UI («Update code») идёт только через этот
    /// путь — тот же минтинг и персист, что и у публикации.
    @discardableResult
    public func refreshShareCode(for deck: Deck, now: Date = .now) async throws -> String {
        let profile = signedInProfile()
        let payload = DeckSharingService(context: context).export(
            deck,
            authorName: profile?.displayName
        )
        // The sharing table is insert-only. If the catalog update fails, this
        // new row may be orphaned, but the user's existing local/catalog code
        // remains untouched.
        let code = try await sharing.publish(payload).rawValue
        if deck.isPublished {
            try await social.publishDeck(publication(
                for: deck,
                payload: payload,
                shareCode: code,
                publishedAt: deck.publishedAt ?? now,
                profile: profile
            ))
        }
        try persistShareCode(code, on: deck, now: now)
        return code
    }

    // MARK: Внутреннее

    private func publication(
        for deck: Deck,
        payload: SharedDeck,
        shareCode: String?,
        publishedAt: Date,
        profile: UserProfile?
    ) -> DeckPublication {
        let languageDeck = deck.schedulerType == .language
            || deck.noteTypeID == .languageTriple
            || deck.noteTypeID == .serbianTravel
        return DeckPublication(
            deckID: deck.id,
            title: deck.name,
            cardCount: deck.cards.count,
            authorName: profile?.displayName,
            shareCode: shareCode,
            category: languageDeck ? "Languages" : "Community",
            symbol: languageDeck ? "character.bubble.fill" : "rectangle.stack.fill",
            tintHex: Self.tintHex(deck.colorHex) ?? 0x6C5CE7,
            summary: payload.summary,
            payload: payload,
            publishedAt: publishedAt
        )
    }

    private func mintShareCode(for deck: Deck, now: Date) async throws -> String {
        let exported = DeckSharingService(context: context).export(deck)
        let code = try await sharing.publish(exported).rawValue
        try persistShareCode(code, on: deck, now: now)
        return code
    }

    private func persistShareCode(_ code: String, on deck: Deck, now: Date) throws {
        let previousCode = deck.shareCode
        let previousSharedAt = deck.sharedAt
        let previousUpdatedAt = deck.updatedAt
        deck.shareCode = code
        deck.sharedAt = now
        deck.updatedAt = now
        do {
            try context.save()
        } catch {
            context.rollback()
            deck.shareCode = previousCode
            deck.sharedAt = previousSharedAt
            deck.updatedAt = previousUpdatedAt
            throw error
        }
    }

    private func signedInProfile() -> UserProfile? {
        var descriptor = FetchDescriptor<UserProfile>(predicate: #Predicate { $0.isSignedIn })
        descriptor.fetchLimit = 1
        return (try? context.fetch(descriptor))?.first
    }

    private static func tintHex(_ value: String?) -> UInt32? {
        guard var value else { return nil }
        value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") { value.removeFirst() }
        guard value.count == 6 else { return nil }
        return UInt32(value, radix: 16)
    }
}
