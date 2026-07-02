import SwiftUI
import RecallCore
import RecallPersistence
import RecallImporters
import RecallDesignSystem
import RecallServices

/// Экран «Import cards» — список источников импорта (как в референсе).
/// Платных/заблокированных источников нет: текстовые (Paste/CSV/Quizlet) работают сразу,
/// файловые (Anki/PDF) принимают файл, а разбор подключится следующим шагом.
public struct ImportSourcePickerView: View {
    let deck: Deck
    @Environment(\.dismiss) private var dismiss

    public init(deck: Deck) { self.deck = deck }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.m) {
                    Text("You can import cards from:")
                        .font(.dsBody)
                        .foregroundStyle(Color.dsTextPrimary)
                        .padding(.top, DS.Spacing.xs)

                    VStack(spacing: DS.Spacing.s) {
                        ForEach(ImportSource.allCases) { source in
                            NavigationLink {
                                destination(for: source)
                            } label: {
                                rowContent(source)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(DS.Spacing.m)
            }
            .recallScreenBackground()
            .inlineNavTitle("Import cards")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .tint(.dsTextSecondary)
                }
            }
        }
    }

    @ViewBuilder
    private func destination(for source: ImportSource) -> some View {
        switch source {
        case .paste, .csv, .quizlet:
            ImportCardsView(deck: deck, source: source)
        case .recall:
            RecallDeckImportView(deck: deck)
        case .anki:
            AnkiImportView(deck: deck)
        case .pdf:
            PDFImportView(deck: deck)
        }
    }

    private func rowContent(_ source: ImportSource) -> some View {
        HStack(spacing: DS.Spacing.m) {
            ImportSourceIcon(source: source)
            VStack(alignment: .leading, spacing: 3) {
                Text(source.title).font(.dsCardTitle).foregroundStyle(Color.dsTextPrimary)
                Text(source.subtitle).font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
            }
            Spacer(minLength: DS.Spacing.s)
            Image(systemName: "chevron.right")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.dsTextTertiary)
        }
        .recallCard(padding: DS.Spacing.m, fill: .dsSurface)
    }
}

/// Источник импорта для UI.
public enum ImportSource: String, CaseIterable, Identifiable {
    case pdf, csv, paste, anki, quizlet, recall

    public var id: String { rawValue }

    var title: String {
        switch self {
        case .pdf: return "PDF"
        case .csv: return "CSV (Docs, Excel, etc.)"
        case .paste: return "Paste notes"
        case .anki: return "Anki"
        case .quizlet: return "Quizlet"
        case .recall: return "Recall deck"
        }
    }

    var subtitle: String {
        switch self {
        case .pdf: return "Textbook, lecture slides in PDF"
        case .csv: return "Any .csv document"
        case .paste: return "Copy and paste any text"
        case .anki: return ".apkg and .colpkg file"
        case .quizlet: return "Cards from Quizlet"
        case .recall: return ".recalldeck file from another user"
        }
    }

    var systemImage: String {
        switch self {
        case .pdf: return "doc.fill"
        case .csv: return "tablecells.fill"
        case .paste: return "text.alignleft"
        case .anki: return "sparkles"
        case .quizlet: return "q.circle.fill"
        case .recall: return "arrow.down.doc.fill"
        }
    }

    var tint: Color {
        switch self {
        case .pdf: return Color(red: 0.90, green: 0.25, blue: 0.21)
        case .csv: return Color(red: 0.20, green: 0.66, blue: 0.40)
        case .paste: return Color(red: 0.40, green: 0.44, blue: 0.52)
        case .anki: return Color(red: 0.20, green: 0.52, blue: 0.96)
        case .quizlet: return Color(red: 0.29, green: 0.33, blue: 0.94)
        case .recall: return Color(red: 0.38, green: 0.62, blue: 1.0)
        }
    }

    /// Текстовый импортёр для разбора (Paste/Quizlet → построчно, CSV → CSV-парсер).
    var importerID: ImporterIdentifier {
        self == .csv ? .csv : .paste
    }
}

/// Иконка источника — квадрат со скруглением и тинтом (приближение к брендовым иконкам референса).
struct ImportSourceIcon: View {
    let source: ImportSource

    var body: some View {
        Image(systemName: source.systemImage)
            .font(.system(size: 20, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 44, height: 44)
            .background(source.tint, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
