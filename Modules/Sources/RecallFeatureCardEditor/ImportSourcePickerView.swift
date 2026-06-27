import SwiftUI
import RecallCore
import RecallPersistence
import RecallImporters
import RecallDesignSystem
import RecallServices

/// Экран «Import cards» — список источников импорта (как в референсе).
/// Источники описаны декларативно; доступность определяется наличием плагина в
/// `ImporterRegistry`, поэтому добавление Anki/Quizlet/PDF не трогает этот экран —
/// достаточно зарегистрировать импортёр.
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
                            sourceRow(source)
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
    private func sourceRow(_ source: ImportSource) -> some View {
        if source.isAvailable {
            NavigationLink {
                ImportCardsView(deck: deck, source: source)
            } label: {
                rowContent(source)
            }
            .buttonStyle(.plain)
        } else {
            NavigationLink {
                ComingSoonView(source: source)
            } label: {
                rowContent(source)
            }
            .buttonStyle(.plain)
        }
    }

    private func rowContent(_ source: ImportSource) -> some View {
        HStack(spacing: DS.Spacing.m) {
            ImportSourceIcon(source: source)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(source.title).font(.dsCardTitle).foregroundStyle(Color.dsTextPrimary)
                    if !source.isAvailable {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color.dsTextTertiary)
                    }
                }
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

/// Источник импорта для UI. Доступность завязана на наличие плагина в реестре.
public enum ImportSource: String, CaseIterable, Identifiable {
    case pdf, csv, paste, anki, quizlet

    public var id: String { rawValue }

    var title: String {
        switch self {
        case .pdf: return "PDF"
        case .csv: return "CSV (Docs, Excel, etc.)"
        case .paste: return "Paste notes"
        case .anki: return "Anki"
        case .quizlet: return "Quizlet"
        }
    }

    var subtitle: String {
        switch self {
        case .pdf: return "Textbook, lecture slides in PDF"
        case .csv: return "Any .csv document"
        case .paste: return "Copy and paste any text"
        case .anki: return ".apkg and .colpkg file"
        case .quizlet: return "Cards from Quizlet"
        }
    }

    var systemImage: String {
        switch self {
        case .pdf: return "doc.fill"
        case .csv: return "tablecells.fill"
        case .paste: return "text.alignleft"
        case .anki: return "sparkles"
        case .quizlet: return "q.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .pdf: return Color(red: 0.90, green: 0.25, blue: 0.21)
        case .csv: return Color(red: 0.20, green: 0.66, blue: 0.40)
        case .paste: return Color(red: 0.40, green: 0.44, blue: 0.52)
        case .anki: return Color(red: 0.20, green: 0.52, blue: 0.96)
        case .quizlet: return Color(red: 0.29, green: 0.33, blue: 0.94)
        }
    }

    /// Соответствующий импортёр (если есть). Paste и CSV — текстовые, через `PasteImporter`/`CSVImporter`.
    var importerID: ImporterIdentifier? {
        switch self {
        case .pdf: return nil
        case .csv: return .csv
        case .paste: return .paste
        case .anki: return .anki
        case .quizlet: return .quizlet
        }
    }

    var isAvailable: Bool {
        guard let importerID else { return false }
        return ImporterRegistry.shared.importer(for: importerID) != nil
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

/// Заглушка для источников фазы 2–3 (премиум).
struct ComingSoonView: View {
    let source: ImportSource

    var body: some View {
        VStack(spacing: DS.Spacing.m) {
            ImportSourceIcon(source: source)
                .scaleEffect(1.4)
                .padding(.bottom, DS.Spacing.s)
            Text("\(source.title) import")
                .font(.dsSectionTitle).foregroundStyle(Color.dsTextPrimary)
            Text("This import source is coming in a future update.\nFor now, use Paste notes or CSV.")
                .font(.dsBody).foregroundStyle(Color.dsTextSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(DS.Spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .recallScreenBackground()
        .inlineNavTitle(source.title)
    }
}
