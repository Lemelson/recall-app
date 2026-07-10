import Foundation
import SwiftData
import RecallCore

/// Колода. Часть полей заложена «на вырост» (папки, библиотека, цвет) и в MVP не используется.
@Model
public final class Deck {
    public var id: UUID = UUID()
    public var name: String = ""
    public var createdAt: Date = Date.now
    public var updatedAt: Date = Date.now

    /// Лимит новых карточек, вводимых в учёбу за день (референс: «10 cards for today»).
    public var newCardsPerDayLimit: Int = 20
    /// Лимит повторений за день (0 = без лимита).
    public var reviewsPerDayLimit: Int = 0

    // Расширяемость:
    public var parentFolderID: UUID?        // вложенность/папки
    public var sourceLibraryID: String?     // если скачана из библиотеки
    public var colorHex: String?            // цветовые метки

    // Публикация в библиотеку сообщества (фаза 3 — сервер). Поля заложены сразу,
    // чтобы локальная отметка «опубликовано» и будущие серверные оценки легли без миграции схемы.
    public var isPublished: Bool = false
    public var publishedAt: Date?
    /// Сумма выставленных оценок и их число — позволяют считать средний рейтинг без потери точности.
    public var ratingSum: Int = 0
    public var ratingCount: Int = 0
    /// Сколько человек изучает скачанную/опубликованную колоду (с сервера, фаза 3).
    public var studiersCount: Int = 0

    /// Архив: колода скрыта из активной библиотеки, но прогресс сохранён (UI — фаза 4).
    public var isArchived: Bool = false
    /// Код обмена: минтится один раз, повторный шаринг/публикация переиспользуют его.
    public var shareCode: String?
    /// Момент первой публикации/шаринга колоды.
    public var sharedAt: Date?
    /// Автор — id локального профиля (UserProfile); штампуется при публикации.
    public var authorProfileID: UUID?

    /// Средняя оценка колоды (0, если ещё не оценивали).
    public var averageRating: Double {
        ratingCount > 0 ? Double(ratingSum) / Double(ratingCount) : 0
    }

    // Алгоритм обучения колоды.
    public var schedulerTypeRaw: String = SchedulerIdentifier.sm2.rawValue
    private var schedulerConfigData: Data = Data()

    // Шаблон карточек по умолчанию.
    public var noteTypeIDRaw: String = NoteTypeIdentifier.basic.rawValue

    @Relationship(deleteRule: .cascade, inverse: \Card.deck)
    public var cards: [Card] = []

    @Relationship(deleteRule: .cascade, inverse: \StudySession.deck)
    public var sessions: [StudySession] = []

    public init(
        id: UUID = UUID(),
        name: String,
        schedulerType: SchedulerIdentifier = .sm2,
        schedulerConfig: SchedulerConfig = SchedulerConfig(),
        noteTypeID: NoteTypeIdentifier = .basic,
        newCardsPerDayLimit: Int = 20
    ) {
        self.id = id
        self.name = name
        self.createdAt = .now
        self.updatedAt = .now
        self.schedulerTypeRaw = schedulerType.rawValue
        self.noteTypeIDRaw = noteTypeID.rawValue
        self.newCardsPerDayLimit = newCardsPerDayLimit
        self.schedulerConfig = schedulerConfig
    }

    // MARK: Типизированные аксессоры

    public var schedulerType: SchedulerIdentifier {
        get { SchedulerIdentifier(schedulerTypeRaw) }
        set { schedulerTypeRaw = newValue.rawValue }
    }

    public var noteTypeID: NoteTypeIdentifier {
        get { NoteTypeIdentifier(noteTypeIDRaw) }
        set { noteTypeIDRaw = newValue.rawValue }
    }

    /// Шаблон карточек колоды (из реестра встроенных/пользовательских блюпринтов).
    public var noteType: NoteTypeBlueprint {
        NoteTypeRegistry.shared.blueprintOrBasic(for: noteTypeID)
    }

    /// Конфиг алгоритма (хранится как JSON-Data ради совместимости со SwiftData/CloudKit).
    public var schedulerConfig: SchedulerConfig {
        get { (try? JSONDecoder().decode(SchedulerConfig.self, from: schedulerConfigData)) ?? SchedulerConfig() }
        set { schedulerConfigData = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }
}
