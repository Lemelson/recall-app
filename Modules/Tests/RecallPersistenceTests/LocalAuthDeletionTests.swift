import SwiftData
import Testing
import RecallSocial
@testable import RecallPersistence

@MainActor
@Suite("Local auth account deletion", .serialized)
struct LocalAuthDeletionTests {
    @Test("Deleting the offline account removes its persisted profile")
    func deletesPersistedProfile() async throws {
        let container = try RecallModelContainer.make(inMemory: true)
        let context = container.mainContext
        defer { withExtendedLifetime(container) {} }
        let backend = LocalAuthBackend(context: context)
        _ = try await backend.signUp(email: "maria@example.com", password: "12345678")
        #expect(try context.fetch(FetchDescriptor<UserProfile>()).count == 1)

        try await backend.deleteAccount()

        #expect(try context.fetch(FetchDescriptor<UserProfile>()).isEmpty)
        #expect(try await backend.currentUser() == nil)
    }
}
