import Testing
import Foundation
import RecallSharing
@testable import RecallSocial

@Suite("Credentials validation")
struct CredentialsValidatorTests {
    @Test("Валидные email проходят")
    func validEmails() {
        #expect(CredentialsValidator.isValidEmail("maria@example.com"))
        #expect(CredentialsValidator.isValidEmail("  a.b+tag@sub.domain.io "))
    }

    @Test("Невалидные email отклоняются")
    func invalidEmails() {
        #expect(!CredentialsValidator.isValidEmail(""))
        #expect(!CredentialsValidator.isValidEmail("plainaddress"))
        #expect(!CredentialsValidator.isValidEmail("@example.com"))
        #expect(!CredentialsValidator.isValidEmail("a@nodot"))
        #expect(!CredentialsValidator.isValidEmail("a b@example.com"))
        #expect(!CredentialsValidator.isValidEmail("a@b@c.com"))
    }

    @Test("Пароль: минимум 8 символов")
    func passwordLength() {
        #expect(!CredentialsValidator.isValidPassword("1234567"))
        #expect(CredentialsValidator.isValidPassword("12345678"))
    }

    @Test("Имя из email: локальная часть, фолбэк — Learner")
    func suggestedName() {
        #expect(SocialUser.suggestedName(fromEmail: "maria@example.com") == "maria")
        #expect(SocialUser.suggestedName(fromEmail: "") == "Learner")
    }
}

@Suite("Bundled catalog")
struct BundledCatalogTests {
    private let catalog = BundledCatalog()

    @Test("Все колоды каталога содержат карточки и помечены кураторскими")
    func decksHaveContent() {
        #expect(!catalog.decks.isEmpty)
        for deck in catalog.decks {
            #expect(!deck.cards.isEmpty, "\(deck.id) без карточек")
            #expect(deck.curated)
            #expect(!deck.authorName.isEmpty)
            #expect(deck.installPayload.cards.count == deck.cardCount)
            if deck.sharedDeck == nil {
                #expect(deck.installPayload.noteTypeID == "basic")
            }
        }
    }

    @Test("Поиск находит по summary, а не только по названию")
    func searchBySummary() {
        let results = catalog.search("bones")   // слово только в summary анатомии
        #expect(results.contains { $0.id == "anatomy-basics" })
        #expect(catalog.search("  ").isEmpty)
    }

    @Test("Фильтр по категории согласован со списком категорий")
    func categoriesConsistent() {
        for category in catalog.categories {
            let decks = catalog.decks(in: category.id)
            #expect(decks.allSatisfy { $0.category == category.id })
        }
        #expect(catalog.decks(in: "Nonexistent").isEmpty)
    }

    @Test("Сербские runtime-колоды доступны в Library целиком")
    func serbianDecksShipInRuntimeCatalog() {
        let expectedIDs = [
            "serbian-01-survival",
            "serbian-02-social",
            "serbian-03-dating",
        ]
        let serbianDecks = catalog.decks.filter { expectedIDs.contains($0.id) }

        #expect(serbianDecks.map(\.id) == expectedIDs)
        #expect(serbianDecks.map(\.cardCount) == [90, 45, 30])
        #expect(serbianDecks.reduce(0) { $0 + $1.cardCount } == 165)
        #expect(serbianDecks.allSatisfy { $0.category == "Languages" })
        #expect(catalog.search("serbian").map(\.id).contains("serbian-01-survival"))

        let survival = serbianDecks.first
        #expect(survival?.installPayload.noteTypeID == "language.serbian.travel")
        #expect(survival?.installPayload.schedulerType == "language")
        #expect(survival?.installPayload.cards.allSatisfy { card in
            card.reverse == true
                && card.fields["cueRU"]?.isEmpty == false
                && card.fields["cueEN"]?.isEmpty == false
                && card.fields["serbianCyrillic"]?.isEmpty == false
                && card.fields["serbianLatin"]?.isEmpty == false
                && card.fields["pronunciation"]?.isEmpty == false
                && card.fields["usage"]?.isEmpty == false
        } == true)
    }

    @Test("Отсутствующие runtime-ресурсы не скрываются и не роняют каталог")
    func missingSerbianResourcesAreReported() {
        let catalog = BundledCatalog(resourceBundle: StubInfoBundle.make([:]))

        #expect(catalog.decks.count == 7)
        #expect(catalog.availabilityNotice?.contains("Serbian") == true)
    }

    @Test("Remote-каталог обновляет совпадающие записи и добавляет новые без дублей")
    func remoteCatalogMergesByStableID() {
        let bundled = [
            CommunityDeck(
                id: "shared", title: "Bundled old", category: "Languages",
                symbol: "book", tintHex: 0x111111, summary: "Old",
                cards: [CommunityCard("Q", "A")]
            ),
            CommunityDeck(
                id: "offline", title: "Offline", category: "Math",
                symbol: "function", tintHex: 0x222222, summary: "Bundled only",
                cards: [CommunityCard("1+1", "2")]
            ),
        ]
        let remote = [
            CommunityDeck(
                id: "shared", title: "Remote fresh", category: "Languages",
                symbol: "cloud", tintHex: 0x333333, summary: "Updated from server",
                cards: [CommunityCard("Ćao", "Привет")]
            ),
            CommunityDeck(
                id: "remote", title: "Remote Serbian", category: "Languages",
                symbol: "cloud", tintHex: 0x444444, summary: "Server only",
                cards: [CommunityCard("Hvala", "Спасибо")]
            ),
            CommunityDeck(
                id: "remote", title: "Remote duplicate", category: "Languages",
                symbol: "cloud", tintHex: 0x555555, summary: "Server latest; must not duplicate",
                cards: [CommunityCard("Molim", "Пожалуйста")]
            ),
        ]

        let merged = CommunityCatalogMerge.merge(bundled: bundled, remote: remote)

        #expect(merged.map(\.id) == ["shared", "offline", "remote"])
        #expect(merged.first?.title == "Remote fresh")
        #expect(merged.last?.title == "Remote duplicate")
        #expect(CommunityCatalogMerge.search("server", in: merged).map(\.id) == ["shared", "remote"])
    }
}

