import Testing
import Foundation
import SwiftData
import RecallCore
import RecallPersistence
import RecallScheduling
import RecallServices
@testable import RecallFeatureStudy

// Интеграция движка сессии с реальным SwiftData-стеком: freeze/reset mid-session
// и возврат из итогов по undo. См. примечание о хост-стабильности в StudyLoopTests.
@MainActor
@Suite("Study session model", .serialized)
struct StudySessionModelTests {
    // Контейнер обязан жить до конца теста: mainContext его не удерживает,
    // и ранний dealloc контейнера сбрасывает контекст, убивая все инстансы моделей.
    private func makeFixture(cards: Int = 3) throws -> (container: ModelContainer, deck: Deck, context: ModelContext) {
        NoteTypeRegistry.shared.registerBuiltins()
        Schedulers.registerBuiltins()
        let container = try RecallModelContainer.make(inMemory: true)
        let context = container.mainContext
        let deck = try DeckRepository(context: context).createDeck(name: "T", schedulerType: .sm2, noteTypeID: .basic)
        let repo = CardRepository(context: context)
        for i in 0..<cards {
            try repo.addCard(to: deck, fieldValues: ["front": .text("Q\(i)"), "back": .text("A\(i)")], reverse: false)
        }
        return (container, deck, context)
    }

    @Test("Позиция текущей карточки начинается с единицы, а прогресс — с нуля")
    func currentPositionIsOneBasedWhileProgressTracksCompletedCards() throws {
        let fixture = try makeFixture()
        defer { withExtendedLifetime(fixture.container) {} }
        let model = StudySessionModel(deck: fixture.deck, context: fixture.context, haptics: HapticsService(isEnabled: false))

        #expect(model.currentPosition == 1)
        #expect(model.progressFraction == 0)

        model.grade(.easy)

        #expect(model.currentPosition == 2)
        #expect(model.progressFraction == 1.0 / 3.0)
    }

    @Test("Freeze текущей карточки убирает её из очереди немедленно")
    func freezeDropsCurrentCardMidSession() throws {
        let fixture = try makeFixture()
        defer { withExtendedLifetime(fixture.container) {} }
        let model = StudySessionModel(deck: fixture.deck, context: fixture.context, haptics: HapticsService(isEnabled: false))
        #expect(model.total == 3)

        let frozen = try #require(model.current)
        try CardRepository(context: fixture.context).setFrozen(try #require(frozen.card), true)
        model.skipCurrentAndDropSuspended()

        #expect(model.total == 2)
        #expect(model.current !== frozen)
        #expect(model.queue.allSatisfy { !$0.isSuspended })
        #expect(!model.finished)
    }

    @Test("Freeze последней оставшейся карточки завершает сессию")
    func freezeLastCardFinishesSession() throws {
        let fixture = try makeFixture(cards: 1)
        defer { withExtendedLifetime(fixture.container) {} }
        let model = StudySessionModel(deck: fixture.deck, context: fixture.context, haptics: HapticsService(isEnabled: false))

        let frozen = try #require(model.current)
        try CardRepository(context: fixture.context).setFrozen(try #require(frozen.card), true)
        model.skipCurrentAndDropSuspended()

        #expect(model.current == nil)
        #expect(model.finished)
    }

    @Test("Reset прогресса пропускает текущую карточку, не выкидывая её из колоды")
    func resetSkipsCurrentCard() throws {
        let fixture = try makeFixture()
        defer { withExtendedLifetime(fixture.container) {} }
        let model = StudySessionModel(deck: fixture.deck, context: fixture.context, haptics: HapticsService(isEnabled: false))

        let reset = try #require(model.current)
        try CardRepository(context: fixture.context).resetProgress(try #require(reset.card))
        model.skipCurrentAndDropSuspended()

        #expect(model.total == 3)         // из очереди ничего не удалено
        #expect(model.current !== reset)  // но показ ушёл к следующей
        #expect(!model.finished)
    }

    @Test("Undo с экрана итогов возвращает в сессию на последнюю карточку")
    func undoFromSummaryReturnsToSession() throws {
        let fixture = try makeFixture()
        defer { withExtendedLifetime(fixture.container) {} }
        let model = StudySessionModel(deck: fixture.deck, context: fixture.context, haptics: HapticsService(isEnabled: false))

        while let _ = model.current {
            model.reveal()
            model.grade(.easy)   // easy: сразу в review, без перепоказов в сессии
        }
        #expect(model.finished)
        #expect(model.canUndo)

        model.undo()
        #expect(!model.finished)
        #expect(model.current != nil)
        #expect(model.reviewedCount == 2)
    }

    @Test("Undo после reset-пропуска: отменённая карточка текущая, пропущенная вернётся позже")
    func undoAfterResetSkipRestoresGradedCard() throws {
        let fixture = try makeFixture()
        defer { withExtendedLifetime(fixture.container) {} }
        let model = StudySessionModel(deck: fixture.deck, context: fixture.context, haptics: HapticsService(isEnabled: false))

        let a = try #require(model.current)
        model.grade(.easy)   // A оценена нераскрытой — undo обязан вернуть «не раскрыто»

        let b = try #require(model.current)
        #expect(b !== a)
        try CardRepository(context: fixture.context).resetProgress(try #require(b.card))
        model.skipCurrentAndDropSuspended()   // reset-пропуск двигает index без undo-записи

        model.undo()
        // Раньше слепой index − 1 показывал B (чужую карточку) раскрытой,
        // а отменённая A больше не появлялась в сессии.
        #expect(model.current === a)
        #expect(!model.isRevealed)
        #expect(a.state == .notStudied)

        model.grade(.easy)
        #expect(model.current === b)   // пропущенная B возвращается следом
        #expect(!model.finished)
    }

    @Test("Undo возвращает карточку, даже если prune выкинул её из очереди целиком")
    func undoReinsertsCardPrunedFromQueue() throws {
        let fixture = try makeFixture()
        defer { withExtendedLifetime(fixture.container) {} }
        let model = StudySessionModel(deck: fixture.deck, context: fixture.context, haptics: HapticsService(isEnabled: false))

        let a = try #require(model.current)
        model.reveal()
        model.grade(.good)   // learning-шаг: перепоказ A в конце очереди
        #expect(model.total == 4)

        // Freeze уже отвеченной A (не текущей): prune убирает оба её вхождения.
        try CardRepository(context: fixture.context).setFrozen(try #require(a.card), true)
        model.skipCurrentAndDropSuspended()
        #expect(model.queue.allSatisfy { $0 !== a })

        model.undo()
        // Элемента нет в очереди — undo возвращает его на текущую позицию,
        // иначе отмена «теряла» бы карточку.
        #expect(model.current === a)
        #expect(model.isRevealed)   // оценка была после раскрытия
        #expect(model.reviewedCount == 0)
    }
}
