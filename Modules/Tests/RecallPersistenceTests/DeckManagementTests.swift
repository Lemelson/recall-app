import Testing
import Foundation
import SwiftData
import RecallPersistence
import RecallScheduling
import RecallCore

// Тесты раунда 4: применение пресетов, дублирование и архив колод.
// Реальный SwiftData-стек на хосте (паттерн StudyLoopTests: контейнер живёт
// до конца теста через withExtendedLifetime).
@MainActor
@Suite("Deck management", .serialized)
struct DeckManagementTests {
    private func makeStack() throws -> (container: ModelContainer, context: ModelContext) {
        NoteTypeRegistry.shared.registerBuiltins()
        Schedulers.registerBuiltins()
        let container = try RecallModelContainer.make(inMemory: true)
        return (container, container.mainContext)
    }

    // MARK: applyPreset

    @Test("Создание с пресетом одним сохранением совпадает со сменой алгоритма")
    func presetCreationParity() throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let repo = DeckRepository(context: context)
        let preset = try #require(LearningAlgorithmCatalog.preset(for: .medical))

        // Путь NewDeckSheet: все выбранные значения входят в единственный create/save.
        let created = try repo.createDeck(
            name: "A",
            schedulerType: preset.id,
            noteTypeID: .basic,
            newCardsPerDayLimit: try #require(preset.recommendedNewCardsPerDay)
        )

        // Путь LearningAlgorithmPickerView: существующая колода меняет алгоритм.
        let switched = try repo.createDeck(name: "B", schedulerType: .sm2, noteTypeID: .basic)
        try repo.applyPreset(preset, to: switched)

