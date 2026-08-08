import Testing
import Foundation
import SQLite3
import RecallCore
@testable import RecallImporters

@Suite("Anki .apkg import")
struct AnkiPackageTests {
    @Test("Basic destination keeps every trailing Anki field on the back")
    func mapsTrailingFieldsIntoBasicBack() throws {
        let dbData = try makeAnkiDatabase(rows: ["Q\u{1F}A\u{1F}B"])
        let zip = makeStoredZip(entries: [("collection.anki21", dbData)])
        let note = try #require(AnkiPackage.extract(from: zip).notes.first)

        let values = AnkiImportMapper.fieldValues(
            for: note,
            destinationFields: NoteTypeBlueprint.basic.fields
        )

        #expect(values["front"] == "Q")
        #expect(values["back"] == "A\nB")
    }

    @Test("Multi-field destination preserves positional Anki fields")
    func mapsEverySerbianTemplateFieldByPosition() throws {
        let dbData = try makeAnkiDatabase(rows: [
            "Спасибо\u{1F}Thank you\u{1F}Хвала\u{1F}Hvala\u{1F}хвала\u{1F}Вежливо",
        ])
        let zip = makeStoredZip(entries: [("collection.anki21", dbData)])
        let note = try #require(AnkiPackage.extract(from: zip).notes.first)

        let values = AnkiImportMapper.fieldValues(
            for: note,
            destinationFields: NoteTypeBlueprint.serbianTravel.fields
        )

        #expect(values["cueRU"] == "Спасибо")
        #expect(values["cueEN"] == "Thank you")
        #expect(values["serbianCyrillic"] == "Хвала")
        #expect(values["serbianLatin"] == "Hvala")
        #expect(values["pronunciation"] == "хвала")
        #expect(values["usage"] == "Вежливо")
    }

    @Test("Reverse defaults on only for built-in language templates")
    func reverseDefaults() {
        #expect(!AnkiImportMapper.defaultReverse(for: .basic))
        #expect(AnkiImportMapper.defaultReverse(for: .languageTriple))
        #expect(AnkiImportMapper.defaultReverse(for: .serbianTravel))
        #expect(!AnkiImportMapper.defaultReverse(for: "custom.generic"))
    }

    @Test("Original multi-field note remains available for template-aware import")
    func preservesSourceFields() throws {
        let dbData = try makeAnkiDatabase(rows: ["Русский\u{1F}English\u{1F}Српски\u{1F}Srpski"])
        let zip = makeStoredZip(entries: [("collection.anki21", dbData)])
        let result = try AnkiPackage.extract(from: zip)
        let note = try #require(result.notes.first)
        #expect(note.front == "Русский")
        #expect(note.back == "English\nСрпски\nSrpski")
        #expect(note.sourceFields == ["Русский", "English", "Српски", "Srpski"])
    }

