import Foundation
import Compression
import SQLite3

/// Чтение экспорта Anki (`.apkg` / `.colpkg`, legacy-формат): ZIP-архив с базой
/// SQLite (`collection.anki2` / `collection.anki21`), где карточки лежат в `notes.flds`
/// (поля разделены U+001F). Первые два непустых поля становятся front/back,
/// HTML и медиа-ссылки вычищаются.
///
/// Новый формат Anki 2.1.50+ (`collection.anki21b`, zstd) не поддерживается —
/// в самом Anki он выключается галкой «Support older Anki versions» при экспорте;
/// на это указывает отдельная ошибка.
public enum AnkiPackage {
    public struct ImportedNote: Equatable, Sendable {
        public let front: String
        public let back: String
    }

    public enum ImportError: LocalizedError, Equatable {
        case notAZip
        case newFormatUnsupported
        case collectionMissing
        case database(String)
        case empty

        public var errorDescription: String? {
            switch self {
            case .notAZip:
                return "This file doesn't look like an Anki export (.apkg)."
            case .newFormatUnsupported:
                return "This export uses Anki's new format. In Anki, re-export with “Support older Anki versions” enabled and try again."
            case .collectionMissing:
                return "No card collection found inside the file."
            case .database(let detail):
                return "Couldn't read the Anki database (\(detail))."
            case .empty:
                return "The deck contains no readable cards."
            }
        }
    }

    /// Достаёт карточки из данных `.apkg`.
    public static func extractNotes(from data: Data) throws -> [ImportedNote] {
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

        let notes = try readNotes(fromSQLite: collection)
        guard !notes.isEmpty else { throw ImportError.empty }
        return notes
    }

    // MARK: SQLite

    private static func readNotes(fromSQLite data: Data) throws -> [ImportedNote] {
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
        while sqlite3_step(statement) == SQLITE_ROW {
            guard let raw = sqlite3_column_text(statement, 0) else { continue }
            let fields = String(cString: raw)
                .components(separatedBy: "\u{1F}")
                .map(cleanAnkiField)
                .filter { !$0.isEmpty }
            guard let front = fields.first, !front.isEmpty else { continue }
            let back = fields.dropFirst().joined(separator: "\n")
            notes.append(ImportedNote(front: front, back: back))
        }
        return notes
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
            throw AnkiPackage.ImportError.newFormatUnsupported
        }
    }

    private func inflate(_ payload: Data, expectedSize: Int) -> Data? {
        guard expectedSize > 0 else { return Data() }
        var output = Data(count: expectedSize)
        let written = output.withUnsafeMutableBytes { outBuffer in
            payload.withUnsafeBytes { inBuffer in
                compression_decode_buffer(
                    outBuffer.bindMemory(to: UInt8.self).baseAddress!, expectedSize,
                    inBuffer.bindMemory(to: UInt8.self).baseAddress!, payload.count,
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
