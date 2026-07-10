import Foundation
import SwiftData
import RecallCore

/// Ошибки валидации при массовой записи карточек.
public enum CardRepositoryError: LocalizedError, Equatable {
    /// В строке импорта пусто обязательное поле блюпринта (displayName).
    case missingRequiredField(String)

    public var errorDescription: String? {
        switch self {
        case .missingRequiredField(let name):
            return "A card is missing the required “\(name)” field."
        }
    }
}

/// Операции над карточками: создание (с reverse), правка, перенос, заморозка, удаление.
@MainActor
public struct CardRepository {
    private let context: ModelContext
    private let schedulers: SchedulerRegistry

    public init(context: ModelContext, schedulers: SchedulerRegistry = .shared) {
        self.context = context
        self.schedulers = schedulers
    }

    /// Создаёт карточку и её состояния повторения. При `reverse` и поддержке
    /// шаблоном — два направления (forward + reverse).
    @discardableResult
    public func addCard(
        to deck: Deck,
        fieldValues: CardFieldValues,
        reverse: Bool,
        tags: [String] = [],
        now: Date = .now
    ) throws -> Card {
        let card = Card(noteTypeID: deck.noteTypeID, fieldValues: fieldValues, tags: tags)
        card.deck = deck
        context.insert(card)

        let scheduler = schedulers.schedulerOrDefault(for: deck.schedulerType)
        let blueprint = NoteTypeRegistry.shared.blueprintOrBasic(for: deck.noteTypeID)

        var directions: [ReviewDirection] = [.forward]
        if reverse && blueprint.supportsReverse { directions.append(.reverse) }

        for direction in directions {
            let rs = ReviewState(direction: direction, deckID: deck.id, snapshot: scheduler.newReviewState(now: now))
            rs.isSuspended = card.isFrozen
            rs.card = card
            context.insert(rs)
        }

        deck.updatedAt = .now
        try context.save()
        return card
    }

    /// tags == nil — теги не трогаем (вызовы, которым до тегов нет дела).
    public func update(_ card: Card, fieldValues: CardFieldValues, tags: [String]? = nil) throws {
        card.fieldValues = fieldValues
        if let tags { card.tags = tags }
        card.updatedAt = .now
        try context.save()
    }

    /// Перенос карточки в другую колоду: чиним денормализованный deckID состояний.
    public func move(_ card: Card, to deck: Deck) throws {
        card.deck = deck
        card.updatedAt = .now
        for rs in card.reviewStates { rs.deckID = deck.id }
        try context.save()
    }

    /// Заморозка/разморозка — мягкое исключение из учёбы без потери прогресса.
    public func setFrozen(_ card: Card, _ frozen: Bool) throws {
        card.isFrozen = frozen
        for rs in card.reviewStates { rs.isSuspended = frozen }
        try context.save()
    }

    public func resetProgress(_ card: Card, now: Date = .now) throws {
        guard let deck = card.deck else { return }
        let scheduler = schedulers.schedulerOrDefault(for: deck.schedulerType)
        for rs in card.reviewStates { rs.apply(scheduler.newReviewState(now: now)) }
        try context.save()
    }

    public func delete(_ card: Card) throws {
        // ReviewLog связан лишь по cardID (без каскада) — чистим вручную,
        // чтобы статистика не считала ответы по удалённой карточке.
        // Сбой чистки пробрасываем: тихий пропуск оставил бы осиротевшие логи.
        let id = card.id
        try context.delete(model: ReviewLog.self, where: #Predicate { $0.cardID == id })
        context.delete(card)
        try context.save()
    }

    /// Массовый импорт уже распарсенных карточек.
    @discardableResult
    public func addCards(
        to deck: Deck,
        rows: [CardFieldValues],
        reverse: Bool,
        now: Date = .now
    ) throws -> Int {
        let scheduler = schedulers.schedulerOrDefault(for: deck.schedulerType)
        let blueprint = NoteTypeRegistry.shared.blueprintOrBasic(for: deck.noteTypeID)

        // Бэкстоп: импортеры обязаны отфильтровать такие строки сами. Проверяем
        // до первой вставки, чтобы не оставить частично записанную пачку.
        let required = blueprint.fields.filter(\.isRequired)
        for values in rows {
            if let missing = required.first(where: { values[$0.key]?.isEmpty ?? true }) {
                throw CardRepositoryError.missingRequiredField(missing.displayName)
            }
        }

        var directions: [ReviewDirection] = [.forward]
        if reverse && blueprint.supportsReverse { directions.append(.reverse) }

        for values in rows {
            let card = Card(noteTypeID: deck.noteTypeID, fieldValues: values)
            card.deck = deck
            context.insert(card)
            for direction in directions {
                let rs = ReviewState(direction: direction, deckID: deck.id, snapshot: scheduler.newReviewState(now: now))
                rs.isSuspended = card.isFrozen
                rs.card = card
                context.insert(rs)
            }
        }
        deck.updatedAt = .now
        try context.save()
        return rows.count
    }
}
