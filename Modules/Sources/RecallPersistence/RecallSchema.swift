import Foundation
import SwiftData
import RecallCore

// Версионирование схемы.
//
// Живые @Model-классы (Models/) всегда описывают ПОСЛЕДНЮЮ версию схемы —
// сейчас V3. Прошлые версии заморожены как вложенные снапшоты внутри своих
// VersionedSchema-enum'ов: SwiftData строит diff lightweight-миграции по двум
// полным графам моделей, поэтому у V1/V2 продублированы все классы (включая
// связи), а не только изменившиеся.
//
// V1 → V2:
//  - ReviewLog.stateBeforeRaw — состояние ДО оценки (старые строки получают
//    дефолт notStudied); дневные лимиты считаются по нему, без эвристик.
//  - Deck.isArchived / shareCode / sharedAt / authorProfileID — архив и шаринг.
//  - UserSettings теряет мёртвые поля (isGuest, languageCode, appIconName,
//    currentStreak, longestStreak, lastStudyDay): стрики НЕ хранятся — они
//    производные от ReviewLog (см. StatsDigest), хранение дублировало бы правду.
//
// V2 → V3 (строго аддитивная, lightweight): только НОВЫЕ модели социального
// слоя — UserProfile (офлайн-профиль/сессия), DeckRating, DeckComment,
// PublishedDeckRecord. Существующие модели не тронуты.

/// Версия схемы V1 — заморожена. Не менять: это снимок стора первых релизов.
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

    @Model
    final class Deck {
        var id: UUID = UUID()
        var name: String = ""
        var createdAt: Date = Date.now
        var updatedAt: Date = Date.now

        var newCardsPerDayLimit: Int = 20
        var reviewsPerDayLimit: Int = 0

        var parentFolderID: UUID?
        var sourceLibraryID: String?
        var colorHex: String?

        var isPublished: Bool = false
        var publishedAt: Date?
        var ratingSum: Int = 0
        var ratingCount: Int = 0
        var studiersCount: Int = 0

        var schedulerTypeRaw: String = SchedulerIdentifier.sm2.rawValue
        var schedulerConfigData: Data = Data()
        var noteTypeIDRaw: String = NoteTypeIdentifier.basic.rawValue

        @Relationship(deleteRule: .cascade, inverse: \Card.deck)
        var cards: [Card] = []

        @Relationship(deleteRule: .cascade, inverse: \StudySession.deck)
        var sessions: [StudySession] = []

        init() {}
    }

    @Model
    final class Card {
        var id: UUID = UUID()
        var createdAt: Date = Date.now
        var updatedAt: Date = Date.now

        var noteTypeIDRaw: String = NoteTypeIdentifier.basic.rawValue
        var fieldValuesData: Data = Data()

        var tags: [String] = []
        var isFrozen: Bool = false

        var deck: Deck?

        @Relationship(deleteRule: .cascade, inverse: \ReviewState.card)
        var reviewStates: [ReviewState] = []

        init() {}
    }

    @Model
    final class ReviewState {
        #Index<ReviewState>([\.dueDate], [\.deckID, \.dueDate], [\.deckID, \.stateRaw])

        var id: UUID = UUID()

        var directionRaw: String = ReviewDirection.forward.rawValue
        var stateRaw: String = CardLearningState.notStudied.rawValue
        var dueDate: Date = Date.now

        var interval: Double = 0
        var easeFactor: Double = 2.5
        var repetitions: Int = 0
        var lapses: Int = 0
        var lastReviewedAt: Date?

        var schedulerStateData: Data = Data()

        var deckID: UUID = UUID()
        var isSuspended: Bool = false

        var card: Card?

        init() {}
    }

    @Model
    final class StudySession {
        var id: UUID = UUID()
        var deckID: UUID = UUID()
        var startedAt: Date = Date.now
        var endedAt: Date?
        var cardsReviewed: Int = 0
        var cardsLearned: Int = 0

        var deck: Deck?

        init() {}
    }

    @Model
    final class ReviewLog {
        #Index<ReviewLog>([\.timestamp], [\.deckID, \.timestamp], [\.cardID])

        var id: UUID = UUID()
        var cardID: UUID = UUID()
        var deckID: UUID = UUID()
        var reviewStateID: UUID?
        var sessionID: UUID?

        var ratingRaw: String = Rating.good.rawValue
        var directionRaw: String = ReviewDirection.forward.rawValue
        var timestamp: Date = Date.now
        var intervalBefore: Double = 0
        var intervalAfter: Double = 0
        var responseTimeMs: Int = 0

        init() {}
    }

    @Model
    final class UserSettings {
        var id: UUID = UUID()
        var isGuest: Bool = true

        var themeRaw: String = AppTheme.dark.rawValue
        var languageCode: String?
        var appIconName: String?

        var hapticsEnabled: Bool = true
        var remindersEnabled: Bool = false
        var reminderHour: Int = 20
        var reminderMinute: Int = 0

        var allowPublishing: Bool = false

        var currentStreak: Int = 0
        var longestStreak: Int = 0
        var lastStudyDay: Date?

        init() {}
    }

    @Model
    final class AIUsage {
        var id: UUID = UUID()
        var weekStart: Date = Date.now
        var transcriptionSeconds: Double = 0
        var generationRequests: Int = 0
        var tokensUsed: Int = 0

        init() {}
    }
}

