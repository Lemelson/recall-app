import Foundation
import RecallCore

/// Импорт из CSV с поддержкой кавычек и экранирования ("..."), переносов строк
/// внутри ячеек и настраиваемого разделителя.
public struct CSVImporter: CardImporter {
    public let identifier: ImporterIdentifier = .csv
    public let displayName = "CSV (Docs / Excel)"
    public let fileExtensions = ["csv", "tsv", "txt"]

    public init() {}

    public func parse(text: String, options: ImportOptions) throws -> ImportResult {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ImportError.empty }

        var rows = parseRows(text, separator: options.fieldSeparator)
        if options.skipsHeaderRow, !rows.isEmpty { rows.removeFirst() }

        let keys = options.fieldKeys.isEmpty ? ["front", "back"] : options.fieldKeys
        var cards: [ImportedCard] = []
        var warnings: [String] = []

        for (index, columns) in rows.enumerated() {
            guard columns.contains(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) else { continue }
            var values: [String: String] = [:]
            for (i, key) in keys.enumerated() {
                values[key] = i < columns.count ? columns[i].trimmingCharacters(in: .whitespaces) : ""
            }
            if values.values.contains(where: { !$0.isEmpty }) {
                cards.append(ImportedCard(fieldValues: values))
            } else {
                warnings.append("Строка \(index + 1) пропущена: нет данных")
            }
        }

        guard !cards.isEmpty else { throw ImportError.noUsableRows }
        return ImportResult(cards: cards, warnings: warnings)
    }

    /// Минимальный RFC-4180-совместимый разбор: кавычки, "" как escape, переносы в ячейке.
    private func parseRows(_ text: String, separator: Character) -> [[String]] {
        var rows: [[String]] = []
        var current: [String] = []
        var field = ""
        var insideQuotes = false
        var iterator = text.makeIterator()
        var pending: Character? = nil

        func nextChar() -> Character? {
            if let p = pending { pending = nil; return p }
            return iterator.next()
        }

        while let char = nextChar() {
            if insideQuotes {
                if char == "\"" {
                    if let lookahead = iterator.next() {
                        if lookahead == "\"" { field.append("\"") }
                        else { insideQuotes = false; pending = lookahead }
                    } else {
                        insideQuotes = false
                    }
                } else {
                    field.append(char)
                }
            } else {
                switch char {
                case "\"":
                    insideQuotes = true
                case separator:
                    current.append(field); field = ""
                case "\n", "\r\n", "\r":
                    current.append(field); field = ""
                    rows.append(current); current = []
                default:
                    field.append(char)
                }
            }
        }
        if !field.isEmpty || !current.isEmpty {
            current.append(field)
            rows.append(current)
        }
        return rows.filter { !$0.isEmpty }
    }
}
