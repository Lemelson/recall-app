import Foundation
import SwiftData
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

    /// Публикует колоду: создаёт/обновляет запись каталога через SocialBackend,
    /// штампует deck.isPublished/publishedAt/sharedAt/authorProfileID и — когда
    /// настроен бэкенд шаринга — минтит код обмена с персистом в deck.shareCode.
    @discardableResult
    public func publish(_ deck: Deck, now: Date = .now) async throws -> PublishOutcome {
        // Код обмена: только при настроенном бэкенде; существующий код переиспользуется.
        var shareCode = deck.shareCode
        if sharing.isConfigured, shareCode == nil {
            shareCode = try await mintShareCode(for: deck, now: now)
        }

        let profile = signedInProfile()
        try await social.publishDeck(publication(for: deck, shareCode: shareCode, publishedAt: now, profile: profile))

        deck.isPublished = true
        deck.publishedAt = now
        deck.sharedAt = deck.sharedAt ?? now
        deck.authorProfileID = profile?.id ?? deck.authorProfileID
        deck.updatedAt = now
        try context.save()
        return PublishOutcome(shareCode: shareCode, isLocalOnly: !social.isRemote)
    }

    /// Снимает колоду с публикации. Код обмена не отзывается: уже разданные
    /// коды продолжают работать, честнее их не «ломать» молча.
    public func unpublish(_ deck: Deck, now: Date = .now) async throws {
        try await social.unpublishDeck(deckID: deck.id)
        deck.isPublished = false
        deck.publishedAt = nil
        deck.updatedAt = now
        try context.save()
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
        let code = try await mintShareCode(for: deck, now: now)
        if deck.isPublished {
            // Запись каталога получает новый код тем же publishDeck-путём
            // (upsert) — Library и лист публикации показывают один код.
            try await social.publishDeck(publication(
                for: deck, shareCode: code,
                publishedAt: deck.publishedAt ?? now,
                profile: signedInProfile()
            ))
        }
        return code
    }

    // MARK: Внутреннее

    private func publication(for deck: Deck, shareCode: String?, publishedAt: Date, profile: UserProfile?) -> DeckPublication {
        DeckPublication(
            deckID: deck.id,
            title: deck.name,
            cardCount: deck.cards.count,
            authorName: profile?.displayName,
            shareCode: shareCode,
            publishedAt: publishedAt
        )
    }

    private func mintShareCode(for deck: Deck, now: Date) async throws -> String {
        let exported = DeckSharingService(context: context).export(deck)
        let code = try await sharing.publish(exported).rawValue
        deck.shareCode = code
        deck.sharedAt = now
        deck.updatedAt = now
        try context.save()
        return code
    }

    private func signedInProfile() -> UserProfile? {
        var descriptor = FetchDescriptor<UserProfile>(predicate: #Predicate { $0.isSignedIn })
        descriptor.fetchLimit = 1
        return (try? context.fetch(descriptor))?.first
    }
}
