import Testing
import Foundation
import SwiftData
import RecallPersistence
import RecallCore

// Тесты раунда 6: CSV-экспорт журнала повторений (локальный бэкап из Terms).
@MainActor
@Suite("Review log CSV export", .serialized)
struct ReviewLogExportTests {
    private func makeStack() throws -> (container: ModelContainer, context: ModelContext) {
        NoteTypeRegistry.shared.registerBuiltins()
        let container = try RecallModelContainer.make(inMemory: true)
        return (container, container.mainContext)
    }

    @Test("escape: RFC 4180 — кавычки, запятые, переводы строк")
    func escaping() {
        #expect(ReviewLogCSV.escape("plain") == "plain")
        #expect(ReviewLogCSV.escape("a,b") == "\"a,b\"")
        #expect(ReviewLogCSV.escape("say \"hi\"") == "\"say \"\"hi\"\"\"")
        #expect(ReviewLogCSV.escape("two\nlines") == "\"two\nlines\"")
    }

    @Test("row: интервалы в днях, поля в порядке заголовка")
    func rowFormat() {
        let cardID = UUID()
        let log = ReviewLog(
            cardID: cardID, deckID: UUID(), reviewStateID: nil, sessionID: nil,
            rating: .good, direction: .forward, stateBefore: .learning,
            timestamp: Date(timeIntervalSince1970: 0),
            intervalBefore: 86_400, intervalAfter: 172_800, responseTimeMs: 1234
        )
        let row = ReviewLogCSV.row(log, deckName: "My, deck")
        let fields = ["1970-01-01T00:00:00Z", "\"My, deck\"", cardID.uuidString,
                      "good", "forward", "learning", "1.00", "2.00", "1234"]
        #expect(row == fields.joined(separator: ","))
        #expect(ReviewLogCSV.header.split(separator: ",").count == fields.count)
    }

    @Test("export: заголовок + все логи по возрастанию времени, имя колоды по deckID")
    func exportAll() throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }

        let deck = Deck(name: "Serbian")
        context.insert(deck)
        let later = ReviewLog(
            cardID: UUID(), deckID: deck.id, reviewStateID: nil, sessionID: nil,
            rating: .easy, direction: .forward, stateBefore: .review,
            timestamp: Date(timeIntervalSince1970: 2000),
            intervalBefore: 0, intervalAfter: 0, responseTimeMs: 10
        )
        let earlier = ReviewLog(
            cardID: UUID(), deckID: UUID(), reviewStateID: nil, sessionID: nil,
            rating: .again, direction: .reverse, stateBefore: .notStudied,
            timestamp: Date(timeIntervalSince1970: 1000),
            intervalBefore: 0, intervalAfter: 0, responseTimeMs: 20
        )
        context.insert(later)
        context.insert(earlier)
        try context.save()

        let csv = try ReviewLogCSV.export(context: context)
        let lines = csv.split(separator: "\n").map(String.init)
        #expect(lines.count == 3)
        #expect(lines[0] == ReviewLogCSV.header)
        // Сортировка по времени: сначала ранний лог (колода удалена → пустое имя).
        #expect(lines[1].contains("again"))
        #expect(lines[1].contains(",,") || lines[1].hasPrefix("1970"))
        #expect(lines[2].contains("Serbian"))
        #expect(csv.hasSuffix("\n"))
    }
}
