import Testing
import Foundation
import SwiftData
import RecallCore
import RecallSharing
import RecallSocial
import RecallScheduling
@testable import RecallPersistence

// Тесты раунда 5: локальные Auth/Social-бэкенды и публикация колод —
// на реальном SwiftData-стеке (паттерн StudyLoopTests).
@MainActor
@Suite("Local auth backend", .serialized)
struct LocalAuthBackendTests {
    private func makeStack() throws -> (container: ModelContainer, context: ModelContext) {
        let container = try RecallModelContainer.make(inMemory: true)
        return (container, container.mainContext)
    }

    @Test("signUp создаёт офлайн-профиль; currentUser его возвращает")
    func signUpCreatesProfile() async throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let auth = LocalAuthBackend(context: context)

        #expect(try await auth.currentUser() == nil)
        let user = try await auth.signUp(email: "maria@example.com", password: "12345678")
        #expect(user.displayName == "maria")   // имя из email
        #expect(user.email == "maria@example.com")
        #expect(!user.isRemote)                 // честно: профиль офлайн

        let current = try await auth.currentUser()
        #expect(current == user)
        // Пароль нигде не хранится — в сторе только профиль.
        #expect(try context.fetch(FetchDescriptor<UserProfile>()).count == 1)
    }

    @Test("signOut деактивирует, повторный signIn возвращает тот же профиль")
    func signOutKeepsProfile() async throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let auth = LocalAuthBackend(context: context)

        let created = try await auth.signUp(email: "a@b.co", password: "12345678")
        try await auth.signOut()
        #expect(try await auth.currentUser() == nil)
        // Данные не удалены — только сессия.
        #expect(try context.fetch(FetchDescriptor<UserProfile>()).count == 1)

        let again = try await auth.signIn(email: "a@b.co", password: "87654321")
        #expect(again.id == created.id)   // тот же пользователь, не дубликат
        #expect(try context.fetch(FetchDescriptor<UserProfile>()).count == 1)
    }

    @Test("updateProfile меняет поля частично; вне сессии — notSignedIn")
    func updateProfile() async throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let auth = LocalAuthBackend(context: context)

        await #expect(throws: SocialError.notSignedIn) {
            _ = try await auth.updateProfile(ProfileUpdate(displayName: "X"))
        }

        _ = try await auth.signUp(email: "a@b.co", password: "12345678")
        let updated = try await auth.updateProfile(ProfileUpdate(
            displayName: "Maria", avatarEmoji: "🐼", avatarColorRaw: "E8537A", bio: .some("Hi")
        ))
        #expect(updated.displayName == "Maria")
        #expect(updated.avatarEmoji == "🐼")
        #expect(updated.avatarColorRaw == "E8537A")
        #expect(updated.bio == "Hi")

        // Частичный апдейт: nil-поля не трогаются, пустое имя игнорируется.
        let partial = try await auth.updateProfile(ProfileUpdate(displayName: "  "))
        #expect(partial.displayName == "Maria")
        #expect(partial.avatarEmoji == "🐼")
    }
}

@MainActor
@Suite("Local social backend", .serialized)
struct LocalSocialBackendTests {
    private func makeStack() throws -> (container: ModelContainer, context: ModelContext) {
        let container = try RecallModelContainer.make(inMemory: true)
        return (container, container.mainContext)
    }

    @Test("rate — upsert: повторная оценка не плодит строк")
    func rateUpserts() async throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let social = LocalSocialBackend(context: context)

        #expect(try await social.ratingSummary(deckID: "anatomy-basics") == RatingSummary())

        try await social.rate(deckID: "anatomy-basics", stars: 4)
        try await social.rate(deckID: "anatomy-basics", stars: 5)
        let summary = try await social.ratingSummary(deckID: "anatomy-basics")
        // Честная сводка: одна собственная оценка, без выдуманных голосов.
        #expect(summary == RatingSummary(average: 5, count: 1, yourStars: 5))
        #expect(try context.fetch(FetchDescriptor<DeckRating>()).count == 1)

