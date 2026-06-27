import Testing
import Foundation
import SwiftData
import RecallPersistence
import RecallScheduling
import RecallCore

// Интеграционные тесты основного цикла на реальном SwiftData-стеке.
//
// Сьют отключён для `swift test`: на macOS-хосте инициализация SwiftData
// `ModelContainer` в SPM-тест-харнессе нестабильно падает (SIGTRAP) —
// это ограничение хост-окружения, не приложения (на iOS контейнер
// создаётся, приложение запускается). Код компилируется против реальных
// модулей и служит исполняемой спецификацией цикла; для прогона на устройстве
// его подключают к iOS-тест-таргету.
@MainActor
@Suite("Study loop integration", .serialized, .disabled("Host SwiftData ModelContainer init traps in SPM test harness; run on iOS simulator."))
struct StudyLoopTests {
    private func makeContext() throws -> ModelContext {
        NoteTypeRegistry.shared.registerBuiltins()
        Schedulers.registerBuiltins()
        let container = try RecallModelContainer.make(inMemory: true)
        return container.mainContext
    }

    @Test("Создание колоды, добавление карточек, статистика и очередь")
    func createDeckAddCardsBuildQueue() throws {
        let context = try makeContext()
        let deck = try DeckRepository(context: context).createDeck(name: "Test", schedulerType: .sm2, noteTypeID: .basic)

        let cardRepo = CardRepository(context: context)
        for i in 0..<3 {
            try cardRepo.addCard(to: deck, fieldValues: ["front": .text("Q\(i)"), "back": .text("A\(i)")], reverse: false)
        }

        let service = SchedulingService(context: context)
        let stats = service.statistics(for: deck)
        #expect(stats.totalCards == 3)
        #expect(stats.notStudied == 3)
        #expect(stats.todayNew == 3)
        #expect(stats.todayTotal == 3)

        let queue = service.todayQueue(for: deck)
        #expect(queue.count == 3)
        #expect(queue.allSatisfy { $0.state == .notStudied })
    }

    @Test("Оценка карточки двигает состояние и пишет лог")
    func gradingTransitionsAndLogs() throws {
        let context = try makeContext()
        let deck = try DeckRepository(context: context).createDeck(name: "Test", noteTypeID: .basic)
        let cardRepo = CardRepository(context: context)
        for i in 0..<2 {
            try cardRepo.addCard(to: deck, fieldValues: ["front": .text("Q\(i)"), "back": .text("A\(i)")], reverse: false)
        }

        let service = SchedulingService(context: context)
        let queue = service.todayQueue(for: deck)
        let session = try service.startSession(for: deck)

        _ = try service.grade(queue[0], rating: .good, in: deck, session: session)
        #expect(queue[0].state == .learning)

        _ = try service.grade(queue[1], rating: .easy, in: deck, session: session)
        #expect(queue[1].state == .review)
        #expect(queue[1].interval == 4 * 86_400)

        let logs = try context.fetch(FetchDescriptor<ReviewLog>())
        #expect(logs.count == 2)
        #expect(session.cardsReviewed == 2)
        #expect(service.statistics(for: deck).notStudied == 0)
    }

    @Test("Reverse-карточка создаёт два состояния повторения")
    func reverseCreatesTwoStates() throws {
        let context = try makeContext()
        let deck = try DeckRepository(context: context).createDeck(name: "Rev", noteTypeID: .basic)
        let card = try CardRepository(context: context)
            .addCard(to: deck, fieldValues: ["front": .text("f"), "back": .text("b")], reverse: true)
        #expect(card.reviewStates.count == 2)
        #expect(Set(card.reviewStates.map(\.direction)) == [.forward, .reverse])
    }

    @Test("Заморозка исключает карточку из очереди на сегодня")
    func freezeExcludesFromQueue() throws {
        let context = try makeContext()
        let deck = try DeckRepository(context: context).createDeck(name: "Freeze", noteTypeID: .basic)
        let cardRepo = CardRepository(context: context)
        let card = try cardRepo.addCard(to: deck, fieldValues: ["front": .text("f"), "back": .text("b")], reverse: false)
        try cardRepo.setFrozen(card, true)
        #expect(SchedulingService(context: context).todayQueue(for: deck).isEmpty)
    }
}
