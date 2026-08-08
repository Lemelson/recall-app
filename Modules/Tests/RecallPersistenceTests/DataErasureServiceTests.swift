import Foundation
import SwiftData
import Testing
@testable import RecallPersistence

@Suite("Complete local data erasure")
@MainActor
struct DataErasureServiceTests {
    @Test("Every model in the current schema is removed")
    func removesEveryPersistedModel() throws {
        let container = try RecallModelContainer.make(inMemory: true)
        let context = container.mainContext

        let deck = Deck(name: "Private deck")
        let card = Card(fieldValues: [
            "front": .text("secret"),
            "back": .text("answer"),
        ])
        card.deck = deck
        deck.cards.append(card)

        context.insert(deck)
        context.insert(UserSettings())
        context.insert(AIUsage())
        context.insert(UserProfile(displayName: "Maria", isSignedIn: true, email: "m@example.com"))
        context.insert(DeckRating(deckID: "private", stars: 5))
        context.insert(DeckComment(deckID: "private", authorName: "Maria", text: "comment"))
        context.insert(PublishedDeckRecord(deckID: deck.id, title: deck.name, cardCount: 1))
        try context.save()

        try DataErasureService(context: context).eraseAll()

        #expect(try context.fetchCount(FetchDescriptor<Deck>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<Card>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<ReviewState>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<StudySession>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<ReviewLog>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<UserSettings>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<AIUsage>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<UserProfile>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<DeckRating>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<DeckComment>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<PublishedDeckRecord>()) == 0)
    }
}
