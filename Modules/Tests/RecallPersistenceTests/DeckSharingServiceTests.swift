import Testing
import Foundation
import SwiftData
import RecallCore
import RecallSharing
import RecallScheduling
@testable import RecallPersistence

// Установка переносимых колод (SharedDeck → Deck) на реальном SwiftData-стеке.
@MainActor
@Suite("Deck sharing install", .serialized)
struct DeckSharingServiceTests {
    private func makeStack() throws -> (container: ModelContainer, context: ModelContext) {
        NoteTypeRegistry.shared.registerBuiltins()
        Schedulers.registerBuiltins()
        let container = try RecallModelContainer.make(inMemory: true)
        return (container, container.mainContext)
    }

    private var sample: SharedDeck {
        SharedDeck(
            name: "Serbian basics",
            summary: "Travel phrases",
            authorName: "Maria",
            noteTypeID: "basic",
            schedulerType: "sm2",
            newCardsPerDayLimit: 7,
            reviewsPerDayLimit: 80,
            cards: [
                SharedCard(front: "Hello", back: "Zdravo", reverse: true),
                SharedCard(fields: ["front": "Thanks", "back": "Hvala"], tags: ["phrases"]),
            ]
        )
    }

    @Test("install: полный round-trip — карточки, теги, состояния повторения")
    func installRoundTrip() throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let service = DeckSharingService(context: context)

        let deck = try service.install(sample, sourceLibraryID: "lib-1")
        #expect(deck.name == "Serbian basics")
        #expect(deck.sourceLibraryID == "lib-1")
        #expect(deck.newCardsPerDayLimit == 7)
        #expect(deck.reviewsPerDayLimit == 80)
        #expect(deck.cards.count == 2)
        // У каждой карточки есть состояние повторения — колода сразу учится.
        #expect(deck.cards.allSatisfy { !$0.reviewStates.isEmpty })
        let reversible = try #require(deck.cards.first { $0.fieldValues["front"]?.text == "Hello" })
        #expect(Set(reversible.reviewStates.map(\.direction)) == [.forward, .reverse])
        let tagged = try #require(deck.cards.first { !$0.tags.isEmpty })
        #expect(tagged.tags == ["phrases"])

        // Экспорт установленной колоды сохраняет содержимое (обратный путь).
        let exported = service.export(deck)
        #expect(exported.cards.count == 2)
        #expect(Set(exported.cards.map { $0.fields["front"] }) == Set(["Hello", "Thanks"]))
    }

    @Test("install rejects malformed cards before inserting a partial deck")
    func rejectsMissingRequiredFields() throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        var malformed = sample
        malformed.cards.append(SharedCard(fields: ["front": "Only a question"]))

        #expect(throws: DeckSharingService.ImportError.missingRequiredField(card: 3, field: "Back side")) {
            try DeckSharingService(context: context).install(malformed)
        }
        #expect(try context.fetch(FetchDescriptor<Deck>()).isEmpty)
    }

    @Test("merge rejects a mismatched template instead of creating invisible fields")
    func mergeRejectsMismatchedTemplate() throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let target = try DeckRepository(context: context).createDeck(name: "Target", noteTypeID: .serbianTravel)

        #expect(throws: DeckSharingService.ImportError.incompatibleNoteType(
            expected: NoteTypeIdentifier.serbianTravel.rawValue,
            actual: NoteTypeIdentifier.basic.rawValue
        )) {
            try DeckSharingService(context: context).merge(sample, into: target)
        }
        #expect(target.cards.isEmpty)
    }

    @Test("install rejects negative daily limits from a malformed file")
    func rejectsNegativeLimits() throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        var malformed = sample
        malformed.newCardsPerDayLimit = -1

        #expect(throws: DeckSharingService.ImportError.invalidDailyLimit(name: "new-card", value: -1)) {
            try DeckSharingService(context: context).install(malformed)
        }
        #expect(try context.fetch(FetchDescriptor<Deck>()).isEmpty)
    }

    @Test("install: коллизия имён — «Name», «Name 2», «Name 3»")
    func installUniquifiesNames() throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let service = DeckSharingService(context: context)

        let first = try service.install(sample)
        let second = try service.install(sample)
        let third = try service.install(sample)
        #expect(first.name == "Serbian basics")
        #expect(second.name == "Serbian basics 2")
        #expect(third.name == "Serbian basics 3")
    }

    @Test("export подписывается именем активного профиля")
    func exportCarriesAuthor() async throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let deck = try DeckRepository(context: context).createDeck(name: "Mine", noteTypeID: .basic)

        // Без профиля авторства нет.
        #expect(DeckSharingService(context: context).export(deck).authorName == nil)

        _ = try await LocalAuthBackend(context: context).signUp(email: "maria@example.com", password: "12345678")
        #expect(DeckSharingService(context: context).export(deck).authorName == "maria")

        // Явный параметр важнее профиля.
        #expect(DeckSharingService(context: context).export(deck, authorName: "Custom").authorName == "Custom")
    }
}