/// Версия схемы V2 — заморожена. Не менять: это снимок стора релизов раундов 1–4.
public enum RecallSchemaV2: VersionedSchema {
    public static var versionIdentifier: Schema.Version { Schema.Version(2, 0, 0) }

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

    @Model
    final class Deck {
        var id: UUID = UUID()
        var name: String = ""
        var createdAt: Date = Date.now
        var updatedAt: Date = Date.now

        var newCardsPerDayLimit: Int = 20
        var reviewsPerDayLimit: Int = 0

        var parentFolderID: UUID?
        var sourceLibraryID: String?
        var colorHex: String?

        var isPublished: Bool = false
        var publishedAt: Date?
        var ratingSum: Int = 0
        var ratingCount: Int = 0
        var studiersCount: Int = 0

        var isArchived: Bool = false
        var shareCode: String?
        var sharedAt: Date?
        var authorProfileID: UUID?

        var schedulerTypeRaw: String = SchedulerIdentifier.sm2.rawValue
        var schedulerConfigData: Data = Data()
        var noteTypeIDRaw: String = NoteTypeIdentifier.basic.rawValue

        @Relationship(deleteRule: .cascade, inverse: \Card.deck)
        var cards: [Card] = []

        @Relationship(deleteRule: .cascade, inverse: \StudySession.deck)
        var sessions: [StudySession] = []

        init() {}
    }

    @Model
    final class Card {
        var id: UUID = UUID()
        var createdAt: Date = Date.now
        var updatedAt: Date = Date.now

        var noteTypeIDRaw: String = NoteTypeIdentifier.basic.rawValue
        var fieldValuesData: Data = Data()

        var tags: [String] = []
        var isFrozen: Bool = false

        var deck: Deck?

        @Relationship(deleteRule: .cascade, inverse: \ReviewState.card)
        var reviewStates: [ReviewState] = []

        init() {}
    }

    @Model
    final class ReviewState {
        #Index<ReviewState>([\.dueDate], [\.deckID, \.dueDate], [\.deckID, \.stateRaw])

        var id: UUID = UUID()

        var directionRaw: String = ReviewDirection.forward.rawValue
        var stateRaw: String = CardLearningState.notStudied.rawValue
        var dueDate: Date = Date.now

        var interval: Double = 0
        var easeFactor: Double = 2.5
        var repetitions: Int = 0
        var lapses: Int = 0
        var lastReviewedAt: Date?

        var schedulerStateData: Data = Data()

        var deckID: UUID = UUID()
        var isSuspended: Bool = false