    @Test("Полный путь: zip → SQLite → карточки с чисткой HTML")
    func endToEnd() throws {
        let dbData = try makeAnkiDatabase(rows: [
            "What is the capital of France?\u{1F}Paris",
            "<div>2 + 2</div>\u{1F}<b>4</b><br>four[sound:four.mp3]",
            "front only no back",
            "\u{1F}",   // полностью пустая запись — пропускается молча
        ])
        let zip = makeStoredZip(entries: [("collection.anki21", dbData)])

        let result = try AnkiPackage.extract(from: zip)
        #expect(result.notes.count == 3)
        #expect(result.notes[0] == .init(
            front: "What is the capital of France?",
            back: "Paris",
            sourceFields: ["What is the capital of France?", "Paris"]
        ))
        #expect(result.notes[1] == .init(
            front: "2 + 2",
            back: "4\nfour",
            sourceFields: ["2 + 2", "4\nfour"]
        ))
        #expect(result.notes[2] == .init(
            front: "front only no back",
            back: "",
            sourceFields: ["front only no back"]
        ))
        #expect(result.mediaSkippedCount == 1)
        #expect(result.deckCount == 1)
        #expect(result.warnings.isEmpty)
    }

    @Test("Legacy-имя collection.anki2 тоже находится")
    func legacyCollectionName() throws {
        let dbData = try makeAnkiDatabase(rows: ["Q\u{1F}A"])
        let zip = makeStoredZip(entries: [("collection.anki2", dbData)])
        let result = try AnkiPackage.extract(from: zip)
        #expect(result.notes == [.init(front: "Q", back: "A", sourceFields: ["Q", "A"])])
    }

    @Test("Новый zstd-формат даёт понятную ошибку с инструкцией")
    func newFormatDetected() throws {
        let zip = makeStoredZip(entries: [("collection.anki21b", Data([0x28, 0xB5, 0x2F, 0xFD]))])
        #expect(throws: AnkiPackage.ImportError.newFormatUnsupported) {
            _ = try AnkiPackage.extract(from: zip)
        }
    }

    @Test("Неизвестный метод сжатия записи → unsupportedCompression")
    func unsupportedCompressionMethod() throws {
        let zip = makeStoredZip(entries: [("collection.anki21", Data([1, 2, 3]))], method: 93)
        #expect(throws: AnkiPackage.ImportError.unsupportedCompression) {
            _ = try AnkiPackage.extract(from: zip)
        }
    }

    @Test("Пустой deflate с заявленным размером не вызывает crash")
    func emptyDeflatePayloadIsRejected() {
        let zip = makeStoredZip(
            entries: [("collection.anki21", Data())],
            method: 8,
            uncompressedSize: 1
        )

        #expect(throws: AnkiPackage.ImportError.collectionMissing) {
            _ = try AnkiPackage.extract(from: zip)
        }
    }

    @Test("Не-zip отклоняется как notAZip")
    func garbageRejected() {
        #expect(throws: AnkiPackage.ImportError.notAZip) {
            _ = try AnkiPackage.extract(from: Data("definitely not a zip".utf8))
        }
    }

    @Test("Пустое первое поле — карточка пропускается с предупреждением, не подменяется")
    func blankFirstFieldWarns() throws {
        let dbData = try makeAnkiDatabase(rows: [
            "\u{1F}orphan back",
            "Q\u{1F}A",
        ])
        let zip = makeStoredZip(entries: [("collection.anki21", dbData)])
        let result = try AnkiPackage.extract(from: zip)
        #expect(result.notes == [.init(front: "Q", back: "A", sourceFields: ["Q", "A"])])
        #expect(result.warnings == ["1 card skipped — its first field is empty"])
    }

    @Test("Медиа считаются по карточкам, где что-то вырезано")
    func mediaCounting() throws {
        let dbData = try makeAnkiDatabase(rows: [
            "hear[sound:a.mp3]\u{1F}word",
            "<img src=\"x.png\">picture\u{1F}back",
            "plain\u{1F}back",
        ])
        let zip = makeStoredZip(entries: [("collection.anki21", dbData)])
        let result = try AnkiPackage.extract(from: zip)
        #expect(result.notes.count == 3)
        #expect(result.mediaSkippedCount == 2)
    }

    @Test("Несколько колод в пакете распознаются для предупреждения о слиянии")
    func multiDeckCounting() throws {
        let dbData = try makeAnkiDatabase(rows: ["Q\u{1F}A"], cardDeckIDs: [1, 2, 2])
        let zip = makeStoredZip(entries: [("collection.anki21", dbData)])
        let result = try AnkiPackage.extract(from: zip)
        #expect(result.deckCount == 2)
    }

    @Test("Cloze-запись в пакете разворачивается в карточки по группам")
    func clozeThroughPackage() throws {
        let dbData = try makeAnkiDatabase(rows: ["{{c1::Paris}} is {{c2::big}}\u{1F}note"])
        let zip = makeStoredZip(entries: [("collection.anki21", dbData)])
        let result = try AnkiPackage.extract(from: zip)
        #expect(result.notes.count == 2)
        #expect(result.notes[0] == .init(front: "[...] is big", back: "Paris is big\nnote"))
        #expect(result.notes[1] == .init(front: "Paris is [...]", back: "Paris is big\nnote"))
    }

    @Test("Вложенный cloze в пакете: одна карта без маркеров + предупреждение")
    func nestedClozeThroughPackage() throws {
        let dbData = try makeAnkiDatabase(rows: ["{{c1::Canberra was founded in {{c2::1913}}}}\u{1F}"])
        let zip = makeStoredZip(entries: [("collection.anki21", dbData)])
        let result = try AnkiPackage.extract(from: zip)
        #expect(result.notes == [.init(front: "Canberra was founded in 1913", back: "")])
        #expect(result.warnings == ["A nested cloze note was imported as a single card"])
    }

    @Test("Чистка HTML: теги, сущности, медиа, переводы строк")
    func htmlCleanup() {
        #expect(AnkiPackage.cleanAnkiField("plain") == "plain")
        #expect(AnkiPackage.cleanAnkiField("a<br>b<br/>c") == "a\nb\nc")
        #expect(AnkiPackage.cleanAnkiField("<div>one</div><div>two</div>") == "one\ntwo")
        #expect(AnkiPackage.cleanAnkiField("x&nbsp;&amp;&nbsp;y") == "x & y")
        #expect(AnkiPackage.cleanAnkiField("<img src=\"a.png\">word[sound:a.mp3]") == "word")
        #expect(AnkiPackage.cleanAnkiField("  <b>bold</b>  ") == "bold")
    }

    // MARK: Хелперы

    /// Настоящая SQLite-БД со схемой notes (и опционально cards), как в Anki.
    private func makeAnkiDatabase(rows: [String], cardDeckIDs: [Int] = []) throws -> Data {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("anki-fixture-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: url) }

        var db: OpaquePointer?
        #expect(sqlite3_open(url.path, &db) == SQLITE_OK)
        defer { sqlite3_close(db) }

        sqlite3_exec(db, "CREATE TABLE notes (id INTEGER PRIMARY KEY, flds TEXT NOT NULL)", nil, nil, nil)
        for (index, flds) in rows.enumerated() {
            var statement: OpaquePointer?
            sqlite3_prepare_v2(db, "INSERT INTO notes (id, flds) VALUES (?, ?)", -1, &statement, nil)
            sqlite3_bind_int64(statement, 1, Int64(index + 1))
            sqlite3_bind_text(statement, 2, flds, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
            sqlite3_step(statement)
            sqlite3_finalize(statement)
        }
        if !cardDeckIDs.isEmpty {
            sqlite3_exec(db, "CREATE TABLE cards (id INTEGER PRIMARY KEY, did INTEGER NOT NULL)", nil, nil, nil)
            for (index, did) in cardDeckIDs.enumerated() {
                var statement: OpaquePointer?
                sqlite3_prepare_v2(db, "INSERT INTO cards (id, did) VALUES (?, ?)", -1, &statement, nil)
                sqlite3_bind_int64(statement, 1, Int64(index + 1))
                sqlite3_bind_int64(statement, 2, Int64(did))
                sqlite3_step(statement)
                sqlite3_finalize(statement)
            }
        }
        sqlite3_close(db)
        db = nil
        return try Data(contentsOf: url)
    }

    /// ZIP: local headers + central directory + EOCD. `method` подставляется в
    /// заголовки как есть (0 = stored; другое — для теста незнакомого сжатия).
    private func makeStoredZip(
        entries: [(name: String, data: Data)],
        method: Int = 0,
        uncompressedSize: Int? = nil
    ) -> Data {
        var out = Data()
        var central = Data()
        var offsets: [Int] = []

        func le16(_ v: Int) -> Data { withUnsafeBytes(of: UInt16(v).littleEndian) { Data($0) } }
        func le32(_ v: Int) -> Data { withUnsafeBytes(of: UInt32(v).littleEndian) { Data($0) } }

        for (name, payload) in entries {
            offsets.append(out.count)
            let nameData = Data(name.utf8)
            out += le32(0x0403_4b50)          // local header signature
            out += le16(20) + le16(0) + le16(method)   // version, flags, method
            out += le16(0) + le16(0)          // time, date
            out += le32(0)                    // crc (ридер не проверяет)
            out += le32(payload.count) + le32(uncompressedSize ?? payload.count)
            out += le16(nameData.count) + le16(0)
            out += nameData
            out += payload
        }
        for (index, (name, payload)) in entries.enumerated() {
            let nameData = Data(name.utf8)
            central += le32(0x0201_4b50)      // central directory signature
            central += le16(20) + le16(20) + le16(0) + le16(method)  // versions, flags, method
            central += le16(0) + le16(0)      // time, date
            central += le32(0)                // crc
            central += le32(payload.count) + le32(uncompressedSize ?? payload.count)
            central += le16(nameData.count) + le16(0) + le16(0)  // name/extra/comment len
            central += le16(0) + le16(0)      // disk, internal attrs
            central += le32(0)                // external attrs
            central += le32(offsets[index])   // local header offset
            central += nameData
        }
        let centralOffset = out.count
        out += central
        out += le32(0x0605_4b50)              // EOCD signature
        out += le16(0) + le16(0)              // disk numbers
        out += le16(entries.count) + le16(entries.count)
        out += le32(central.count) + le32(centralOffset)
        out += le16(0)                        // comment length
        return out
    }
}

@Suite("Cloze conversion")
struct ClozeConversionTests {
    @Test("Одна группа с подсказкой: [hint] на front, ответ на back")
    func singleGroupWithHint() {
        let result = AnkiPackage.expandCloze(front: "{{c1::Paris::city}} is the capital", back: "")
        #expect(result == .cards([
            .init(front: "[city] is the capital", back: "Paris is the capital"),
        ]))
    }

    @Test("Без подсказки пропуск выглядит как [...]")
    func blankWithoutHint() {
        let result = AnkiPackage.expandCloze(front: "{{c1::Paris}} is nice", back: "")
        #expect(result == .cards([.init(front: "[...] is nice", back: "Paris is nice")]))
    }

    @Test("Несколько групп: по карте на группу, повтор группы прячется вместе")
    func multipleGroups() {
        let result = AnkiPackage.expandCloze(front: "{{c1::A}} + {{c2::B}} = {{c1::A}}", back: "")
        #expect(result == .cards([
            .init(front: "[...] + B = [...]", back: "A + B = A"),
            .init(front: "A + [...] = A", back: "A + B = A"),
        ]))
    }

    @Test("Back Extra дописывается после раскрытого ответа")
    func backExtraAppended() {
        let result = AnkiPackage.expandCloze(front: "{{c1::X}}", back: "extra")
        #expect(result == .cards([.init(front: "[...]", back: "X\nextra")]))
    }

    @Test("Битая разметка: маркеры снимаются, карта одна, без разворота")
    func malformedFallsBackToStripping() {
        let result = AnkiPackage.expandCloze(front: "{{c1::broken without close", back: "b")
        #expect(result == .stripped(.init(front: "broken without close", back: "b"), warning: nil))
    }

    @Test("Более 20 групп: схлопывается в одну карту с предупреждением")
    func capFallsBackWithWarning() {
        let front = (1...21).map { "{{c\($0)::w\($0)}}" }.joined(separator: " ")
        guard case .stripped(let note, let warning) = AnkiPackage.expandCloze(front: front, back: "") else {
            Issue.record("Ожидали .stripped при превышении капа")
            return
        }
        #expect(note.front == (1...21).map { "w\($0)" }.joined(separator: " "))
        #expect(warning?.contains("21") == true)
    }

    @Test("Вложенный cloze: разворот невозможен — маркеры сняты, warning для UI")
    func nestedClozeFallsBackToStripping() {
        let result = AnkiPackage.expandCloze(
            front: "{{c1::Canberra was founded in {{c2::1913}}}}",
            back: "note"
        )
        guard case .stripped(let note, let warning) = result else {
            Issue.record("Ожидали .stripped для вложенного cloze")
            return
        }
        #expect(note == .init(front: "Canberra was founded in 1913", back: "note"))
        #expect(warning == "A nested cloze note was imported as a single card")
    }

    @Test("Вложенный cloze внутри подсказки тоже не разворачивается")
    func nestedClozeInsideHint() {
        let result = AnkiPackage.expandCloze(front: "{{c1::A::see {{c2::B}}}}", back: "")
        guard case .stripped(let note, let warning) = result else {
            Issue.record("Ожидали .stripped для cloze, вложенного в подсказку")
            return
        }
        // Точный текст после снятия маркеров не фиксируем (путь и так с потерями),
        // но обрывков разметки на карте быть не должно.
        #expect(!note.front.contains("{{"))
        #expect(!note.front.contains("}}"))
        #expect(warning != nil)
    }

    @Test("Текст без разметки — не cloze")
    func plainTextIsNotCloze() {
        #expect(AnkiPackage.expandCloze(front: "plain text", back: "b") == .notCloze)
    }

    @Test("Легитимные скобки }} в тексте валидного cloze не съедаются")
    func legitimateBracesSurvive() {
        let result = AnkiPackage.expandCloze(front: "{{c1::code}} ends with }}", back: "")
        #expect(result == .cards([.init(front: "[...] ends with }}", back: "code ends with }}")]))
    }
}
