import Foundation
import SwiftData

/// Экспорт журнала повторений в CSV — локальный бэкап, обещанный в Terms.
/// Чистое построение строк отделено от выборки, чтобы формат тестировался без БД.
public enum ReviewLogCSV {
    public static let header = "timestamp,deck,card_id,rating,direction,state_before,interval_before_days,interval_after_days,response_ms"

    /// Полный CSV по всем логам контекста (отсортированы по времени).
    /// Имя колоды ищем по денормализованному deckID; удалённая колода → пустое поле.
    public static func export(context: ModelContext) throws -> String {
        let logs = try context.fetch(
            FetchDescriptor<ReviewLog>(sortBy: [SortDescriptor(\.timestamp)])
        )
        let decks = try context.fetch(FetchDescriptor<Deck>())
        let names = Dictionary(uniqueKeysWithValues: decks.map { ($0.id, $0.name) })
        var lines = [header]
        lines.reserveCapacity(logs.count + 1)
        for log in logs {
            lines.append(row(log, deckName: names[log.deckID]))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// Одна строка CSV. Интервалы храним в секундах — наружу отдаём дни,
    /// чтобы файл читался человеком и таблицами без пересчёта.
    public static func row(_ log: ReviewLog, deckName: String?) -> String {
        let days = 86_400.0
        return [
            log.timestamp.formatted(.iso8601),
            escape(deckName ?? ""),
            log.cardID.uuidString,
            log.ratingRaw,
            log.directionRaw,
            log.stateBeforeRaw,
            String(format: "%.2f", log.intervalBefore / days),
            String(format: "%.2f", log.intervalAfter / days),
            "\(log.responseTimeMs)",
        ].joined(separator: ",")
    }

    /// Экранирование по RFC 4180: кавычки удваиваются, поле с разделителями/
    /// переводами строк оборачивается в кавычки.
    public static func escape(_ field: String) -> String {
        guard field.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) else {
            return field
        }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
