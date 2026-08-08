import Foundation
import SwiftData
import RecallCore
import RecallSocial

/// Локальный социальный слой поверх SwiftData: рейтинги/комментарии/публикации
/// живут на устройстве и работают прямо сейчас; UI подписывает их честно
/// (stored only in the on-device Library).
/// Каталог отдаёт инжектированный CatalogProviding (встроенные стартовые колоды).
/// @MainActor: ModelContext не Sendable.
@MainActor
public final class LocalSocialBackend: SocialBackend {
    private let context: ModelContext
    private let catalogProvider: any CatalogProviding

    public init(context: ModelContext, catalog: any CatalogProviding = BundledCatalog()) {
        self.context = context
        self.catalogProvider = catalog
    }

    public nonisolated var isRemote: Bool { false }

    // MARK: Публикация

    public func publishDeck(_ publication: DeckPublication) async throws {
        // Повторная публикация обновляет запись, а не плодит дубликаты.
        if let existing = try record(for: publication.deckID) {
            existing.title = publication.title
            existing.cardCount = publication.cardCount
            existing.publishedAt = publication.publishedAt
            existing.shareCode = publication.shareCode
        } else {
            context.insert(PublishedDeckRecord(
                deckID: publication.deckID,
                title: publication.title,
                cardCount: publication.cardCount,
                publishedAt: publication.publishedAt,
                shareCode: publication.shareCode
            ))
        }
        try save()
    }

    public func unpublishDeck(deckID: UUID) async throws {
        try context.delete(model: PublishedDeckRecord.self, where: #Predicate { $0.deckID == deckID })
        try save()
    }

    // MARK: Каталог

    public func catalog() async throws -> [CommunityDeck] {
        catalogProvider.decks
    }

    public func searchCatalog(_ query: String) async throws -> [CommunityDeck] {
        catalogProvider.search(query)
    }

    // MARK: Рейтинги

    public func rate(deckID: String, stars: Int) async throws {
        let clamped = min(max(stars, 1), 5)
        if let existing = try rating(for: deckID) {
            existing.stars = clamped
            existing.updatedAt = .now
        } else {
            context.insert(DeckRating(deckID: deckID, stars: clamped))
        }
        try save()
    }

    /// Без сервера единственная оценка — собственная: average == yourStars,
    /// count == 1. Никаких выдуманных чужих голосов.
    public func ratingSummary(deckID: String) async throws -> RatingSummary {
        guard let row = try rating(for: deckID) else { return RatingSummary() }
        return RatingSummary(average: Double(row.stars), count: 1, yourStars: row.stars)
    }

    // MARK: Комментарии

    public func comments(deckID: String) async throws -> [SocialComment] {
        let descriptor = FetchDescriptor<DeckComment>(
            predicate: #Predicate { $0.deckID == deckID },
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        return try context.fetch(descriptor).map {
            SocialComment(id: $0.id, deckID: $0.deckID, authorName: $0.authorName,
                          text: $0.text, createdAt: $0.createdAt, isMine: $0.isMine)
        }
    }

    @discardableResult
    public func addComment(deckID: String, text: String) async throws -> SocialComment {
        let authorName = try signedInProfile()?.displayName ?? "You"
        let row = DeckComment(deckID: deckID, authorName: authorName, text: text)
        context.insert(row)
        try save()
        return SocialComment(id: row.id, deckID: deckID, authorName: authorName,
                             text: text, createdAt: row.createdAt, isMine: true)
    }

    // MARK: Лидерборд

    public func recordStudyActivity(on date: Date, reviewCount: Int) async throws {
        // Local streaks are derived directly from ReviewLog below, so a second
        // persisted activity ledger would create two competing sources of truth.
    }

    /// Реальный стрик пользователя (из ReviewLog, тем же калькулятором, что и
    /// экран статистики) среди явно помеченных сэмплов — настоящие соперники
    /// появятся с серверным сообществом.
    public func leaderboard() async throws -> [LeaderboardEntry] {
        var timestampsOnly = FetchDescriptor<ReviewLog>()
        timestampsOnly.propertiesToFetch = [\.timestamp]
        let calendar = Calendar.current
        let activeDays = Set(try context.fetch(timestampsOnly).map { calendar.startOfDay(for: $0.timestamp) })
        let streak = StreakCalculator.streaks(activeDays: activeDays).current

        let profile = try signedInProfile()
        let you = LeaderboardEntry(
            id: "local-user",
            displayName: profile?.displayName ?? "You",
            avatarEmoji: profile?.avatarEmoji ?? "🙂",
            streakDays: streak,
            isYou: true
        )
        return (Self.sampleEntries + [you]).sorted {
            $0.streakDays == $1.streakDays ? $0.isYou && !$1.isYou : $0.streakDays > $1.streakDays
        }
    }

    /// Preview leaderboard rows. `isSample` requires an explicit preview-data
    /// label in UI so they cannot be mistaken for real community accounts.
    static let sampleEntries: [LeaderboardEntry] = [
        LeaderboardEntry(id: "sample-1", displayName: "Maya", avatarEmoji: "🦉", streakDays: 21, isSample: true),
        LeaderboardEntry(id: "sample-2", displayName: "Tom", avatarEmoji: "🐢", streakDays: 12, isSample: true),
        LeaderboardEntry(id: "sample-3", displayName: "Ana", avatarEmoji: "🐝", streakDays: 6, isSample: true),
        LeaderboardEntry(id: "sample-4", displayName: "Leo", avatarEmoji: "🦁", streakDays: 3, isSample: true),
    ]

    // MARK: Внутреннее

    private func record(for deckID: UUID) throws -> PublishedDeckRecord? {
        var descriptor = FetchDescriptor<PublishedDeckRecord>(predicate: #Predicate { $0.deckID == deckID })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    private func rating(for deckID: String) throws -> DeckRating? {
        var descriptor = FetchDescriptor<DeckRating>(predicate: #Predicate { $0.deckID == deckID })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    private func signedInProfile() throws -> UserProfile? {
        var descriptor = FetchDescriptor<UserProfile>(predicate: #Predicate { $0.isSignedIn })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    private func save() throws {
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }
}
