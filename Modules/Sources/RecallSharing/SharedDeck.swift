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
    /// nil/false keeps the legacy forward-only behavior; true creates two
    /// independently scheduled review directions on import.
    public var reverse: Bool?

    public init(fields: [String: String], tags: [String] = [], reverse: Bool? = nil) {
        self.fields = fields
        self.tags = tags
        self.reverse = reverse
    }

    public init(front: String, back: String, reverse: Bool? = nil) {
        self.init(fields: ["front": front, "back": back], reverse: reverse)
    }
}

/// Переносимое представление колоды — содержимое файла `.recalldeck` и payload
/// серверного шаринга. Версионируется, чтобы старые приложения могли внятно
/// отказаться от новых форматов, а новые — читать старые.
public struct SharedDeck: Codable, Sendable, Equatable {
    /// Version 2 adds bidirectional cards, daily limits, and template-aware
    /// language decks. Older apps must reject these files instead of silently
    /// flattening their fields into an unreadable Basic card.
    public static let currentFormatVersion = 2

    public var formatVersion: Int
    public var name: String
    public var summary: String?
    /// Автор колоды. Опционален и добавлен БЕЗ повышения formatVersion:
    /// старые читатели игнорируют неизвестный ключ, старые payload'ы без
    /// него декодируются в nil (проверено тестом).
    public var authorName: String?
    public var noteTypeID: String
    public var schedulerType: String
    /// Optional for backward compatibility with format-1 files.
    public var newCardsPerDayLimit: Int?
    public var reviewsPerDayLimit: Int?
    public var cards: [SharedCard]
    public var exportedAt: Date

    public init(
        formatVersion: Int = SharedDeck.currentFormatVersion,
        name: String,
        summary: String? = nil,
        authorName: String? = nil,
        noteTypeID: String = "basic",
        schedulerType: String = "sm2",
        newCardsPerDayLimit: Int? = nil,
        reviewsPerDayLimit: Int? = nil,
        cards: [SharedCard],
        exportedAt: Date = .now
    ) {
        self.formatVersion = formatVersion
        self.name = name
        self.summary = summary
        self.authorName = authorName
        self.noteTypeID = noteTypeID
        self.schedulerType = schedulerType
        self.newCardsPerDayLimit = newCardsPerDayLimit
        self.reviewsPerDayLimit = reviewsPerDayLimit
        self.cards = cards
        self.exportedAt = exportedAt
    }

    /// Версия формата, которую этот билд читать не умеет (nil — формат читаем).
    /// ЕДИНСТВЕННАЯ точка проверки версии: её зовут и файловый кодек,
    /// и серверный fetch — правило не может разъехаться между путями.
    public var unsupportedFormatVersion: Int? {
        formatVersion > Self.currentFormatVersion ? formatVersion : nil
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
        if let version = deck.unsupportedFormatVersion {
            throw FileError.unsupportedVersion(version)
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
