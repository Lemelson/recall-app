import SwiftData

/// Deletes every user-owned row in the current Recall schema as one local
/// transaction. Keychain/UserDefaults cleanup belongs to the app layer because
/// RecallPersistence deliberately has no access to those stores.
@MainActor
public struct DataErasureService {
    private let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    public func eraseAll() throws {
        do {
            // Delete dependants explicitly before their parents. SwiftData
            // relationships also cascade, but the explicit list is the audit
            // contract: adding a model to the schema must update this service.
            try context.delete(model: ReviewLog.self)

            // Delete relationship roots as managed objects so SwiftData applies
            // Deck's cascade rules. A batch delete of Card first attempts to
            // nullify its mandatory inverse and violates the store constraint.
            for deck in try context.fetch(FetchDescriptor<Deck>()) {
                context.delete(deck)
            }
            // Clean up legacy/orphan rows that have no surviving deck.
            for card in try context.fetch(FetchDescriptor<Card>()) {
                context.delete(card)
            }
            for session in try context.fetch(FetchDescriptor<StudySession>()) {
                context.delete(session)
            }
            for state in try context.fetch(FetchDescriptor<ReviewState>()) {
                context.delete(state)
            }

            try context.delete(model: PublishedDeckRecord.self)
            try context.delete(model: DeckComment.self)
            try context.delete(model: DeckRating.self)
            try context.delete(model: UserProfile.self)
            try context.delete(model: AIUsage.self)
            try context.delete(model: UserSettings.self)
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }
}
