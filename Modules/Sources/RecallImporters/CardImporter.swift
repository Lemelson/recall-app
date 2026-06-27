import Foundation
import RecallCore

/// Типобезопасный id источника импорта.
public struct ImporterIdentifier: RawRepresentable, Hashable, Codable, Sendable, ExpressibleByStringLiteral {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ value: String) { self.rawValue = value }
    public init(stringLiteral value: String) { self.rawValue = value }
}

public extension ImporterIdentifier {
    static let paste: ImporterIdentifier = "paste"
    static let csv: ImporterIdentifier = "csv"
    static let anki: ImporterIdentifier = "anki"       // фаза 2-3
    static let quizlet: ImporterIdentifier = "quizlet" // фаза 2-3
}

/// Одна импортированная карточка: значения полей по ключам NoteType.
public struct ImportedCard: Sendable, Equatable {
    public var fieldValues: [String: String]
    public init(fieldValues: [String: String]) { self.fieldValues = fieldValues }
}

public struct ImportResult: Sendable, Equatable {
    public var cards: [ImportedCard]
    public var warnings: [String]
    public init(cards: [ImportedCard], warnings: [String] = []) {
        self.cards = cards
        self.warnings = warnings
    }
}

/// Параметры разбора. `fieldKeys` задаёт, в каком порядке колонки маппятся
/// на поля NoteType (напр. ["front", "back"]).
public struct ImportOptions: Sendable, Equatable {
    public var fieldSeparator: Character
    public var rowSeparator: Character
    public var fieldKeys: [String]
    public var skipsHeaderRow: Bool

    public init(
        fieldSeparator: Character = "\t",
        rowSeparator: Character = "\n",
        fieldKeys: [String] = ["front", "back"],
        skipsHeaderRow: Bool = false
    ) {
        self.fieldSeparator = fieldSeparator
        self.rowSeparator = rowSeparator
        self.fieldKeys = fieldKeys
        self.skipsHeaderRow = skipsHeaderRow
    }
}

public enum ImportError: Error, Equatable, Sendable {
    case empty
    case noUsableRows
}

/// Контракт источника импорта. Новый формат = новый файл-плагин + регистрация.
public protocol CardImporter: Sendable {
    var identifier: ImporterIdentifier { get }
    var displayName: String { get }
    /// Поддерживаемые расширения файлов (пусто для вставки текста).
    var fileExtensions: [String] { get }

    func parse(text: String, options: ImportOptions) throws -> ImportResult
}
