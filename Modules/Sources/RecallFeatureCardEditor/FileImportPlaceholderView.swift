import SwiftUI
import UniformTypeIdentifiers
import RecallPersistence
import RecallDesignSystem
import RecallServices

/// Файловый импорт для форматов, разбор которых ещё дорабатывается (Anki .apkg/.colpkg, PDF).
/// Файл уже можно выбрать — приложение его принимает; превращение в карточки
/// (распаковка Anki-пакета / извлечение текста из PDF, опц. через ИИ) подключим следующим шагом.
struct FileImportPlaceholderView: View {
    let deck: Deck
    let source: ImportSource
    @Environment(\.haptics) private var haptics

    @State private var showingFileImporter = false
    @State private var pickedFile: String?

    var body: some View {
        ScrollView {
            VStack(spacing: DS.Spacing.l) {
                ImportSourceIcon(source: source)
                    .scaleEffect(1.5)
                    .padding(.top, DS.Spacing.l)

                Text("\(source.title) import")
                    .font(.dsSectionTitle).foregroundStyle(Color.dsTextPrimary)

                Text(explanation)
                    .font(.dsBody).foregroundStyle(Color.dsTextSecondary)
                    .multilineTextAlignment(.center)

                Button { showingFileImporter = true } label: {
                    Label("Choose file", systemImage: "doc.badge.plus")
                        .font(.system(size: 17, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, DS.Spacing.m)
                }
                .buttonStyle(.glassProminent)
                .tint(.dsAccent)

                if let pickedFile {
                    VStack(spacing: DS.Spacing.xs) {
                        Label(pickedFile, systemImage: "checkmark.circle")
                            .font(.dsCaption).foregroundStyle(Color.dsLearning)
                        Text("Received. \(source.title) parsing is being finished and will turn this file into cards in an upcoming update.")
                            .font(.dsCaption).foregroundStyle(Color.dsTextTertiary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, DS.Spacing.s)
                }
            }
            .padding(DS.Spacing.l)
        }
        .recallScreenBackground()
        .inlineNavTitle(source.title)
        .fileImporter(isPresented: $showingFileImporter,
                      allowedContentTypes: allowedTypes,
                      onCompletion: handle)
    }

    private var explanation: String {
        switch source {
        case .anki:
            return "Pick an Anki .apkg or .colpkg export. We’ll unpack the deck and its cards."
        case .pdf:
            return "Pick a PDF textbook or slides. We’ll extract the text so it can be turned into cards."
        default:
            return ""
        }
    }

    private var allowedTypes: [UTType] {
        switch source {
        case .anki:
            return [UTType(filenameExtension: "apkg"), UTType(filenameExtension: "colpkg"), .zip].compactMap { $0 }
        case .pdf:
            return [.pdf]
        default:
            return [.data]
        }
    }

    private func handle(_ result: Result<URL, Error>) {
        if case .success(let url) = result {
            pickedFile = url.lastPathComponent
            haptics.notify(.success)
        }
    }
}
