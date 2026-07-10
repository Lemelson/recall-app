import Testing
import Foundation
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
}
