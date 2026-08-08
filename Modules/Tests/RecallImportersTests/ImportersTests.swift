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

    @Test("Unicode and every custom template field survive CSV parsing")
    func multilingualCustomFields() throws {
        let custom = ImportOptions(
            fieldSeparator: ",",
            fieldKeys: ["cueRU", "cueEN", "serbianCyrillic", "serbianLatin", "pronunciation", "usage"],
            skipsHeaderRow: true,
            requiredFieldKeys: ["cueRU", "serbianCyrillic", "serbianLatin"]
        )
        let text = "RU,EN,Cyrillic,Latin,Pronunciation,Usage\n\"Спасибо, большое\",Thank you very much,Хвала пуно,Hvala puno,хвала пуно,Вежливо"
        let result = try sut.parse(text: text, options: custom)
        let fields = try #require(result.cards.first?.fieldValues)
        #expect(fields["cueRU"] == "Спасибо, большое")
        #expect(fields["serbianCyrillic"] == "Хвала пуно")
        #expect(fields["serbianLatin"] == "Hvala puno")
        #expect(fields["pronunciation"] == "хвала пуно")
        #expect(fields["usage"] == "Вежливо")
    }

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

@Suite("Required-field validation")
struct RequiredFieldValidationTests {
    @Test("Paste: строка без обязательного поля пропускается с предупреждением")
    func pasteSkipsMissingRequired() throws {
        let options = ImportOptions(
            requiredFieldKeys: ["front", "back"],
            fieldDisplayNames: ["back": "Back side"]
        )
        let result = try PasteImporter().parse(text: "Hello\tПривет\nLonely", options: options)
        #expect(result.cards.count == 1)
        #expect(result.warnings == ["Row 2 skipped — missing Back side"])
    }

    @Test("CSV: пропуски считаются и сводятся в одну строку для UI")
    func csvWarningSummary() throws {
        let options = ImportOptions(fieldSeparator: ",", fieldKeys: ["front", "back"], requiredFieldKeys: ["back"])
        let result = try CSVImporter().parse(text: "a,\nb,\nc,answer\n", options: options)
        #expect(result.cards.count == 1)
        #expect(result.warnings.count == 2)
        #expect(result.warningSummary == "2 rows skipped — missing back")
    }

    @Test("Все строки невалидны → пустой результат с предупреждениями, не ошибка")
    func allSkippedKeepsWarnings() throws {
        let options = ImportOptions(fieldSeparator: ",", fieldKeys: ["front", "back"], requiredFieldKeys: ["back"])
        let result = try CSVImporter().parse(text: "a,\nb,\n", options: options)
        #expect(result.cards.isEmpty)
        #expect(result.warningSummary == "2 rows skipped — missing back")
    }

    @Test("CSV: обязательное поле из кавычечных переводов строк — пропуск, не пустышка")
    func csvQuotedNewlineOnlyRequiredCell() throws {
        // Кавычечная ячейка "\n" раньше считалась заполненной, а CardContent
        // при сохранении её отбрасывал — батч падал целиком после валидного превью.
        let options = ImportOptions(fieldSeparator: ",", fieldKeys: ["front", "back"], requiredFieldKeys: ["back"])
        let result = try CSVImporter().parse(text: "hello,\"\n\"\nq,a\n", options: options)
        #expect(result.cards.count == 1)
        #expect(result.cards.first?.fieldValues["front"] == "q")
        #expect(result.warnings == ["Row 1 skipped — missing back"])
    }

    @Test("CSV: строка из одних кавычечных пробелов и переводов строк пропускается")
    func csvWhitespaceOnlyRowSkipped() throws {
        let options = ImportOptions(fieldSeparator: ",", fieldKeys: ["front", "back"])
        let result = try CSVImporter().parse(text: "\" \n \",\"\n\"\nq,a\n", options: options)
        #expect(result.cards.count == 1)
        #expect(result.cards.first?.fieldValues["front"] == "q")
    }

    @Test("Paste: обязательное поле из одних пробелов — пропуск с предупреждением")
    func pasteWhitespaceOnlyRequiredCell() throws {
        let options = ImportOptions(requiredFieldKeys: ["front", "back"])
        let result = try PasteImporter().parse(text: "Hello\t   \nQ\tA", options: options)
        #expect(result.cards.count == 1)
        #expect(result.cards.first?.fieldValues["front"] == "Q")
        #expect(result.warnings == ["Row 1 skipped — missing back"])
    }

    @Test("Разные причины пропуска — сводка только со счётчиком")
    func mixedReasonsSummary() {
        let result = ImportResult(cards: [], warnings: [
            "Row 1 skipped — no data",
            "Row 2 skipped — missing back",
        ])
        #expect(result.warningSummary == "2 rows skipped")
    }
}

@Suite("SeparatorSniffer")
struct SeparatorSnifferTests {
    @Test(".tsv/.tab всегда означает таб, содержимое не смотрим")
    func tabExtensionWins() {
        #expect(SeparatorSniffer.sniff(fileExtension: "tsv", text: "a,b") == "\t")
        #expect(SeparatorSniffer.sniff(fileExtension: "TAB", text: "a;b") == "\t")
    }

    @Test("Разделитель определяется по первой непустой строке")
    func contentSniffing() {
        #expect(SeparatorSniffer.sniff(fileExtension: "csv", text: "a,b\nc,d") == ",")
        #expect(SeparatorSniffer.sniff(fileExtension: nil, text: "a\tb") == "\t")
        #expect(SeparatorSniffer.sniff(fileExtension: "txt", text: "\n\na;b;c") == ";")
    }

    @Test("Побеждает самый частый кандидат; при равенстве — таб")
    func frequencyAndTieBreak() {
        #expect(SeparatorSniffer.sniff(fileExtension: nil, text: "a;b;c, d") == ";")
        #expect(SeparatorSniffer.sniff(fileExtension: nil, text: "a\tb,c") == "\t")
    }

    @Test("Разделители внутри кавычек — текст ячейки, не кандидаты")
    func quotedSeparatorsIgnored() {
        #expect(SeparatorSniffer.sniff(fileExtension: nil, text: "\"Hello, my friend\"\tGreeting") == "\t")
        #expect(SeparatorSniffer.sniff(fileExtension: nil, text: "\"a;b;c\",d") == ",")
    }

    @Test("Нет кандидатов — nil, выбор пользователя не трогаем")
    func noCandidates() {
        #expect(SeparatorSniffer.sniff(fileExtension: "csv", text: "plain text") == nil)
        #expect(SeparatorSniffer.sniff(fileExtension: nil, text: "   \n ") == nil)
        // Вся строка в кавычках — кандидатов снаружи нет.
        #expect(SeparatorSniffer.sniff(fileExtension: nil, text: "\"a,b\"") == nil)
    }
}
