import Foundation
import SwiftData

/// Версия схемы V1. Явная версионируемость заложена сразу, чтобы будущие
/// миграции (новые поля медиа, FSRS-состояние) были предсказуемыми.
public enum RecallSchemaV1: VersionedSchema {
    public static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }

    public static var models: [any PersistentModel.Type] {
        [
            Deck.self,
            Card.self,
            ReviewState.self,
            StudySession.self,
            ReviewLog.self,
            UserSettings.self,
            AIUsage.self,
        ]
    }
}

/// План миграций. Пока одна версия; новые версии добавляются сюда стадиями.
public enum RecallMigrationPlan: SchemaMigrationPlan {
    public static var schemas: [any VersionedSchema.Type] {
        [RecallSchemaV1.self]
    }

    public static var stages: [MigrationStage] {
        []
    }
}

/// Фабрика контейнера SwiftData. Единая точка сборки стека хранения.
public enum RecallModelContainer {
    public static let schema = Schema(versionedSchema: RecallSchemaV1.self)

    public static func make(inMemory: Bool = false) throws -> ModelContainer {
        let configuration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: inMemory
        )
        return try ModelContainer(
            for: schema,
            migrationPlan: RecallMigrationPlan.self,
            configurations: [configuration]
        )
    }

    /// Контейнер для превью/тестов с предзаполненными демо-данными.
    @MainActor
    public static func preview() -> ModelContainer {
        // swiftlint:disable:next force_try
        let container = try! make(inMemory: true)
        SampleData.seed(into: container.mainContext)
        return container
    }
}