        // Значения зажимаются в 1...5.
        try await social.rate(deckID: "anatomy-basics", stars: 9)
        #expect(try await social.ratingSummary(deckID: "anatomy-basics").yourStars == 5)
    }

    @Test("Комментарии: автор — имя профиля, isMine, сортировка новые сверху")
    func commentsRoundTrip() async throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let social = LocalSocialBackend(context: context)

        // Без профиля автор — «You».
        _ = try await social.addComment(deckID: "d1", text: "First")
        // С профилем — displayName.
        _ = try await LocalAuthBackend(context: context).signUp(email: "maria@example.com", password: "12345678")
        _ = try await social.addComment(deckID: "d1", text: "Second")

        let comments = try await social.comments(deckID: "d1")
        #expect(comments.count == 2)
        #expect(comments.first?.text == "Second")
        #expect(comments.first?.authorName == "maria")
        #expect(comments.allSatisfy { $0.isMine })
        // Комментарии другой колоды не подмешиваются.
        #expect(try await social.comments(deckID: "d2").isEmpty)
    }

    @Test("publish/unpublish: запись каталога создаётся, обновляется и удаляется")
    func publishRoundTrip() async throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let social = LocalSocialBackend(context: context)
        let deckID = UUID()

        try await social.publishDeck(DeckPublication(deckID: deckID, title: "Serbian", cardCount: 10))
        try await social.publishDeck(DeckPublication(deckID: deckID, title: "Serbian v2", cardCount: 12))
        let records = try context.fetch(FetchDescriptor<PublishedDeckRecord>())
        #expect(records.count == 1)   // upsert, не дубликат
        #expect(records.first?.title == "Serbian v2")
        #expect(records.first?.cardCount == 12)

        try await social.unpublishDeck(deckID: deckID)
        #expect(try context.fetch(FetchDescriptor<PublishedDeckRecord>()).isEmpty)
    }

    @Test("Каталог отдаётся через инжектированный провайдер")
    func catalogServed() async throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let social = LocalSocialBackend(context: context, catalog: BundledCatalog())

        let decks = try await social.catalog()
        #expect(decks.map(\.id) == BundledCatalog().decks.map(\.id))
        #expect(try await social.searchCatalog("bones").contains { $0.id == "anatomy-basics" })
    }

    @Test("Лидерборд: реальный стрик пользователя среди помеченных сэмплов")
    func leaderboardHonesty() async throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        NoteTypeRegistry.shared.registerBuiltins()
        Schedulers.registerBuiltins()

        // Сеем два подряд дня занятий (вчера и сегодня) → стрик 2.
        let calendar = Calendar.current
        for dayOffset in [-1, 0] {
            let ts = calendar.date(byAdding: .day, value: dayOffset, to: .now)!
            let log = ReviewLog(
                cardID: UUID(), deckID: UUID(), reviewStateID: nil, sessionID: nil,
                rating: .good, direction: .forward, stateBefore: .notStudied,
                timestamp: ts, intervalBefore: 0, intervalAfter: 60, responseTimeMs: 500
            )
            context.insert(log)
        }
        try context.save()

        let social = LocalSocialBackend(context: context)
        let entries = try await social.leaderboard()

        let you = try #require(entries.first { $0.isYou })
        #expect(you.streakDays == 2)
        #expect(!you.isSample)   // собственная строка — не сэмпл
        // Все остальные строки — явно помеченные сэмплы (никаких фейковых «реальных» людей).
        #expect(entries.filter { !$0.isYou }.allSatisfy { $0.isSample })
        // Сортировка по убыванию стрика.
        #expect(entries.map(\.streakDays) == entries.map(\.streakDays).sorted(by: >))
    }
}

@MainActor
@Suite("Social backend composition", .serialized)
struct SocialStackTests {
    @Test("Валидная Supabase-конфигурация выбирает remote; пустая остаётся local")
    func configurationSelectsBackends() throws {
        let container = try RecallModelContainer.make(inMemory: true)
        defer { withExtendedLifetime(container) {} }

        let local = SocialStack.makeBackends(
            context: container.mainContext,
            configuration: SocialConfiguration()
        )
        #expect(!local.auth.isRemote)
        #expect(!local.social.isRemote)

        let configured = SocialConfiguration()
        configured.supabaseURL = URL(string: "https://abcd1234.supabase.co")
        configured.supabaseAnonKey = "eyJhbGciOiJIUzI1NiIs"
        let remote = SocialStack.makeBackends(
            context: container.mainContext,
            configuration: configured
        )
        #expect(remote.auth.isRemote)
        #expect(remote.social.isRemote)
    }
}

@MainActor
@Suite("Deck publishing service", .serialized)
struct DeckPublishingServiceTests {
    private func makeStack() throws -> (container: ModelContainer, context: ModelContext) {
        NoteTypeRegistry.shared.registerBuiltins()
        Schedulers.registerBuiltins()
        let container = try RecallModelContainer.make(inMemory: true)
        return (container, container.mainContext)
    }

    @Test("publish штампует колоду и создаёт запись; unpublish откатывает")
    func publishStampsDeck() async throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let deck = try DeckRepository(context: context).createDeck(name: "Pub", noteTypeID: .basic)
        try CardRepository(context: context).addCard(
            to: deck, fieldValues: ["front": .text("Q"), "back": .text("A")], reverse: false
        )
        _ = try await LocalAuthBackend(context: context).signUp(email: "maria@example.com", password: "12345678")