@Suite("Supabase skeletons honesty")
struct SupabaseSkeletonTests {
    @Test("Auth-бэкенд без ключей честно бросает notConfigured")
    func authNotConfigured() async {
        let backend = SupabaseAuthBackend(configuration: SocialConfiguration())
        await #expect(throws: SocialError.notConfigured) {
            _ = try await backend.signIn(email: "a@b.co", password: "12345678")
        }
        await #expect(throws: SocialError.notConfigured) {
            _ = try await backend.signUp(email: "a@b.co", password: "12345678")
        }
        // Без сессии currentUser — nil, а не ошибка (экран профиля не падает).
        let user = try? await backend.currentUser()
        #expect(user == nil)
    }

    @Test("Social-бэкенд без ключей честно бросает notConfigured")
    func socialNotConfigured() async {
        let backend = SupabaseSocialBackend(configuration: SocialConfiguration())
        await #expect(throws: SocialError.notConfigured) {
            try await backend.rate(deckID: "x", stars: 5)
        }
        await #expect(throws: SocialError.notConfigured) {
            _ = try await backend.leaderboard()
        }
        await #expect(throws: SocialError.notConfigured) {
            try await backend.publishDeck(DeckPublication(deckID: UUID(), title: "T", cardCount: 1))
        }
    }

    @Test("Оба Supabase-бэкенда представляются серверными (isRemote)")
    func remoteFlags() {
        #expect(SupabaseAuthBackend(configuration: SocialConfiguration()).isRemote)
        #expect(SupabaseSocialBackend(configuration: SocialConfiguration()).isRemote)
    }

    @Test("owner_key установки стабилен между обращениями (упор рейтингового upsert'а)")
    func installationOwnerKeyIsStable() throws {
        let suite = "owner-key-test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let first = SupabaseSocialBackend.installationOwnerKey(defaults: defaults)
        let second = SupabaseSocialBackend.installationOwnerKey(defaults: defaults)
        #expect(!first.isEmpty)
        // Один и тот же ключ — иначе upsert по (deck_id, owner_key) плодил бы строки.
        #expect(first == second)
    }
}

// Finding I: плейсхолдеры из Secrets.local.xcconfig.example не должны
// «конфигурировать» социальный слой (зеркало SharingConfiguration).
@Suite("Social configuration placeholder rejection")
struct SocialConfigurationPlaceholderTests {
    @Test("Значения-плейсхолдеры («your-…») игнорируются")
    func placeholdersRejected() {
        let config = SocialConfiguration()
        config.loadFromBundle(StubInfoBundle.make([
            "SUPABASE_URL": "https://your-project-ref.supabase.co",
            "SUPABASE_ANON_KEY": "your-anon-public-key",
        ]))
        #expect(config.supabaseURL == nil)
        #expect(config.supabaseAnonKey == nil)
        #expect(!config.isConfigured)
    }

    @Test("Реальные значения проходят")
    func realValuesAccepted() {
        let config = SocialConfiguration()
        config.loadFromBundle(StubInfoBundle.make([
            "SUPABASE_URL": "https://abcd1234.supabase.co",
            "SUPABASE_ANON_KEY": "eyJhbGciOiJIUzI1NiIs",
        ]))
        #expect(config.supabaseURL?.host() == "abcd1234.supabase.co")
        #expect(config.isConfigured)
    }

    @Test("Небезопасные и локальные URL не включают социальный бэкенд")
    func insecureAndLocalURLsRejected() {
        for value in [
            "http://abcd1234.supabase.co",
            "file:///tmp/supabase",
            "custom://abcd1234.supabase.co",
            "https://localhost",
            "https://127.0.0.1",
            "https://[::1]",
        ] {
            let config = SocialConfiguration()
            config.loadFromBundle(StubInfoBundle.make([
                "SUPABASE_URL": value,
                "SUPABASE_ANON_KEY": "eyJhbGciOiJIUzI1NiIs",
            ]))
            #expect(config.supabaseURL == nil, "Accepted unsafe Supabase URL: \(value)")
            #expect(!config.isConfigured)
        }
    }

    @Test("Публичный setter также отклоняет небезопасный URL")
    func directUnsafeURLAssignmentRejected() {
        let config = SocialConfiguration()
        config.supabaseURL = URL(string: "http://abcd1234.supabase.co")
        config.supabaseAnonKey = "eyJhbGciOiJIUzI1NiIs"

        #expect(config.supabaseURL == nil)
        #expect(!config.isConfigured)
    }
}

/// Bundle-стаб: отдаёт «Info.plist»-значения из словаря.
private final class StubInfoBundle: Bundle, @unchecked Sendable {
    // Свой designated init у сабкласса Bundle отключил бы унаследованный init(path:),
    // в который делегирует init(url:) — поэтому значения задаются после создания.
    var values: [String: String] = [:]
    override func object(forInfoDictionaryKey key: String) -> Any? { values[key] }
    static func make(_ values: [String: String]) -> StubInfoBundle {
        // Путь должен быть уникальным: для уже известного пути NSBundle вернёт
        // закэшированный экземпляр (Bundle.main), минуя сабкласс.
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let bundle = StubInfoBundle(path: dir.path)!
        bundle.values = values
        return bundle
    }
}