        #expect(created.schedulerType == .medical)
        #expect(created.schedulerType == switched.schedulerType)
        #expect(created.schedulerConfig == switched.schedulerConfig)
        #expect(created.newCardsPerDayLimit == switched.newCardsPerDayLimit)
        // Рекомендация пресета применена (Medical снимает дневной лимит).
        #expect(created.newCardsPerDayLimit == preset.recommendedNewCardsPerDay)
        // Конфиг — дефолтный конфиг планировщика пресета, не осколки прежнего.
        let scheduler = try #require(SchedulerRegistry.shared.scheduler(for: .medical))
        #expect(created.schedulerConfig == scheduler.defaultConfig)
    }

    @Test("applyPreset без рекомендации не трогает дневной лимит")
    func applyPresetKeepsLimitWhenNoRecommendation() throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let repo = DeckRepository(context: context)
        let deck = try repo.createDeck(name: "Keep", noteTypeID: .basic, newCardsPerDayLimit: 7)
        let preset = try #require(LearningAlgorithmCatalog.preset(for: .fsrs))
        #expect(preset.recommendedNewCardsPerDay == nil)

        try repo.applyPreset(preset, to: deck)
        #expect(deck.schedulerType == .fsrs)
        #expect(deck.newCardsPerDayLimit == 7)
    }

    // MARK: Дублирование

    @Test("duplicate сохраняет заморозку карточек и suspended-состояния")
    func duplicatePreservesFrozenState() throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let repo = DeckRepository(context: context)
        let cardRepo = CardRepository(context: context)
        let deck = try repo.createDeck(name: "Source", noteTypeID: .basic)
        let frozen = try cardRepo.addCard(to: deck, fieldValues: ["front": .text("f"), "back": .text("b")], reverse: true)
        try cardRepo.setFrozen(frozen, true)
        try cardRepo.addCard(to: deck, fieldValues: ["front": .text("f2"), "back": .text("b2")], reverse: false)

        let copy = try repo.duplicate(deck)

        #expect(copy.cards.count == 2)
        let frozenCopy = try #require(copy.cards.first { $0.isFrozen })
        // Оба направления замороженной карточки исключены из учёбы.
        #expect(frozenCopy.reviewStates.count == 2)
        #expect(frozenCopy.reviewStates.allSatisfy { $0.isSuspended })
        let activeCopy = try #require(copy.cards.first { !$0.isFrozen })
        #expect(activeCopy.reviewStates.allSatisfy { !$0.isSuspended })
        // Заморозка видна и очереди: только незамороженная карточка на сегодня.
        #expect(SchedulingService(context: context).todayQueue(for: copy).count == 1)
    }

    @Test("duplicate уникализирует имя: «X copy», «X copy 2»")
    func duplicateUniquifiesNames() throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let repo = DeckRepository(context: context)
        let deck = try repo.createDeck(name: "X", noteTypeID: .basic)

        let first = try repo.duplicate(deck)
        let second = try repo.duplicate(deck)
        let third = try repo.duplicate(deck)

        #expect(first.name == "X copy")
        #expect(second.name == "X copy 2")
        #expect(third.name == "X copy 3")
    }

    // MARK: Exact card duplicates

    @Test("Bulk add skips duplicates already in the deck and inside the batch")
    func bulkAddSkipsExactDuplicates() throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let deck = try DeckRepository(context: context).createDeck(name: "Words", noteTypeID: .basic)
        let repo = CardRepository(context: context)

        _ = try repo.addCard(
            to: deck,
            fieldValues: ["front": .text("  Hello "), "back": .text("Здраво")],
            reverse: false
        )

        let added = try repo.addCards(
            to: deck,
            rows: [
                ["front": .text("hello"), "back": .text("Здраво")],
                ["front": .text("Station"), "back": .text("Станица")],
                ["front": .text(" station "), "back": .text("Станица")],
            ],
            reverse: true
        )

        #expect(added == 1)
        #expect(deck.cards.count == 2)
        #expect(deck.cards.first { $0.frontPreview == "Station" }?.reviewStates.count == 2)
    }

    @Test("Manual add reports an exact duplicate instead of inserting it")
    func manualAddReportsDuplicate() throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let deck = try DeckRepository(context: context).createDeck(name: "Words", noteTypeID: .basic)
        let repo = CardRepository(context: context)

        _ = try repo.addCard(
            to: deck,
            fieldValues: ["front": .text("c"), "back": .text("letter")],
            reverse: false
        )

        #expect(throws: CardRepositoryError.duplicateCard) {
            _ = try repo.addCard(
                to: deck,
                fieldValues: ["front": .text(" C "), "back": .text("letter")],
                reverse: false
            )
        }
        #expect(deck.cards.count == 1)
    }

    @Test("Editing or moving cannot create a duplicate")
    func updateAndMoveRejectDuplicates() throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let source = try DeckRepository(context: context).createDeck(name: "Source", noteTypeID: .basic)
        let destination = try DeckRepository(context: context).createDeck(name: "Destination", noteTypeID: .basic)
        let repo = CardRepository(context: context)

        let editable = try repo.addCard(
            to: source,
            fieldValues: ["front": .text("Alpha"), "back": .text("One")],
            reverse: false
        )
        _ = try repo.addCard(
            to: source,
            fieldValues: ["front": .text("Beta"), "back": .text("Two")],
            reverse: false
        )
        _ = try repo.addCard(
            to: destination,
            fieldValues: ["front": .text("Alpha"), "back": .text("One")],
            reverse: false
        )

        #expect(throws: CardRepositoryError.duplicateCard) {
            try repo.update(
                editable,
                fieldValues: ["front": .text(" beta "), "back": .text("TWO")]
            )
        }
        #expect(editable.frontPreview == "Alpha")

        #expect(throws: CardRepositoryError.duplicateCard) {
            try repo.move(editable, to: destination)
        }
        #expect(editable.deck?.id == source.id)
    }

    @Test("Cards cannot move between incompatible templates")
    func moveRejectsIncompatibleTemplate() throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let basic = try DeckRepository(context: context).createDeck(name: "Basic", noteTypeID: .basic)
        let serbian = try DeckRepository(context: context).createDeck(
            name: "Serbian",
            noteTypeID: .serbianTravel
        )
        let repo = CardRepository(context: context)
        let card = try repo.addCard(
            to: basic,
            fieldValues: ["front": .text("Hello"), "back": .text("Здраво")],
            reverse: false
        )

        #expect(throws: CardRepositoryError.incompatibleDeck) {
            try repo.move(card, to: serbian)
        }
        #expect(card.deck?.id == basic.id)
    }

    // MARK: Архив

    @Test("Архивная колода исключена из очереди и статистики «на сегодня»")
    func archivedDeckExcludedFromQueueAndStats() throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let repo = DeckRepository(context: context)
        let cardRepo = CardRepository(context: context)
        let deck = try repo.createDeck(name: "Arch", noteTypeID: .basic)
        for i in 0..<3 {
            try cardRepo.addCard(to: deck, fieldValues: ["front": .text("Q\(i)"), "back": .text("A\(i)")], reverse: false)
        }

        let service = SchedulingService(context: context)
        #expect(service.todayQueue(for: deck).count == 3)

        try repo.setArchived(deck, true)
        #expect(service.todayQueue(for: deck).isEmpty)
        let stats = service.statistics(for: deck)
        #expect(stats.todayTotal == 0)
        // Состав колоды остаётся видимым — архив не «теряет» карточки.
        #expect(stats.totalCards == 3)
        #expect(stats.notStudied == 3)

        // Разархивация возвращает колоду в учёбу.
        try repo.setArchived(deck, false)
        #expect(service.todayQueue(for: deck).count == 3)
        #expect(service.statistics(for: deck).todayTotal == 3)
    }
}

// Finding G: «Turn on & publish» на свежей установке (строки настроек нет)
// обязан создать строку, а не писать флаг в никуда.
@MainActor
@Suite("User settings ensure", .serialized)
struct UserSettingsEnsureTests {
    @Test("ensure создаёт единственную строку и идемпотентен")
    func ensureCreatesSingleRow() throws {
        let container = try RecallModelContainer.make(inMemory: true)
        defer { withExtendedLifetime(container) {} }
        let context = container.mainContext

        #expect(try context.fetch(FetchDescriptor<UserSettings>()).isEmpty)

        // Свежая установка: строка создаётся, флаг персистится.
        UserSettings.ensure(in: context).allowPublishing = true
        try context.save()

        let rows = try context.fetch(FetchDescriptor<UserSettings>())
        #expect(rows.count == 1)
        #expect(rows.first?.allowPublishing == true)

        // Повторный вызов возвращает ту же строку, дубликатов нет.
        let again = UserSettings.ensure(in: context)
        #expect(again.allowPublishing)
        #expect(try context.fetch(FetchDescriptor<UserSettings>()).count == 1)
    }
}
