import Foundation
import Compression
import SQLite3

/// Чтение экспорта Anki (`.apkg` / `.colpkg`, legacy-формат): ZIP-архив с базой
/// SQLite (`collection.anki2` / `collection.anki21`), где карточки лежат в `notes.flds`
/// (поля разделены U+001F). Первое поле — front (пустое → предупреждение, не подмена),
/// остальные — back; HTML и медиа вычищаются (с подсчётом), cloze-разметка
/// {{cN::…}} разворачивается в карты «пропуск/ответ».
///
/// Новый формат Anki 2.1.50+ (`collection.anki21b`, zstd) не поддерживается —
/// в самом Anki он выключается галкой «Support older Anki versions» при экспорте;
/// на это указывает отдельная ошибка.
public enum AnkiPackage {
    public struct ImportedNote: Equatable, Sendable {
        public let front: String
        public let back: String
        /// Original cleaned Anki fields in order. Kept separately from the
        /// front/back preview so importing into a multi-field Recall template
        /// does not silently collapse language metadata.
        public let sourceFields: [String]?

        public init(front: String, back: String, sourceFields: [String]? = nil) {
            self.front = front
            self.back = back
            self.sourceFields = sourceFields
        }

    }

    /// Итог разбора пакета: карточки плюс всё, о чём надо честно предупредить.
    public struct ExtractionResult: Equatable, Sendable {
        public let notes: [ImportedNote]
        /// Сколько карточек содержали вырезанные медиа ([sound:], <img>).
        public let mediaSkippedCount: Int
        /// Сколько колод в пакете — при >1 UI предупреждает о слиянии.
        public let deckCount: Int
        public let warnings: [String]
    }

    public enum ImportError: LocalizedError, Equatable {
        case notAZip
        case newFormatUnsupported
        case unsupportedCompression
        case collectionMissing
        case database(String)
        case empty

        public var errorDescription: String? {
            switch self {
            case .notAZip:
                return "This file doesn't look like an Anki export (.apkg)."
            case .newFormatUnsupported:
                return "This export uses Anki's new format. In Anki, re-export with “Support older Anki versions” enabled and try again."
            case .unsupportedCompression:
                return "This file is compressed in a way this importer can't read — usually Anki's new export format. In Anki, re-export with “Support older Anki versions” enabled."
            case .collectionMissing:
                return "No card collection found inside the file."
            case .database(let detail):
                return "Couldn't read the Anki database (\(detail))."
            case .empty:
                return "The deck contains no readable cards."
            }
        }
    }

    /// Достаёт карточки и предупреждения из данных `.apkg`.
    public static func extract(from data: Data) throws -> ExtractionResult {
        let archive = try ZipArchive(data: data)

        let collection: Data
        if let modern = try archive.file(named: "collection.anki21") {
            collection = modern
        } else if let legacy = try archive.file(named: "collection.anki2") {
            collection = legacy
        } else if archive.contains("collection.anki21b") {
            throw ImportError.newFormatUnsupported
        } else {
            throw ImportError.collectionMissing
        }

        let result = try readCollection(fromSQLite: collection)
        guard !result.notes.isEmpty else { throw ImportError.empty }
        return result
    }

    // MARK: SQLite

