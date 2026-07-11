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

public extension ImportResult {
    /// Сводка для UI: «3 rows skipped — missing back». Причина берётся из текста
    /// после « — »; при разных причинах остаётся только счётчик.
    var warningSummary: String? {
        guard !warnings.isEmpty else { return nil }
        let base = warnings.count == 1 ? "1 row skipped" : "\(warnings.count) rows skipped"
        let reasons = warnings.compactMap { warning in
            warning.range(of: " — ").map { String(warning[$0.upperBound...]) }
        }
        if reasons.count == warnings.count, let reason = Set(reasons).count == 1 ? reasons.first : nil {
            return "\(base) — \(reason)"
        }
        return base
    }
}

/// Параметры разбора. `fieldKeys` задаёт, в каком порядке колонки маппятся
/// на поля NoteType (напр. ["front", "back"]). Строки без значения в одном из
/// `requiredFieldKeys` пропускаются с предупреждением, а не создают пустышку.
public struct ImportOptions: Sendable, Equatable {
    public var fieldSeparator: Character
    public var rowSeparator: Character
    public var fieldKeys: [String]
    public var skipsHeaderRow: Bool
    public var requiredFieldKeys: [String]
    /// Имена полей для сообщений пользователю (key → displayName).
    public var fieldDisplayNames: [String: String]

    public init(
        fieldSeparator: Character = "\t",
        rowSeparator: Character = "\n",
        fieldKeys: [String] = ["front", "back"],
        skipsHeaderRow: Bool = false,
        requiredFieldKeys: [String] = [],
        fieldDisplayNames: [String: String] = [:]
    ) {
        self.fieldSeparator = fieldSeparator
        self.rowSeparator = rowSeparator
        self.fieldKeys = fieldKeys
        self.skipsHeaderRow = skipsHeaderRow
        self.requiredFieldKeys = requiredFieldKeys
        self.fieldDisplayNames = fieldDisplayNames
    }

    func displayName(for key: String) -> String { fieldDisplayNames[key] ?? key }

    /// Ключ первого незаполненного обязательного поля либо nil, если строка валидна.
    /// Пустота — с учётом переводов строк: кавычечная CSV-ячейка из одних «\n»
    /// должна считаться пустой, как в CardContent.isEmpty, иначе превью пропустит
    /// в сохранение строку, которую репозиторий потом отвергнет целым батчем.
    func missingRequiredKey(in values: [String: String]) -> String? {
        requiredFieldKeys.first {
            (values[$0] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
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
