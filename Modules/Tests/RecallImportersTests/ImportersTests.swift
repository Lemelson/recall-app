import Testing
import Foundation
@testable import RecallImporters
import RecallCore

@Suite("PasteImporter")
struct PasteImporterTests {
    let sut = PasteImporter()

    @Test("Табы разбивают строку на front/back")
    func tabSeparated() throws {
        let result = try sut.parse(text: "Hello\tПривет\nBye\tПока", options: ImportOptions())
        #expect(result.cards.count == 2)
        #expect(result.cards[0].fieldValues["front"] == "Hello")
        #expect(result.cards[0].fieldValues["back"] == "Привет")
    }

    @Test("Падает обратно на запятую, если таба нет")
    func commaFallback() throws {
        let result = try sut.parse(text: "Hello,Привет", options: ImportOptions())
        #expect(result.cards.first?.fieldValues["back"] == "Привет")
    }

    @Test("Пустой ввод даёт ошибку")
    func emptyThrows() {
        #expect(throws: ImportError.self) {
            try sut.parse(text: "   \n  ", options: ImportOptions())
        }
    }
}

@Suite("CSVImporter")
struct CSVImporterTests {
    let sut = CSVImporter()
    var options: ImportOptions { ImportOptions(fieldSeparator: ",", fieldKeys: ["front", "back"]) }

    @Test("Кавычки и запятые внутри ячейки сохраняются")
    func quotedFields() throws {
        let csv = "\"Hello, world\",greeting\nbye,\"see ya\"\n"
        let result = try sut.parse(text: csv, options: options)
        #expect(result.cards.count == 2)
        #expect(result.cards[0].fieldValues["front"] == "Hello, world")
        #expect(result.cards[1].fieldValues["back"] == "see ya")
    }

    @Test("Экранированные кавычки \"\" превращаются в одну")
    func escapedQuotes() throws {
        let csv = "\"say \"\"hi\"\"\",greeting\n"
        let result = try sut.parse(text: csv, options: options)
        #expect(result.cards.first?.fieldValues["front"] == "say \"hi\"")
    }

    @Test("Заголовок пропускается при skipsHeaderRow")
    func skipsHeader() throws {
        let csv = "Front,Back\nHello,Привет\n"
        let result = try sut.parse(text: csv, options: ImportOptions(fieldSeparator: ",", fieldKeys: ["front", "back"], skipsHeaderRow: true))
        #expect(result.cards.count == 1)
        #expect(result.cards.first?.fieldValues["front"] == "Hello")
    }
}