    private static func readCollection(fromSQLite data: Data) throws -> ExtractionResult {
        // SQLite открывает только файлы — пишем БД во временный файл.
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("anki-import-\(UUID().uuidString).sqlite")
        try data.write(to: url, options: .atomic)
        defer { try? FileManager.default.removeItem(at: url) }

        var db: OpaquePointer?
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            throw ImportError.database("can't open")
        }
        defer { sqlite3_close(db) }

        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT flds FROM notes", -1, &statement, nil) == SQLITE_OK else {
            let message = String(cString: sqlite3_errmsg(db))
            throw ImportError.database(message)
        }
        defer { sqlite3_finalize(statement) }

        var notes: [ImportedNote] = []
        var warnings: [String] = []
        var mediaSkipped = 0
        var blankFirstField = 0

        while sqlite3_step(statement) == SQLITE_ROW {
            guard let raw = sqlite3_column_text(statement, 0) else { continue }
            let rawFields = String(cString: raw).components(separatedBy: "\u{1F}")
            // Позиции полей сохраняем: первое поле — всегда лицо карточки.
            let fields = rawFields.map(cleanAnkiField)
            let front = fields.first ?? ""
            let back = fields.dropFirst().filter { !$0.isEmpty }.joined(separator: "\n")

            guard !front.isEmpty else {
                // Пустое первое поле — предупреждаем, а не продвигаем другое поле.
                if !back.isEmpty { blankFirstField += 1 }
                continue
            }
            if rawFields.contains(where: containsMedia) { mediaSkipped += 1 }

            switch expandCloze(front: front, back: back) {
            case .notCloze:
                notes.append(ImportedNote(front: front, back: back, sourceFields: fields))
            case .cards(let expanded):
                notes.append(contentsOf: expanded)
            case .stripped(let note, let warning):
                notes.append(note)
                if let warning { warnings.append(warning) }
            }
        }

        if blankFirstField > 0 {
            warnings.append(blankFirstField == 1
                ? "1 card skipped — its first field is empty"
                : "\(blankFirstField) cards skipped — their first field is empty")
        }
        return ExtractionResult(
            notes: notes,
            mediaSkippedCount: mediaSkipped,
            deckCount: readDeckCount(db: db),
            warnings: warnings
        )
    }

    /// Число колод считаем по карточкам (DISTINCT did): пустые колоды слияние
    /// не меняют. Любой сбой запроса — считаем, что колода одна.
    private static func readDeckCount(db: OpaquePointer?) -> Int {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT COUNT(DISTINCT did) FROM cards", -1, &statement, nil) == SQLITE_OK else {
            return 1
        }
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW else { return 1 }
        return max(1, Int(sqlite3_column_int64(statement, 0)))
    }

    private static func containsMedia(_ raw: String) -> Bool {
        raw.range(of: "[sound:", options: .caseInsensitive) != nil
            || raw.range(of: "<img", options: .caseInsensitive) != nil
    }

    // MARK: Cloze

    /// Больше стольких cloze-карт из одной записи не делаем — защищаемся от
    /// комбинаторного взрыва на битой разметке; запись схлопывается в одну карту.
    static let clozeCardCap = 20

    /// Anki-разметка {{cN::ответ}} или {{cN::ответ::подсказка}}; ответ может
    /// содержать переводы строк.
    private static let clozeRegex = try! NSRegularExpression(
        pattern: #"\{\{c(\d+)::(.*?)(?:::(.*?))?\}\}"#,
        options: [.dotMatchesLineSeparators]
    )

    enum ClozeExpansion: Equatable {
        case notCloze
        case cards([ImportedNote])
        /// Разметка снята без разворота (битая или капнутая); warning — для UI.
        case stripped(ImportedNote, warning: String?)
    }

    /// Разворачивает cloze-запись в пары «front с пропуском / back с ответом»:
    /// по одной карте на каждую группу cN. `back` (Back Extra) дописывается к ответу.
    static func expandCloze(front: String, back: String) -> ClozeExpansion {
        let matches = clozeMatches(in: front)
        guard !matches.isEmpty else {
            // Похоже на cloze, но ни одна группа не распарсилась — снимаем маркеры.
            guard front.contains("{{c") else { return .notCloze }
            return .stripped(ImportedNote(front: stripClozeArtifacts(front), back: back), warning: nil)
        }

        // Вложенный cloze ({{c2::…}} внутри {{c1::…}}): ленивый regex обрывает
        // совпадение по внутреннему «::», разворот раскрыл бы внутренние ответы
        // на front и оставил бы висячие «}}». Честнее снять маркеры и предупредить.
        if matches.contains(where: { $0.answer.contains("{{c") || $0.hint?.contains("{{c") == true }) {
            let note = ImportedNote(front: stripClozeArtifacts(front), back: back)
            return .stripped(note, warning: "A nested cloze note was imported as a single card")
        }

        let groups = Set(matches.map(\.group)).sorted()
        let revealed = renderCloze(front, matches: matches, blankGroup: nil)
        guard groups.count <= clozeCardCap else {
            let note = ImportedNote(front: revealed, back: back)
            return .stripped(note, warning: "A cloze note with \(groups.count) blanks was imported as a single card")
        }

        let fullBack = back.isEmpty ? revealed : revealed + "\n" + back
        let cards = groups.map { group in
            ImportedNote(front: renderCloze(front, matches: matches, blankGroup: group), back: fullBack)
        }
        return .cards(cards)
    }

    private struct ClozeMatch {
        let range: Range<String.Index>
        let group: Int
        let answer: String
        let hint: String?
    }

    private static func clozeMatches(in text: String) -> [ClozeMatch] {
        let ns = text as NSString
        return clozeRegex.matches(in: text, range: NSRange(location: 0, length: ns.length)).compactMap { match in
            guard let range = Range(match.range, in: text),
                  let group = Int(ns.substring(with: match.range(at: 1)))
            else { return nil }
            let answer = ns.substring(with: match.range(at: 2))
            let hint = match.range(at: 3).location == NSNotFound ? nil : ns.substring(with: match.range(at: 3))
            return ClozeMatch(range: range, group: group, answer: answer, hint: (hint?.isEmpty == false) ? hint : nil)
        }
    }

    /// `blankGroup` == nil — все ответы раскрыты (сторона back); иначе указанная
    /// группа становится пропуском «[подсказка]»/«[...]», остальные раскрываются.
    private static func renderCloze(_ text: String, matches: [ClozeMatch], blankGroup: Int?) -> String {
        var result = text
        for match in matches.reversed() {
            let replacement: String
            if match.group == blankGroup {
                replacement = "[\(match.hint ?? "...")]"
            } else {
                replacement = match.answer
            }
            result.replaceSubrange(match.range, with: replacement)
        }
        // Чистим только если остались обрывки битой разметки — иначе легитимные
        // «}}» в тексте карточки (код, математика) не трогаем.
        return result.contains("{{c") ? stripClozeArtifacts(result) : result
    }

    /// Добивает обрывки битой разметки ({{cN:: без закрытия и висячие }}).
    private static func stripClozeArtifacts(_ text: String) -> String {
        text
            .replacingOccurrences(of: #"\{\{c\d+::"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: "}}", with: "")
    }

    // MARK: Очистка HTML/медиа

    /// Anki хранит поля как HTML с медиа-ссылками; для текстовых карточек
    /// оставляем чистый текст с переводами строк.
    static func cleanAnkiField(_ raw: String) -> String {
        var text = raw
        // Медиа: [sound:file.mp3] и <img …>.
        text = text.replacingOccurrences(of: #"\[sound:[^\]]*\]"#, with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: #"<img[^>]*>"#, with: "", options: [.regularExpression, .caseInsensitive])
        // Переводы строк из блочных тегов.
        text = text.replacingOccurrences(of: #"<br\s*/?>"#, with: "\n", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(of: #"</div>\s*<div[^>]*>"#, with: "\n", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(of: #"</?(div|p|ul|ol|li)[^>]*>"#, with: "\n", options: [.regularExpression, .caseInsensitive])
        // Остальные теги — прочь.
        text = text.replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
        // Базовые HTML-сущности.
        let entities: [(String, String)] = [
            ("&nbsp;", " "), ("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"),
            ("&quot;", "\""), ("&#39;", "'"), ("&apos;", "'"),
        ]
        for (entity, value) in entities {
            text = text.replacingOccurrences(of: entity, with: value)
        }
        // Схлопываем лишние пустые строки и пробелы по краям.
        let lines = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        return lines.filter { !$0.isEmpty }.joined(separator: "\n")
    }
}

// MARK: - Минимальный ридер ZIP (central directory; методы stored и deflate)

/// Читает ZIP из памяти: EOCD → central directory → локальные записи.
/// Поддерживает методы 0 (stored) и 8 (deflate — сырой поток, decompression ZLIB).
/// Достаточно для `.apkg`; zip64 не поддержан (коллекции карточек < 4 ГБ).
struct ZipArchive {
    private struct Entry {
        let name: String
        let compressionMethod: UInt16
        let compressedSize: Int
        let uncompressedSize: Int
        let localHeaderOffset: Int
    }

    private let data: Data
    private var entries: [String: Entry] = [:]

    init(data: Data) throws {
        self.data = data
        guard let eocdOffset = Self.findEndOfCentralDirectory(in: data) else {
            throw AnkiPackage.ImportError.notAZip
        }
        let entryCount = Int(readUInt16(at: eocdOffset + 10))
        let centralDirOffset = Int(readUInt32(at: eocdOffset + 16))

        var cursor = centralDirOffset
        for _ in 0..<entryCount {
            guard cursor + 46 <= data.count, readUInt32(at: cursor) == 0x0201_4b50 else { break }
            let method = readUInt16(at: cursor + 10)
            let compressedSize = Int(readUInt32(at: cursor + 20))
            let uncompressedSize = Int(readUInt32(at: cursor + 24))
            let nameLength = Int(readUInt16(at: cursor + 28))
            let extraLength = Int(readUInt16(at: cursor + 30))
            let commentLength = Int(readUInt16(at: cursor + 32))
            let localOffset = Int(readUInt32(at: cursor + 42))
            // Длина имени берётся из файла — битый архив может увести её за буфер.
            guard cursor + 46 + nameLength <= data.count else { break }
            let nameData = data.subdata(in: (cursor + 46)..<(cursor + 46 + nameLength))
            if let name = String(data: nameData, encoding: .utf8) {
                entries[name] = Entry(
                    name: name,
                    compressionMethod: method,
                    compressedSize: compressedSize,
                    uncompressedSize: uncompressedSize,
                    localHeaderOffset: localOffset
                )
            }
            cursor += 46 + nameLength + extraLength + commentLength
        }
    }

    func contains(_ name: String) -> Bool { entries[name] != nil }

    /// Распакованное содержимое файла либо nil, если такого файла нет.
    func file(named name: String) throws -> Data? {
        guard let entry = entries[name] else { return nil }
        // Локальный заголовок: длины имени/extra могут отличаться от central directory.
        let header = entry.localHeaderOffset
        guard header + 30 <= data.count, readUInt32(at: header) == 0x0403_4b50 else {
            throw AnkiPackage.ImportError.notAZip
        }
        let nameLength = Int(readUInt16(at: header + 26))
        let extraLength = Int(readUInt16(at: header + 28))
        let start = header + 30 + nameLength + extraLength
        guard start + entry.compressedSize <= data.count else {
            throw AnkiPackage.ImportError.notAZip
        }
        let payload = data.subdata(in: start..<(start + entry.compressedSize))

        switch entry.compressionMethod {
        case 0:   // stored
            return payload
        case 8:   // deflate (raw) — алгоритм ZLIB в Compression это сырой deflate
            return inflate(payload, expectedSize: entry.uncompressedSize)
        default:
            // Метод 93 (zstd) и прочие — новый формат Anki либо экзотический архиватор.
            throw AnkiPackage.ImportError.unsupportedCompression
        }
    }

    private func inflate(_ payload: Data, expectedSize: Int) -> Data? {
        guard expectedSize > 0 else { return Data() }
        guard !payload.isEmpty else { return nil }
        var output = Data(count: expectedSize)
        let written = output.withUnsafeMutableBytes { outBuffer in
            payload.withUnsafeBytes { inBuffer in
                guard let outputBase = outBuffer.bindMemory(to: UInt8.self).baseAddress,
                      let inputBase = inBuffer.bindMemory(to: UInt8.self).baseAddress else {
                    return 0
                }
                return compression_decode_buffer(
                    outputBase, expectedSize,
                    inputBase, payload.count,
                    nil, COMPRESSION_ZLIB
                )
            }
        }
        guard written == expectedSize else { return nil }
        return output
    }

    /// EOCD (0x06054b50) ищется с конца — перед ним может быть комментарий архива.
    private static func findEndOfCentralDirectory(in data: Data) -> Int? {
        let minEOCD = 22
        guard data.count >= minEOCD else { return nil }
        let searchStart = max(0, data.count - minEOCD - 65_535)
        var offset = data.count - minEOCD
        while offset >= searchStart {
            if data[offset] == 0x50, data[offset + 1] == 0x4b,
               data[offset + 2] == 0x05, data[offset + 3] == 0x06 {
                return offset
            }
            offset -= 1
        }
        return nil
    }

    private func readUInt16(at offset: Int) -> UInt16 {
        UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
    }

    private func readUInt32(at offset: Int) -> UInt32 {
        UInt32(data[offset])
            | (UInt32(data[offset + 1]) << 8)
            | (UInt32(data[offset + 2]) << 16)
            | (UInt32(data[offset + 3]) << 24)
    }
}
