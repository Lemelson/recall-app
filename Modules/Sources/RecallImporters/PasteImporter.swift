import Foundation
import RecallCore

/// Импорт из вставленного текста: каждая строка — карточка, поля разделены
/// табом/запятой/точкой с запятой. Лишние колонки склеиваются в последнее поле.
public struct PasteImporter: CardImporter {
    public let identifier: ImporterIdentifier = .paste
    public let displayName = "Paste notes"
    public let fileExtensions: [String] = []

    public init() {}

    public func parse(text: String, options: ImportOptions) throws -> ImportResult {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ImportError.empty }

        var rows = trimmed.split(whereSeparator: { $0 == options.rowSeparator || $0.isNewline })
            .map(String.init)
        if options.skipsHeaderRow, !rows.isEmpty { rows.removeFirst() }

        var cards: [ImportedCard] = []
        var warnings: [String] = []
        let keys = options.fieldKeys.isEmpty ? ["front", "back"] : options.fieldKeys

        for (index, row) in rows.enumerated() {
            let line = row.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }

            var columns = line.split(separator: options.fieldSeparator, omittingEmptySubsequences: false).map {
                $0.trimmingCharacters(in: .whitespaces)
            }
            // Если разделитель не сработал — пробуем типовые альтернативы.
            if columns.count == 1, keys.count > 1 {
                for fallback: Character in ["\t", ",", ";"] where fallback != options.fieldSeparator {
                    let alt = line.split(separator: fallback).map { $0.trimmingCharacters(in: .whitespaces) }
                    if alt.count > 1 { columns = alt; break }
                }
            }

            guard columns.contains(where: { !$0.isEmpty }) else { continue }

            var values: [String: String] = [:]
            for (i, key) in keys.enumerated() {
                if i < keys.count - 1 {
                    values[key] = i < columns.count ? columns[i] : ""
                } else {
                    // последнее поле забирает остаток колонок
                    let rest = columns.count > i ? columns[i...].joined(separator: " ") : ""
                    values[key] = rest
                }
            }
            guard values.values.contains(where: { !$0.isEmpty }) else {
                warnings.append("Row \(index + 1) skipped — no data")
                continue
            }
            if let missing = options.missingRequiredKey(in: values) {
                warnings.append("Row \(index + 1) skipped — missing \(options.displayName(for: missing))")
                continue
            }
            cards.append(ImportedCard(fieldValues: values))
        }

        // Пустой результат без предупреждений — ошибка; с предупреждениями
        // возвращаем их, чтобы UI объяснил, почему карточек нет.
        guard !cards.isEmpty || !warnings.isEmpty else { throw ImportError.noUsableRows }
        return ImportResult(cards: cards, warnings: warnings)
    }
}