        let service = DeckPublishingService(
            context: context,
            social: LocalSocialBackend(context: context),
            sharing: SupabaseSharingBackend(configuration: SharingConfiguration())   // не сконфигурирован
        )
        let outcome = try await service.publish(deck)

        // Бэкенд кодов не настроен → кода нет, но публикация не падает.
        #expect(outcome.shareCode == nil)
        #expect(outcome.isLocalOnly)
        #expect(deck.isPublished)
        #expect(deck.publishedAt != nil)
        #expect(deck.sharedAt == nil) // publication and explicit sharing are separate actions
        #expect(deck.authorProfileID != nil)

        let record = try #require(try context.fetch(FetchDescriptor<PublishedDeckRecord>()).first)
        #expect(record.deckID == deck.id)
        #expect(record.title == "Pub")
        #expect(record.cardCount == 1)

        try await service.unpublish(deck)
        #expect(!deck.isPublished)
        #expect(deck.publishedAt == nil)
        #expect(try context.fetch(FetchDescriptor<PublishedDeckRecord>()).isEmpty)
    }

    @Test("publish отправляет rich payload с metadata, но не минтит share-code")
    func publishUsesRichPayloadWithoutImplicitShareCode() async throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let deck = try DeckRepository(context: context).createDeck(
            name: "Serbian",
            schedulerType: .language,
            noteTypeID: .serbianTravel,
            newCardsPerDayLimit: 6
        )
        try CardRepository(context: context).addCard(
            to: deck,
            fieldValues: [
                "cueRU": .text("Спасибо"),
                "cueEN": .text("Thank you"),
                "serbianCyrillic": .text("Хвала"),
                "serbianLatin": .text("Hvala"),
                "pronunciation": .text("хва́ла"),
                "usage": .text("Универсальная благодарность."),
            ],
            reverse: true,
            tags: ["serbian", "travel"]
        )
        let social = RecordingSocialBackend()
        let sharing = SequenceSharingBackend()
        let service = DeckPublishingService(context: context, social: social, sharing: sharing)

        let outcome = try await service.publish(deck)
        let publication = try #require(await social.latestPublication())
        let payload = try #require(publication.payload)

        #expect(outcome.shareCode == nil)
        #expect(sharing.publishCount == 0)
        #expect(deck.shareCode == nil)
        #expect(deck.sharedAt == nil)
        #expect(publication.category == "Languages")
        #expect(!publication.symbol.isEmpty)
        #expect(publication.cardCount == 1)
        #expect(payload.noteTypeID == NoteTypeIdentifier.serbianTravel.rawValue)
        #expect(payload.schedulerType == SchedulerIdentifier.language.rawValue)
        #expect(payload.newCardsPerDayLimit == 6)
        #expect(payload.cards.first?.reverse == true)
        #expect(payload.cards.first?.fields["serbianLatin"] == "Hvala")
        #expect(payload.cards.first?.tags == ["serbian", "travel"])
    }

    @Test("ensureShareCode: существующий код переиспользуется без сети")
    func ensureShareCodeReusesExisting() async throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let deck = try DeckRepository(context: context).createDeck(name: "Coded", noteTypeID: .basic)
        deck.shareCode = "AB23CD4E"
        try context.save()

        let service = DeckPublishingService(
            context: context,
            social: LocalSocialBackend(context: context),
            sharing: SupabaseSharingBackend(configuration: SharingConfiguration())
        )
        // Несконфигурированный бэкенд упал бы при минтинге — но код уже есть.
        #expect(try await service.ensureShareCode(for: deck) == "AB23CD4E")
    }

    // Finding E: «Update code» минтит НОВЫЙ код (строки insert-only) и
    // синхронизирует запись каталога тем же publishDeck-путём.
    @Test("refreshShareCode минтит новый код и обновляет запись каталога")
    func refreshShareCodeMintsNewCode() async throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let deck = try DeckRepository(context: context).createDeck(name: "Snap", noteTypeID: .basic)
        try CardRepository(context: context).addCard(
            to: deck, fieldValues: ["front": .text("Q"), "back": .text("A")], reverse: false
        )

        let sharing = SequenceSharingBackend()
        let service = DeckPublishingService(
            context: context,
            social: LocalSocialBackend(context: context),
            sharing: sharing
        )
        let outcome = try await service.publish(deck)
        #expect(outcome.shareCode == nil)
        #expect(sharing.publishCount == 0)
        let firstCode = try await service.ensureShareCode(for: deck)

        let secondCode = try await service.refreshShareCode(for: deck)
        #expect(secondCode != firstCode)              // именно новый код, не reuse
        #expect(deck.shareCode == secondCode)         // персист на колоде
        let record = try #require(try context.fetch(FetchDescriptor<PublishedDeckRecord>()).first)
        #expect(record.shareCode == secondCode)       // запись каталога не разъехалась
        #expect(sharing.publishCount == 2)            // старая строка просто не референсится
    }

    @Test("refreshShareCode не меняет локальный код, если обновление каталога упало")
    func refreshShareCodeKeepsLocalStateOnCatalogFailure() async throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let deck = try DeckRepository(context: context).createDeck(name: "Atomic", noteTypeID: .basic)
        try CardRepository(context: context).addCard(
            to: deck, fieldValues: ["front": .text("Q"), "back": .text("A")], reverse: false
        )
        let oldSharedAt = Date(timeIntervalSince1970: 1_700_000_000)
        deck.shareCode = "OLDCODE1"
        deck.sharedAt = oldSharedAt
        deck.isPublished = true
        deck.publishedAt = oldSharedAt
        try context.save()

        let social = RecordingSocialBackend(publishError: .http(503, nil))
        let sharing = SequenceSharingBackend()
        let service = DeckPublishingService(context: context, social: social, sharing: sharing)

        await #expect(throws: SocialError.http(503, nil)) {
            _ = try await service.refreshShareCode(for: deck)
        }
        #expect(sharing.publishCount == 1) // remote sharing row can be orphaned; API is insert-only
        #expect(deck.shareCode == "OLDCODE1")
        #expect(deck.sharedAt == oldSharedAt)
    }

    // Finding D: удаление колоды не оставляет осиротевшую запись публикации.
    @Test("Удаление колоды удаляет её запись публикации")
    func deleteRemovesPublishedRecord() async throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let repo = DeckRepository(context: context)
        let deck = try repo.createDeck(name: "Doomed", noteTypeID: .basic)
        try CardRepository(context: context).addCard(
            to: deck, fieldValues: ["front": .text("Q"), "back": .text("A")], reverse: false
        )
        let other = try repo.createDeck(name: "Kept", noteTypeID: .basic)
        try CardRepository(context: context).addCard(
            to: other, fieldValues: ["front": .text("Q2"), "back": .text("A2")], reverse: false
        )

        let service = DeckPublishingService(
            context: context,
            social: LocalSocialBackend(context: context),
            sharing: SupabaseSharingBackend(configuration: SharingConfiguration())
        )
        _ = try await service.publish(deck)
        _ = try await service.publish(other)
        // Локальная оценка КАТАЛОЖНОЙ колоды — она обязана пережить удаление.
        try await LocalSocialBackend(context: context).rate(deckID: "anatomy-basics", stars: 5)
        #expect(try context.fetch(FetchDescriptor<PublishedDeckRecord>()).count == 2)

        try repo.delete(deck)

        let records = try context.fetch(FetchDescriptor<PublishedDeckRecord>())
        #expect(records.count == 1)                   // чужая запись не задета
        #expect(records.first?.deckID == other.id)
        // Рейтинги каталога ключуются строковыми id — их чистка не касается.
        #expect(try context.fetch(FetchDescriptor<DeckRating>()).count == 1)
    }
}