        var card: Card?

        init() {}
    }

    @Model
    final class StudySession {
        var id: UUID = UUID()
        var deckID: UUID = UUID()
        var startedAt: Date = Date.now
        var endedAt: Date?
        var cardsReviewed: Int = 0
        var cardsLearned: Int = 0

        var deck: Deck?

        init() {}
    }

    @Model
    final class ReviewLog {
        #Index<ReviewLog>([\.timestamp], [\.deckID, \.timestamp], [\.cardID])

        var id: UUID = UUID()
        var cardID: UUID = UUID()
        var deckID: UUID = UUID()
        var reviewStateID: UUID?
        var sessionID: UUID?

        var ratingRaw: String = Rating.good.rawValue
        var directionRaw: String = ReviewDirection.forward.rawValue
        var stateBeforeRaw: String = CardLearningState.notStudied.rawValue
        var timestamp: Date = Date.now
        var intervalBefore: Double = 0
        var intervalAfter: Double = 0
        var responseTimeMs: Int = 0

        init() {}
    }

    @Model
    final class UserSettings {
        var id: UUID = UUID()

        var themeRaw: String = AppTheme.dark.rawValue

        var hapticsEnabled: Bool = true
        var remindersEnabled: Bool = false
        var reminderHour: Int = 20
        var reminderMinute: Int = 0

        var allowPublishing: Bool = false

        init() {}
    }

    @Model
    final class AIUsage {
        var id: UUID = UUID()
        var weekStart: Date = Date.now
        var transcriptionSeconds: Double = 0
        var generationRequests: Int = 0
        var tokensUsed: Int = 0

        init() {}
    }
}

/// Версия схемы V3 — текущая; описывается живыми моделями из Models/.
public enum RecallSchemaV3: VersionedSchema {
    public static var versionIdentifier: Schema.Version { Schema.Version(3, 0, 0) }

    public static var models: [any PersistentModel.Type] {
        [
            Deck.self,
            Card.self,
            ReviewState.self,
            StudySession.self,
            ReviewLog.self,
            UserSettings.self,
            AIUsage.self,
            UserProfile.self,
            DeckRating.self,
            DeckComment.self,
            PublishedDeckRecord.self,
        ]
    }
}

/// План миграций. Новые версии добавляются сюда стадиями.
public enum RecallMigrationPlan: SchemaMigrationPlan {
    public static var schemas: [any VersionedSchema.Type] {
        [RecallSchemaV1.self, RecallSchemaV2.self, RecallSchemaV3.self]
    }

    public static var stages: [MigrationStage] {
        [migrateV1toV2, migrateV2toV3]
    }

    /// V1→V2 — только добавления с дефолтами и удаления полей, кастомной
    /// логики переноса нет, поэтому стадия lightweight.
    static let migrateV1toV2 = MigrationStage.lightweight(
        fromVersion: RecallSchemaV1.self,
        toVersion: RecallSchemaV2.self
    )

    /// V2→V3 — строго аддитивная (только новые модели), стадия lightweight.
    static let migrateV2toV3 = MigrationStage.lightweight(
        fromVersion: RecallSchemaV2.self,
        toVersion: RecallSchemaV3.self
    )
}

/// Фабрика контейнера SwiftData. Единая точка сборки стека хранения.
public enum RecallModelContainer {
    public static let schema = Schema(versionedSchema: RecallSchemaV3.self)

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

    /// Уничтожает файлы персистентного стора (включая -shm/-wal). Recovery-путь
    /// «Reset data»: вызывается ТОЛЬКО после явного подтверждения пользователем,
    /// когда стор не открывается и мигрировать нечего.
    public static func destroyPersistentStore() throws {
        let url = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false).url
        let manager = FileManager.default
        for suffix in ["", "-shm", "-wal"] {
            let file = URL(fileURLWithPath: url.path + suffix)
            if manager.fileExists(atPath: file.path) {
                try manager.removeItem(at: file)
            }
        }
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
