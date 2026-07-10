import Foundation
import SwiftData
import RecallCore

/// Операции над колодами. @MainActor, т.к. ModelContext не Sendable.
@MainActor
public struct DeckRepository {
    private let context: ModelContext
    private let schedulers: SchedulerRegistry

    public init(context: ModelContext, schedulers: SchedulerRegistry = .shared) {
        self.context = context
        self.schedulers = schedulers
    }

    @discardableResult
    public func createDeck(
        name: String,
        schedulerType: SchedulerIdentifier = .sm2,
        noteTypeID: NoteTypeIdentifier = .basic,
        newCardsPerDayLimit: Int = 20
    ) throws -> Deck {
        let scheduler = schedulers.schedulerOrDefault(for: schedulerType)
        let deck = Deck(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            schedulerType: scheduler.identifier,
            schedulerConfig: scheduler.defaultConfig,
            noteTypeID: noteTypeID,
            newCardsPerDayLimit: newCardsPerDayLimit
        )
        context.insert(deck)
        try context.save()
        return deck
    }

    public func rename(_ deck: Deck, to name: String) throws {
        deck.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        deck.updatedAt = .now
        try context.save()
    }

    /// Применяет пресет алгоритма: планировщик + его дефолтный конфиг +
    /// рекомендованный дневной лимит новых — ОДНОЙ операцией. Единственная точка
    /// смены алгоритма: NewDeckSheet и LearningAlgorithmPickerView идут через неё,
    /// поэтому оба пути дают идентичный результат.
    public func applyPreset(_ preset: LearningAlgorithmPreset, to deck: Deck, now: Date = .now) throws {
        let scheduler = schedulers.schedulerOrDefault(for: preset.id)
        deck.schedulerType = scheduler.identifier
        deck.schedulerConfig = scheduler.defaultConfig
        if let recommended = preset.recommendedNewCardsPerDay {
            deck.newCardsPerDayLimit = recommended   // напр. Medical снимает дневной лимит
        }
        deck.updatedAt = now
        try context.save()
    }

    /// Архив: колода скрывается из активной библиотеки и учёбы, прогресс сохранён.
    public func setArchived(_ deck: Deck, _ archived: Bool, now: Date = .now) throws {
        deck.isArchived = archived
        deck.updatedAt = now
        try context.save()
    }

    @discardableResult
    public func duplicate(_ deck: Deck) throws -> Deck {
        let copy = Deck(
            name: duplicateName(for: deck.name),
            schedulerType: deck.schedulerType,
            schedulerConfig: deck.schedulerConfig,
            noteTypeID: deck.noteTypeID,
            newCardsPerDayLimit: deck.newCardsPerDayLimit
        )
        copy.reviewsPerDayLimit = deck.reviewsPerDayLimit
        context.insert(copy)
        let scheduler = schedulers.schedulerOrDefault(for: copy.schedulerType)
        for card in deck.cards {
            let newCard = Card(noteTypeID: card.noteTypeID, fieldValues: card.fieldValues, tags: card.tags)
            newCard.isFrozen = card.isFrozen
            newCard.deck = copy
            context.insert(newCard)
            // Прогресс не копируем — карточки новые; заморозка — свойство карточки,
            // а не прогресса, поэтому suspended-флаг состояний повторяет её.
            for direction in directions(for: card) {
                let rs = ReviewState(direction: direction, deckID: copy.id, snapshot: scheduler.newReviewState(now: .now))
                rs.isSuspended = newCard.isFrozen
                rs.card = newCard
                context.insert(rs)
            }
        }
        try context.save()
        return copy
    }

    /// «X copy», «X copy 2», … — чтобы повторное дублирование не давало тёзок.
    private func duplicateName(for name: String) -> String {
        let existing = Set((try? context.fetch(FetchDescriptor<Deck>()))?.map(\.name) ?? [])
        let base = name + " copy"
        guard existing.contains(base) else { return base }
        var index = 2
        while existing.contains("\(base) \(index)") { index += 1 }
        return "\(base) \(index)"
    }

    public func delete(_ deck: Deck) throws {
        // Каскад удалит карточки/сессии/состояния, но ReviewLog связан лишь
        // денормализованным deckID — иначе он осиротеет и продолжит раздувать
        // стрик/теплокарту/статистику удалённой колоды.
        // Сбой чистки пробрасываем: тихий пропуск оставил бы осиротевшие логи.
        let id = deck.id
        try context.delete(model: ReviewLog.self, where: #Predicate { $0.deckID == id })
        context.delete(deck)
        try context.save()
    }

    /// Установить колоду из библиотеки сообщества. Пока создаёт локальную колоду-оболочку
    /// со ссылкой на источник; реальная загрузка карточек подключится с сервером (фаза 3).
    @discardableResult
    public func installFromLibrary(
        name: String,
        sourceLibraryID: String,
        noteTypeID: NoteTypeIdentifier = .basic
    ) throws -> Deck {
        let deck = try createDeck(name: name, noteTypeID: noteTypeID)
        deck.sourceLibraryID = sourceLibraryID
        try context.save()
        return deck
    }

    /// Отметить колоду как опубликованную/снятую с публикации (локально; синк — фаза 3).
    public func setPublished(_ deck: Deck, _ published: Bool, now: Date = .now) throws {
        deck.isPublished = published
        deck.publishedAt = published ? now : nil
        deck.updatedAt = now
        try context.save()
    }

    private func directions(for card: Card) -> [ReviewDirection] {
        let dirs = Set(card.reviewStates.map(\.direction))
        return dirs.isEmpty ? [.forward] : Array(dirs).sorted { $0.rawValue < $1.rawValue }
    }
}
