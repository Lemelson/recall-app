import Foundation
import SwiftData
import RecallCore

/// Ошибки валидации при массовой записи карточек.
public enum CardRepositoryError: LocalizedError, Equatable {
    /// В строке импорта пусто обязательное поле блюпринта (displayName).
    case missingRequiredField(String)
    case duplicateCard
    case incompatibleDeck

    public var errorDescription: String? {
        switch self {
        case .missingRequiredField(let name):
            return "A card is missing the required “\(name)” field."
        case .duplicateCard:
            return "This card is already in the deck."
        case .incompatibleDeck:
            return "Cards can only be moved to a deck that uses the same card template."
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
        let blueprint = NoteTypeRegistry.shared.blueprintOrBasic(for: deck.noteTypeID)
        try Self.validateRequiredFields(fieldValues, blueprint: blueprint)
        let candidateSignature = Self.signature(fieldValues, blueprint: blueprint)
        if deck.cards.contains(where: {
            Self.signature($0.fieldValues, blueprint: blueprint) == candidateSignature
        }) {
            throw CardRepositoryError.duplicateCard
        }

        let card = Card(noteTypeID: deck.noteTypeID, fieldValues: fieldValues, tags: tags)
        card.deck = deck
        context.insert(card)

        let scheduler = schedulers.schedulerOrDefault(for: deck.schedulerType)

        var directions: [ReviewDirection] = [.forward]
        if reverse && blueprint.supportsReverse { directions.append(.reverse) }

        for direction in directions {
            let rs = ReviewState(direction: direction, deckID: deck.id, snapshot: scheduler.newReviewState(now: now))
            rs.isSuspended = card.isFrozen
            rs.card = card
            context.insert(rs)
        }

        deck.updatedAt = .now
        do {
            try context.save()
            return card
        } catch {
            context.rollback()
            throw error
        }
    }

    /// tags == nil — теги не трогаем (вызовы, которым до тегов нет дела).
    public func update(_ card: Card, fieldValues: CardFieldValues, tags: [String]? = nil) throws {
        let blueprint = NoteTypeRegistry.shared.blueprintOrBasic(for: card.noteTypeID)
        try Self.validateRequiredFields(fieldValues, blueprint: blueprint)
        if let deck = card.deck {
            let candidateSignature = Self.signature(fieldValues, blueprint: blueprint)
            if deck.cards.contains(where: {
                $0.id != card.id
                    && Self.signature($0.fieldValues, blueprint: blueprint) == candidateSignature
            }) {
                throw CardRepositoryError.duplicateCard
            }
        }

        card.fieldValues = fieldValues
        if let tags { card.tags = tags }
        card.updatedAt = .now
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Перенос карточки в другую колоду: чиним денормализованный deckID состояний.
    public func move(_ card: Card, to deck: Deck) throws {
        guard card.noteTypeID == deck.noteTypeID else {
            throw CardRepositoryError.incompatibleDeck
        }
        let blueprint = NoteTypeRegistry.shared.blueprintOrBasic(for: deck.noteTypeID)
        let candidateSignature = Self.signature(card.fieldValues, blueprint: blueprint)
        if deck.cards.contains(where: {
            $0.id != card.id
                && Self.signature($0.fieldValues, blueprint: blueprint) == candidateSignature
        }) {
            throw CardRepositoryError.duplicateCard
        }

        card.deck = deck
        card.updatedAt = .now
        for rs in card.reviewStates { rs.deckID = deck.id }
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Заморозка/разморозка — мягкое исключение из учёбы без потери прогресса.
    public func setFrozen(_ card: Card, _ frozen: Bool) throws {
        card.isFrozen = frozen
        for rs in card.reviewStates { rs.isSuspended = frozen }
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    public func resetProgress(_ card: Card, now: Date = .now) throws {
        guard let deck = card.deck else { return }
        let scheduler = schedulers.schedulerOrDefault(for: deck.schedulerType)
        for rs in card.reviewStates { rs.apply(scheduler.newReviewState(now: now)) }
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    public func delete(_ card: Card) throws {
        // ReviewLog связан лишь по cardID (без каскада) — чистим вручную,
        // чтобы статистика не считала ответы по удалённой карточке.
        // Сбой чистки пробрасываем: тихий пропуск оставил бы осиротевшие логи.
        let id = card.id
        try context.delete(model: ReviewLog.self, where: #Predicate { $0.cardID == id })
        context.delete(card)
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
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
        for values in rows {
            try Self.validateRequiredFields(values, blueprint: blueprint)
        }

        var knownSignatures = Set(deck.cards.map {
            Self.signature($0.fieldValues, blueprint: blueprint)
        })
        var uniqueRows: [CardFieldValues] = []
        uniqueRows.reserveCapacity(rows.count)
        for values in rows {
            let signature = Self.signature(values, blueprint: blueprint)
            if knownSignatures.insert(signature).inserted {
                uniqueRows.append(values)
            }
        }
        guard !uniqueRows.isEmpty else { return 0 }

        var directions: [ReviewDirection] = [.forward]
        if reverse && blueprint.supportsReverse { directions.append(.reverse) }

        for values in uniqueRows {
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
        do {
            try context.save()
            return uniqueRows.count
        } catch {
            context.rollback()
            throw error
        }
    }

    private static func signature(
        _ values: CardFieldValues,
        blueprint: NoteTypeBlueprint
    ) -> String {
        blueprint.fields.map { field in
            "\(field.key)=\(normalized(values[field.key]?.text ?? ""))"
        }.joined(separator: "\u{1F}")
    }

    private static func normalized(_ text: String) -> String {
        text
            .folding(options: [.caseInsensitive, .widthInsensitive], locale: .current)
            .lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .joined(separator: " ")
    }

    private static func validateRequiredFields(
        _ values: CardFieldValues,
        blueprint: NoteTypeBlueprint
    ) throws {
        if let missing = blueprint.fields
            .filter(\.isRequired)
            .first(where: { values[$0.key]?.isEmpty ?? true }) {
            throw CardRepositoryError.missingRequiredField(missing.displayName)
        }
    }
}
