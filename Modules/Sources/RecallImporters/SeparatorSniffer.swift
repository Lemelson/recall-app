import Foundation

/// Автоопределение разделителя колонок для файлового импорта: сперва по
/// расширению (.tsv/.tab — всегда таб), затем по первой непустой строке.
/// nil — определить не удалось, выбор пользователя не трогаем.
public enum SeparatorSniffer {
    private static let tabExtensions: Set<String> = ["tsv", "tab"]
    /// Порядок кандидатов важен: при равенстве побеждает таб — запятые и
    /// точки с запятой часто встречаются внутри самого текста.
    private static let candidates: [Character] = ["\t", ",", ";"]

    public static func sniff(fileExtension: String?, text: String) -> Character? {
        if let ext = fileExtension?.lowercased(), tabExtensions.contains(ext) { return "\t" }

        guard let line = text.split(whereSeparator: \.isNewline)
            .first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty })
        else { return nil }

        var best: (separator: Character, count: Int)?
        for candidate in candidates {
            let count = line.count(where: { $0 == candidate })
            if count > 0, count > (best?.count ?? 0) { best = (candidate, count) }
        }
        return best?.separator
    }
}
