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
        try save()
        return deck
    }

    public func rename(_ deck: Deck, to name: String) throws {
        deck.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        deck.updatedAt = .now
        try save()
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
        try save()
    }

    /// Архив: колода скрывается из активной библиотеки и учёбы, прогресс сохранён.
    public func setArchived(_ deck: Deck, _ archived: Bool, now: Date = .now) throws {
        deck.isArchived = archived
        deck.updatedAt = now
        try save()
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
        try save()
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
        // Запись публикации тоже держится лишь за deckID — без чистки она
        // осиротеет в локальной бухгалтерии каталога. Локальные
        // DeckRating/DeckComment НЕ трогаем: они ключуются строковыми id
        // каталога сообщества (напр. "anatomy-basics"), а не UUID колоды,
        // и оценка каталожной колоды переживает удаление установленной копии.
        try context.delete(model: PublishedDeckRecord.self, where: #Predicate { $0.deckID == id })
        context.delete(deck)
        try save()
    }

    // Публикация колод живёт в DeckPublishingService (единственный путь:
    // запись каталога + штампы на Deck + код обмена); установка из библиотеки —
    // в DeckSharingService.install (колода целиком, не оболочка).

    private func directions(for card: Card) -> [ReviewDirection] {
        let dirs = Set(card.reviewStates.map(\.direction))
        return dirs.isEmpty ? [.forward] : Array(dirs).sorted { $0.rawValue < $1.rawValue }
    }

    private func save() throws {
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }
}
