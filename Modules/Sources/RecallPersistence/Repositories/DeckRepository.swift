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

    @discardableResult
    public func duplicate(_ deck: Deck) throws -> Deck {
        let copy = Deck(
            name: deck.name + " copy",
            schedulerType: deck.schedulerType,
            schedulerConfig: deck.schedulerConfig,
            noteTypeID: deck.noteTypeID,
            newCardsPerDayLimit: deck.newCardsPerDayLimit
        )
        context.insert(copy)
        let scheduler = schedulers.schedulerOrDefault(for: copy.schedulerType)
        for card in deck.cards {
            let newCard = Card(noteTypeID: card.noteTypeID, fieldValues: card.fieldValues, tags: card.tags)
            newCard.deck = copy
            context.insert(newCard)
            // Прогресс не копируем — карточки новые.
            for direction in directions(for: card) {
                let rs = ReviewState(direction: direction, deckID: copy.id, snapshot: scheduler.newReviewState(now: .now))
                rs.card = newCard
                context.insert(rs)
            }
        }
        try context.save()
        return copy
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
