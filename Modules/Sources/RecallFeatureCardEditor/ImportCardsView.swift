import SwiftUI
import RecallCore
import RecallPersistence
import RecallImporters
import RecallDesignSystem
import RecallServices

/// Деталь импорта для текстовых источников (Paste / CSV). Источники — плагины
/// `CardImporter`, поэтому добавление Anki/Quizlet/PDF не трогает этот экран.
public struct ImportCardsView: View {
    let deck: Deck
    let source: ImportSource
    @Environment(\.modelContext) private var context
    @Environment(\.haptics) private var haptics
    @Environment(\.dismiss) private var dismiss

    @State private var text = ""
    @State private var separator: Separator
    @State private var reverse = false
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
        ImporterRegistry.shared.importer(for: source.importerID ?? .paste) ?? PasteImporter()
    }

    private var preview: ImportResult? {
        try? importer.parse(
            text: text,
            options: ImportOptions(fieldSeparator: separator.character, fieldKeys: fieldKeys)
        )
    }

    private var fieldKeys: [String] {
        let keys = deck.noteType.fields.map(\.key)
        return Array(keys.prefix(max(2, keys.count)))
    }

    private var placeholder: String {
        source == .csv
            ? "Front,Back\nКако да стигнем до…?,How do I get to…?"
            : "Front\(separator == .tab ? " ⇥ " : String(separator.character))Back, one card per line"
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.l) {
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text(source == .csv ? "Paste your .csv content" : "Paste your notes")
                        .font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
                    ZStack(alignment: .topLeading) {
                        if text.isEmpty {
                            Text(placeholder)
                                .font(.dsBody).foregroundStyle(Color.dsTextTertiary)
                                .padding(.horizontal, DS.Spacing.m + 4)
                                .padding(.vertical, DS.Spacing.m + 6)
                                .allowsHitTesting(false)
                        }
                        TextEditor(text: $text)
                            .font(.dsBody)
                            .foregroundStyle(Color.dsTextPrimary)
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 180)
                            .focused($editorFocused)
                            .padding(DS.Spacing.xs)
                    }
                    .recallCard(fill: .dsSurfaceElevated, cornerRadius: DS.Radius.control)
                }

                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text("Column separator")
                        .font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
                    Picker("Separator", selection: $separator) {
                        ForEach(Separator.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }

                if deck.noteType.supportsReverse {
                    Toggle(isOn: $reverse) {
                        Text("Reverse cards").font(.dsBody).foregroundStyle(Color.dsTextPrimary)
                    }
                    .tint(.dsAccent)
                }

                if let preview {
                    Label("\(preview.cards.count) cards detected", systemImage: "checkmark.circle")
                        .font(.dsCaption).foregroundStyle(Color.dsLearning)
                }
            }
            .padding(DS.Spacing.m)
        }
        .recallScreenBackground()
        .inlineNavTitle(source.title)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Import", action: runImport)
                    .disabled((preview?.cards.isEmpty ?? true))
            }
        }
    }

    private func runImport() {
        guard let result = preview, !result.cards.isEmpty else { return }
        let rows: [CardFieldValues] = result.cards.map { card in
            card.fieldValues.reduce(into: [:]) { $0[$1.key] = .text($1.value) }
        }
        do {
            try CardRepository(context: context).addCards(to: deck, rows: rows, reverse: reverse)
            haptics.notify(.success)
            dismiss()
        } catch {
            haptics.notify(.error)
        }
    }
}
