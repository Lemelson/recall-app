import Foundation
#if canImport(UniformTypeIdentifiers)
import UniformTypeIdentifiers
#endif
#if canImport(CoreTransferable)
import CoreTransferable
#endif

/// Переносимое представление карточки. Только данные полей — прогресс изучения
/// намеренно не экспортируется (получатель начинает колоду с нуля).
public struct SharedCard: Codable, Sendable, Equatable {
    /// Ключ поля шаблона → текст (`FieldDefinition.key`, напр. "front"/"back").
    public var fields: [String: String]
    public var tags: [String]

    public init(fields: [String: String], tags: [String] = []) {
        self.fields = fields
        self.tags = tags
    }

    public init(front: String, back: String) {
        self.init(fields: ["front": front, "back": back])
    }
}

/// Переносимое представление колоды — содержимое файла `.recalldeck` и payload
/// серверного шаринга. Версионируется, чтобы старые приложения могли внятно
/// отказаться от новых форматов, а новые — читать старые.
public struct SharedDeck: Codable, Sendable, Equatable {
    public static let currentFormatVersion = 1

    public var formatVersion: Int
    public var name: String
    public var summary: String?
    public var noteTypeID: String
    public var schedulerType: String
    public var cards: [SharedCard]
    public var exportedAt: Date

    public init(
        formatVersion: Int = SharedDeck.currentFormatVersion,
        name: String,
        summary: String? = nil,
        noteTypeID: String = "basic",
        schedulerType: String = "sm2",
        cards: [SharedCard],
        exportedAt: Date = .now
    ) {
        self.formatVersion = formatVersion
        self.name = name
        self.summary = summary
        self.noteTypeID = noteTypeID
        self.schedulerType = schedulerType
        self.cards = cards
        self.exportedAt = exportedAt
    }
}

/// Кодек файла `.recalldeck` (человекочитаемый JSON).
public enum RecallDeckFile {
    public static let fileExtension = "recalldeck"

    public enum FileError: LocalizedError {
        case unsupportedVersion(Int)
        case corrupted(String)

        public var errorDescription: String? {
            switch self {
            case .unsupportedVersion(let v):
                return "This deck was exported by a newer version of Recall (format \(v)). Update the app to import it."
            case .corrupted(let detail):
                return "The file doesn't look like a Recall deck (\(detail))."
            }
        }
    }

    public static func encode(_ deck: SharedDeck) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(deck)
    }

    public static func decode(_ data: Data) throws -> SharedDeck {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let deck: SharedDeck
        do {
            deck = try decoder.decode(SharedDeck.self, from: data)
        } catch {
            throw FileError.corrupted(error.localizedDescription)
        }
        guard deck.formatVersion <= SharedDeck.currentFormatVersion else {
            throw FileError.unsupportedVersion(deck.formatVersion)
        }
        return deck
    }

    /// Имя файла для экспорта: безопасное для FS, с расширением.
    public static func fileName(for deck: SharedDeck) -> String {
        let unsafe = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        let base = deck.name
            .components(separatedBy: unsafe).joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return "\(base.isEmpty ? "Deck" : base).\(fileExtension)"
    }
}

#if canImport(UniformTypeIdentifiers)
public extension UTType {
    /// Тип файла колоды. Объявлен в Info.plist приложения (UTExportedTypeDeclarations).
    static let recallDeck = UTType(exportedAs: "com.recall.app.deck", conformingTo: .json)
}
#endif

#if canImport(CoreTransferable)
/// Обёртка для ShareLink: система запрашивает файл лениво, в момент шаринга.
public struct SharedDeckFile: Transferable, Sendable {
    public let deck: SharedDeck

    public init(deck: SharedDeck) { self.deck = deck }

    public static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .recallDeck) { wrapper in
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent(RecallDeckFile.fileName(for: wrapper.deck))
            try RecallDeckFile.encode(wrapper.deck).write(to: url, options: .atomic)
            return SentTransferredFile(url)
        }
    }
}
#endif
