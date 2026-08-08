import SwiftUI
import UniformTypeIdentifiers
import RecallCore
import RecallPersistence
import RecallImporters
import RecallDesignSystem
import RecallServices

/// Деталь импорта для текстовых источников (Paste / CSV / Quizlet).
/// CSV можно загрузить файлом; Quizlet — вставкой экспортированного текста.
/// Источники — плагины `CardImporter`, поэтому новый формат не трогает этот экран.
public struct ImportCardsView: View {
    let deck: Deck
    let source: ImportSource
    @Environment(\.modelContext) private var context
    @Environment(\.haptics) private var haptics
    @Environment(\.dismiss) private var dismiss

    @State private var text = ""
    @State private var separator: Separator
    @State private var reverse = false
    @State private var showingFileImporter = false
    /// Тоггл заголовка показываем только после загрузки файла: у вставки
    /// заголовочная строка — редкость, а лишний контрол путает.
    @State private var fileLoaded = false
    @State private var skipHeaderRow = false
    @State private var fileError: String?
    @State private var importError: String?
    @State private var importSummary: String?
    /// Кэш разбора: пересчитывается в onChange(text/separator), а не на каждый
    /// рендер — TextEditor дёргает body на каждый символ.
    @State private var preview: ImportResult?
    @FocusState private var editorFocused: Bool

    public init(deck: Deck, source: ImportSource = .paste) {
        self.deck = deck
        self.source = source
        _separator = State(initialValue: source == .csv ? .comma : .tab)
    }

    enum Separator: String, CaseIterable, Identifiable {
        case tab, comma, semicolon
        var id: String { rawValue }
        var title: String {
            switch self {
            case .tab: return "Tab"
            case .comma: return "Comma"
            case .semicolon: return "Semicolon"
            }
        }
        var character: Character {
            switch self {
            case .tab: return "\t"
            case .comma: return ","
            case .semicolon: return ";"
            }
        }
    }

    private var importer: any CardImporter {
        ImporterRegistry.shared.importer(for: source.importerID) ?? PasteImporter()
    }

    private var fieldKeys: [String] {
        let keys = deck.noteType.fields.map(\.key)
        return Array(keys.prefix(max(2, keys.count)))
    }

    private var instructions: String? {
        switch source {
        case .quizlet:
            return "In Quizlet open a set → ··· → Export. Keep “Tab” between term and definition and “New line” between cards, copy, then paste below."
        case .csv:
            let fieldOrder = deck.noteType.fields.map(\.displayName).joined(separator: ", ")
            return "Columns follow this deck template’s field order: \(fieldOrder)."
        default:
            return nil
        }
    }

    private var parseOptions: ImportOptions {
        let fields = deck.noteType.fields
        return ImportOptions(
            fieldSeparator: separator.character,
            fieldKeys: fieldKeys,
            skipsHeaderRow: skipHeaderRow,
            requiredFieldKeys: fields.filter(\.isRequired).map(\.key),
            fieldDisplayNames: Dictionary(uniqueKeysWithValues: fields.map { ($0.key, $0.displayName) })
        )
    }

