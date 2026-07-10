import Foundation
import SwiftData
import RecallCore
import RecallSharing

/// Мост между SwiftData-моделями и переносимым форматом `SharedDeck`:
/// экспорт колоды в DTO и установка DTO как новой колоды (или карточек в существующую).
@MainActor
public struct DeckSharingService {
    private let context: ModelContext
    private let schedulers: SchedulerRegistry

    public init(context: ModelContext, schedulers: SchedulerRegistry = .shared) {
        self.context = context
        self.schedulers = schedulers
    }

    // MARK: Экспорт

    /// Снимок колоды для передачи. Прогресс изучения не включается.
    /// `authorName` не передан — подставляется имя активного профиля (если есть):
    /// авторство едет в payload, старые читатели ключ игнорируют.
    public func export(_ deck: Deck, summary: String? = nil, authorName: String? = nil) -> SharedDeck {
        let cards = deck.cards
            .sorted { $0.createdAt < $1.createdAt }
            .map { card in
                SharedCard(
                    fields: card.fieldValues.mapValues(\.text),
                    tags: card.tags
                )
            }
        return SharedDeck(
            name: deck.name,
            summary: summary,
            authorName: authorName ?? signedInProfileName(),
            noteTypeID: deck.noteTypeID.rawValue,
            schedulerType: deck.schedulerType.rawValue,
            cards: cards,
            exportedAt: .now
        )
    }

    /// Имя активного офлайн/облачного профиля для подписи экспорта.
    private func signedInProfileName() -> String? {
        var descriptor = FetchDescriptor<UserProfile>(predicate: #Predicate { $0.isSignedIn })
        descriptor.fetchLimit = 1
        return (try? context.fetch(descriptor))?.first?.displayName
    }

    // MARK: Импорт

    /// Итог импорта файла для UI: готовый текст алерта + флаг успеха (для хаптики).
    /// Общий для LibraryView и onOpenURL — формулировки не расходятся.
    public struct FileImportOutcome: Sendable {
        public let message: String
        public let success: Bool
    }

    /// Импорт файла .recalldeck/.json: security-scoped доступ, декодирование,
    /// установка как новой колоды. Ошибки не пробрасываются — упаковываются
    /// в готовое сообщение, поскольку оба вызывающих экрана показывают алерт.
    public func importDeckFile(at url: URL) -> FileImportOutcome {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        do {
            let shared = try RecallDeckFile.decode(try Data(contentsOf: url))
            let deck = try install(shared)
            return FileImportOutcome(
                message: "“\(deck.name)” added to your decks (\(deck.cards.count) cards).",
                success: true
            )
        } catch {
            return FileImportOutcome(message: error.localizedDescription, success: false)
        }
    }

    /// Устанавливает переносимую колоду как новую локальную. Неизвестные шаблон или
    /// алгоритм тихо заменяются базовыми — файл от более новой версии остаётся читаемым.
    @discardableResult
    public func install(_ shared: SharedDeck, sourceLibraryID: String? = nil, now: Date = .now) throws -> Deck {
        let schedulerID = SchedulerIdentifier(rawValue: shared.schedulerType)
        let scheduler = schedulers.schedulerOrDefault(for: schedulerID)
        let noteTypeID = NoteTypeIdentifier(rawValue: shared.noteTypeID)
        let blueprint = NoteTypeRegistry.shared.blueprintOrBasic(for: noteTypeID)

        let deck = Deck(
            name: uniqueName(for: shared.name),
            schedulerType: scheduler.identifier,
            schedulerConfig: scheduler.defaultConfig,
            noteTypeID: blueprint.id
        )
        deck.sourceLibraryID = sourceLibraryID
        context.insert(deck)

        for row in shared.cards {
            insertCard(row, into: deck, blueprint: blueprint, scheduler: scheduler, now: now)
        }
        try context.save()
        return deck
    }

    /// Добавляет карточки переносимой колоды в существующую (импорт «в эту колоду»).
    @discardableResult
    public func merge(_ shared: SharedDeck, into deck: Deck, now: Date = .now) throws -> Int {
        let scheduler = schedulers.schedulerOrDefault(for: deck.schedulerType)
        let blueprint = NoteTypeRegistry.shared.blueprintOrBasic(for: deck.noteTypeID)
        for row in shared.cards {
            insertCard(row, into: deck, blueprint: blueprint, scheduler: scheduler, now: now)
        }
        deck.updatedAt = now
        try context.save()
        return shared.cards.count
    }

    // MARK: Внутреннее

    private func insertCard(
        _ row: SharedCard,
        into deck: Deck,
        blueprint: NoteTypeBlueprint,
        scheduler: any Scheduler,
        now: Date
    ) {
        // Поля, которых нет в шаблоне, не теряем — складываем в первое пустое/`back`.
        var values: CardFieldValues = [:]
        for (key, text) in row.fields where !text.isEmpty {
            values[key] = .text(text)
        }
        guard !values.isEmpty else { return }

        let card = Card(noteTypeID: blueprint.id, fieldValues: values, tags: row.tags)
        card.deck = deck
        context.insert(card)
        let rs = ReviewState(direction: .forward, deckID: deck.id, snapshot: scheduler.newReviewState(now: now))
        rs.card = card
        context.insert(rs)
    }

    /// «World Capitals», «World Capitals 2», … — чтобы повторная установка не путала колоды.
    private func uniqueName(for name: String) -> String {
        let existing = (try? context.fetch(FetchDescriptor<Deck>()))?.map(\.name) ?? []
        guard existing.contains(name) else { return name }
        var index = 2
        while existing.contains("\(name) \(index)") { index += 1 }
        return "\(name) \(index)"
    }
}
