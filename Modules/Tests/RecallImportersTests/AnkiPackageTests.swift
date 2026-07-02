import Testing
import Foundation
import SQLite3
@testable import RecallImporters

@Suite("Anki .apkg import")
struct AnkiPackageTests {
    @Test("Полный путь: zip → SQLite → карточки с чисткой HTML")
    func endToEnd() throws {
        let dbData = try makeAnkiDatabase(rows: [
            "What is the capital of France?\u{1F}Paris",
            "<div>2 + 2</div>\u{1F}<b>4</b><br>four[sound:four.mp3]",
            "front only no back",
            "\u{1F}",   // пустая запись — пропускается
        ])
        let zip = makeStoredZip(entries: [("collection.anki21", dbData)])

        let notes = try AnkiPackage.extractNotes(from: zip)
        #expect(notes.count == 3)
        #expect(notes[0] == .init(front: "What is the capital of France?", back: "Paris"))
        #expect(notes[1] == .init(front: "2 + 2", back: "4\nfour"))
        #expect(notes[2] == .init(front: "front only no back", back: ""))
    }

    @Test("Legacy-имя collection.anki2 тоже находится")
    func legacyCollectionName() throws {
        let dbData = try makeAnkiDatabase(rows: ["Q\u{1F}A"])
        let zip = makeStoredZip(entries: [("collection.anki2", dbData)])
        let notes = try AnkiPackage.extractNotes(from: zip)
        #expect(notes == [.init(front: "Q", back: "A")])
    }

    @Test("Новый zstd-формат даёт понятную ошибку с инструкцией")
    func newFormatDetected() throws {
        let zip = makeStoredZip(entries: [("collection.anki21b", Data([0x28, 0xB5, 0x2F, 0xFD]))])
        #expect(throws: AnkiPackage.ImportError.newFormatUnsupported) {
            _ = try AnkiPackage.extractNotes(from: zip)
        }
    }

    @Test("Не-zip отклоняется как notAZip")
    func garbageRejected() {
        #expect(throws: AnkiPackage.ImportError.notAZip) {
            _ = try AnkiPackage.extractNotes(from: Data("definitely not a zip".utf8))
        }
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

    /// Настоящая SQLite-БД со схемой notes, как в Anki.
    private func makeAnkiDatabase(rows: [String]) throws -> Data {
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
        sqlite3_close(db)
        db = nil
        return try Data(contentsOf: url)
    }

    /// ZIP c методом stored (без сжатия): local headers + central directory + EOCD.
    private func makeStoredZip(entries: [(name: String, data: Data)]) -> Data {
        var out = Data()
        var central = Data()
        var offsets: [Int] = []

        func le16(_ v: Int) -> Data { withUnsafeBytes(of: UInt16(v).littleEndian) { Data($0) } }
        func le32(_ v: Int) -> Data { withUnsafeBytes(of: UInt32(v).littleEndian) { Data($0) } }

        for (name, payload) in entries {
            offsets.append(out.count)
            let nameData = Data(name.utf8)
            out += le32(0x0403_4b50)          // local header signature
            out += le16(20) + le16(0) + le16(0)   // version, flags, method=stored
            out += le16(0) + le16(0)          // time, date
            out += le32(0)                    // crc (ридер не проверяет)
            out += le32(payload.count) + le32(payload.count)
            out += le16(nameData.count) + le16(0)
            out += nameData
            out += payload
        }
        for (index, (name, payload)) in entries.enumerated() {
            let nameData = Data(name.utf8)
            central += le32(0x0201_4b50)      // central directory signature
            central += le16(20) + le16(20) + le16(0) + le16(0)  // versions, flags, method
            central += le16(0) + le16(0)      // time, date
            central += le32(0)                // crc
            central += le32(payload.count) + le32(payload.count)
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