    private func reparse() {
        importError = nil   // правка ввода делает старую ошибку сохранения неактуальной
        do {
            preview = try importer.parse(text: text, options: parseOptions)
        } catch {
            preview = nil
            // Пустой редактор — нормальное состояние, не ругаемся; но непустой
            // текст без единой карточки обязан объяснить, почему Import неактивен.
            if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                importError = Self.parseFailureMessage(for: error)
            }
        }
    }

    private static func parseFailureMessage(for error: Error) -> String {
        switch error {
        case ImportError.noUsableRows:
            return "No cards found in this text — check the column separator."
        case ImportError.empty:
            return "There's nothing to import — the text is empty."
        default:
            return "Couldn't parse this text."
        }
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.l) {
                if let hint = instructions {
                    Label(hint, systemImage: "info.circle")
                        .font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
                        .padding(DS.Spacing.s)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.dsSurfaceElevated, in: RoundedRectangle(cornerRadius: DS.Radius.small, style: .continuous))
                }

                if source == .csv { filePicker }

                editorBlock
                separatorBlock

                if fileLoaded {
                    Toggle(isOn: $skipHeaderRow) {
                        Text("First row is a header").font(.dsBody).foregroundStyle(Color.dsTextPrimary)
                    }
                    .tint(.dsAccent)
                }

                if deck.noteType.supportsReverse {
                    Toggle(isOn: $reverse) {
                        Text("Reverse cards").font(.dsBody).foregroundStyle(Color.dsTextPrimary)
                    }
                    .tint(.dsAccent)
                }

                if let preview {
                    if !preview.cards.isEmpty {
                        Label("\(preview.cards.count) cards detected", systemImage: "checkmark.circle")
                            .font(.dsCaption).foregroundStyle(Color.dsLearning)
                    }
                    if let summary = preview.warningSummary {
                        Label(summary, systemImage: "exclamationmark.triangle")
                            .font(.dsCaption).foregroundStyle(.orange)
                    }
                }
                if let fileError {
                    Label(fileError, systemImage: "exclamationmark.triangle")
                        .font(.dsCaption).foregroundStyle(.orange)
                }
                if let importError {
                    Label(importError, systemImage: "xmark.octagon")
                        .font(.dsCaption).foregroundStyle(.red)
                }
            }
            .padding(DS.Spacing.m)
        }
        .recallScreenBackground()
        .inlineNavTitle(source.title)
        .alert("Import complete", isPresented: importSummaryBinding) {
            Button("Done", action: dismiss.callAsFunction)
        } message: {
            Text(importSummary ?? "")
        }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Import", action: runImport)
                    .disabled((preview?.cards.isEmpty ?? true))
            }
        }
        .fileImporter(isPresented: $showingFileImporter,
                      allowedContentTypes: csvContentTypes,
                      onCompletion: handleFile)
        .onChange(of: text) { reparse() }
        .onChange(of: separator) { reparse() }
        .onChange(of: skipHeaderRow) { reparse() }
    }

    private var filePicker: some View {
        Button { showingFileImporter = true } label: {
            Label(text.isEmpty ? "Choose .csv file" : "Choose a different file", systemImage: "doc.badge.plus")
                .font(.system(size: 17, weight: .semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, DS.Spacing.m)
        }
        .buttonStyle(.glassProminent)
        .tint(.dsAccent)
    }

    private var editorBlock: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Text(source == .csv ? "…or paste the .csv content" : "Paste your notes")
                .font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
            ZStack(alignment: .topLeading) {
                if text.isEmpty {
                    Text(source.placeholder)
                        .font(.dsBody).foregroundStyle(Color.dsTextTertiary)
                        .padding(.horizontal, DS.Spacing.m + 4)
                        .padding(.vertical, DS.Spacing.m + 6)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $text)
                    .font(.dsBody)
                    .foregroundStyle(Color.dsTextPrimary)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 160)
                    .focused($editorFocused)
                    .padding(DS.Spacing.xs)
            }
            .recallCard(fill: .dsSurfaceElevated, cornerRadius: DS.Radius.control)
        }
    }

    private var separatorBlock: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Text("Column separator")
                .font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
            Picker("Separator", selection: $separator) {
                ForEach(Separator.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
        }
    }

    private var csvContentTypes: [UTType] {
        [.commaSeparatedText, .tabSeparatedText, .plainText, .text].compactMap { $0 }
    }

    private func handleFile(_ result: Result<URL, Error>) {
        fileError = nil
        switch result {
        case .success(let url):
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            if let content = Self.readText(at: url) {
                // Пустой/пробельный файл — честная ошибка вместо тихого нуля карточек.
                guard !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    fileError = "The file is empty — there's nothing to import."
                    return
                }
                text = content
                // Автоопределение разделителя (расширение + первая строка);
                // сегмент-контрол остаётся ручным переопределением.
                if let sniffed = SeparatorSniffer.sniff(fileExtension: url.pathExtension, text: content),
                   let match = Separator.allCases.first(where: { $0.character == sniffed }) {
                    separator = match
                }
                // Автодогадка про заголовок; тоггл остаётся ручным переопределением.
                skipHeaderRow = looksLikeHeader(firstLineOf: content, separator: separator.character)
                fileLoaded = true
                haptics.selection()
            } else {
                fileError = "Couldn't read the file. Try pasting its content instead."
            }
        case .failure:
            fileError = "Couldn't open the file."
        }
    }

    /// Эвристика заголовка: все непустые ячейки первой строки совпадают
    /// с ключами/именами полей типа заметки либо с классикой ("front", "term"…).
    /// Консервативно: одна незнакомая ячейка — и строка считается данными.
    private func looksLikeHeader(firstLineOf content: String, separator: Character) -> Bool {
        guard let line = content.split(whereSeparator: \.isNewline)
            .first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty })
        else { return false }

        var known: Set<String> = ["front", "back", "term", "definition", "question", "answer"]
        for field in deck.noteType.fields {
            known.insert(field.key.lowercased())
            known.insert(field.displayName.lowercased())
        }
        let cells = line.split(separator: separator, omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " \t\"")).lowercased() }
            .filter { !$0.isEmpty }
        return !cells.isEmpty && cells.allSatisfy(known.contains)
    }

    /// Excel/Numbers часто отдают CSV не в UTF-8. Пробуем автоопределение,
    /// затем распространённые кодировки, прежде чем сдаться.
    private static func readText(at url: URL) -> String? {
        var usedEncoding: String.Encoding = .utf8
        if let auto = try? String(contentsOf: url, usedEncoding: &usedEncoding) { return auto }
        for encoding in [String.Encoding.utf8, .utf16, .windowsCP1252, .isoLatin1] {
            if let text = try? String(contentsOf: url, encoding: encoding) { return text }
        }
        return nil
    }

    private func runImport() {
        // Переиспользуем кэшированный разбор — текст не парсится заново.
        guard let result = preview, !result.cards.isEmpty else { return }
        importError = nil
        let rows: [CardFieldValues] = result.cards.map { card in
            card.fieldValues.reduce(into: [:]) { $0[$1.key] = .text($1.value) }
        }
        do {
            let added = try CardRepository(context: context).addCards(
                to: deck,
                rows: rows,
                reverse: reverse
            )
            let duplicates = rows.count - added
            if added == 0 {
                importError = "All \(rows.count) cards already exist in this deck."
                haptics.notify(.warning)
                return
            }
            haptics.notify(.success)
            importSummary = duplicates == 0
                ? "Added \(added) cards to “\(deck.name)”."
                : "Added \(added) cards to “\(deck.name)”. Skipped \(duplicates) exact duplicates."
        } catch {
            importError = (error as? LocalizedError)?.errorDescription
                ?? "Couldn't import the cards. Please try again."
            haptics.notify(.error)
        }
    }

    private var importSummaryBinding: Binding<Bool> {
        Binding(
            get: { importSummary != nil },
            set: { if !$0 { importSummary = nil } }
        )
    }
}

private extension ImportSource {
    var placeholder: String {
        switch self {
        case .csv:
            return "Front,Back\nКако да стигнем до…?,How do I get to…?"
        case .quizlet:
            return "term⇥definition, one card per line"
        default:
            return "Front⇥Back, one card per line"
        }
    }
}
