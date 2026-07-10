import Testing
import Foundation
import SwiftData
import RecallCore
@testable import RecallPersistence

// Миграция V1 → V2 на реальном on-disk сторе: сеем стор замороженной схемой V1,
// открываем боевым контейнером с планом миграций — данные обязаны пережить
// переезд, новые поля получить дефолты, удалённые — тихо исчезнуть.
@MainActor
@Suite("Schema V1 → V2 migration", .serialized)
struct SchemaMigrationTests {
    @Test("Lightweight-миграция переносит данные и подставляет дефолты")
    func migratesSeededV1Store() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("recall-v1.store")

        let deckID = UUID()
        // Сеем стор схемой V1; контейнер должен освободиться до повторного открытия.
        do {
            let v1Schema = Schema(versionedSchema: RecallSchemaV1.self)
            let container = try ModelContainer(
                for: v1Schema,
                configurations: [ModelConfiguration(schema: v1Schema, url: url)]
            )
            defer { withExtendedLifetime(container) {} }   // контекст не удерживает контейнер
            let context = ModelContext(container)

            let deck = RecallSchemaV1.Deck()
            deck.id = deckID
            deck.name = "Migrated"
            deck.newCardsPerDayLimit = 7
            context.insert(deck)

            let log = RecallSchemaV1.ReviewLog()
            log.deckID = deckID
            log.intervalBefore = 123
            context.insert(log)

            let settings = RecallSchemaV1.UserSettings()
            settings.currentStreak = 9   // поле умирает в V2 — важно, что без крэша и потерь остального
            context.insert(settings)

            try context.save()
        }

        let container = try ModelContainer(
            for: RecallModelContainer.schema,
            migrationPlan: RecallMigrationPlan.self,
            configurations: [ModelConfiguration(schema: RecallModelContainer.schema, url: url)]
        )
        let context = ModelContext(container)

        let decks = try context.fetch(FetchDescriptor<Deck>())
        #expect(decks.count == 1)
        #expect(decks.first?.id == deckID)
        #expect(decks.first?.name == "Migrated")
        #expect(decks.first?.newCardsPerDayLimit == 7)
        #expect(decks.first?.isArchived == false)
        #expect(decks.first?.shareCode == nil)
        #expect(decks.first?.sharedAt == nil)
        #expect(decks.first?.authorProfileID == nil)

        let logs = try context.fetch(FetchDescriptor<ReviewLog>())
        #expect(logs.count == 1)
        #expect(logs.first?.stateBefore == .notStudied)   // дефолт для строк, записанных до V2
        #expect(logs.first?.intervalBefore == 123)

        let settings = try context.fetch(FetchDescriptor<UserSettings>())
        #expect(settings.count == 1)
    }
}