/// Фейковый сконфигурированный бэкенд кодов: каждый publish выдаёт следующий
/// код — позволяет проверить «Update code» без сети.
private final class SequenceSharingBackend: SharingBackend, @unchecked Sendable {
    private(set) var publishCount = 0
    var isConfigured: Bool { true }

    func publish(_ deck: SharedDeck) async throws -> ShareCode {
        publishCount += 1
        return ShareCode(rawValue: "CODE\(String(format: "%04d", publishCount))")
    }

    func fetch(_ code: ShareCode) async throws -> SharedDeck {
        throw SharingError.codeNotFound
    }
}

private actor RecordingSocialBackend: SocialBackend {
    nonisolated let isRemote = true
    private let publishError: SocialError?
    private var publications: [DeckPublication] = []

    init(publishError: SocialError? = nil) {
        self.publishError = publishError
    }

    func publishDeck(_ publication: DeckPublication) async throws {
        if let publishError { throw publishError }
        publications.append(publication)
    }

    func latestPublication() -> DeckPublication? { publications.last }

    func unpublishDeck(deckID: UUID) async throws {}
    func catalog() async throws -> [CommunityDeck] { [] }
    func searchCatalog(_ query: String) async throws -> [CommunityDeck] { [] }
    func rate(deckID: String, stars: Int) async throws {}
    func ratingSummary(deckID: String) async throws -> RatingSummary { RatingSummary() }
    func comments(deckID: String) async throws -> [SocialComment] { [] }
    func addComment(deckID: String, text: String) async throws -> SocialComment {
        SocialComment(deckID: deckID, authorName: "Tester", text: text)
    }
    func recordStudyActivity(on date: Date, reviewCount: Int) async throws {}
    func leaderboard() async throws -> [LeaderboardEntry] { [] }
}
