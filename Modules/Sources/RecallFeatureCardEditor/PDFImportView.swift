import SwiftUI
import UniformTypeIdentifiers
#if canImport(PDFKit)
import PDFKit
#endif
import RecallCore
import RecallPersistence
import RecallAI
import RecallDesignSystem
import RecallServices

/// Импорт из PDF: текст извлекается на устройстве (PDFKit) и передаётся
/// в ИИ-генератор карточек как исходный материал.
struct PDFImportView: View {
    let deck: Deck
    @Environment(\.haptics) private var haptics

    @State private var pickingFile = false
    @State private var extracted: String?
    @State private var fileName: String?
    @State private var pageCount = 0
    @State private var truncated = false
    @State private var creatingWithAI = false
    @State private var errorMessage: String?

    /// Разумный предел исходного текста для промпта генерации.
    private let characterLimit = 24_000

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.m) {
                Text("Pick a PDF — a textbook chapter, lecture slides, notes. The text is extracted on device, then the AI turns it into cards.")
                    .font(.dsBody)
                    .foregroundStyle(Color.dsTextSecondary)

                PrimaryActionButton("Choose PDF", systemImage: "folder.fill") {
                    pickingFile = true
                }

                if let extracted {
                    VStack(alignment: .leading, spacing: DS.Spacing.s) {
                        if let fileName {
                            Text(fileName).font(.dsCardTitle).foregroundStyle(Color.dsTextPrimary)
                        }
                        Text("\(pageCount) pages · \(extracted.count) characters\(truncated ? " (long document, trimmed)" : "")")
                            .font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
                        Text(extracted.prefix(280) + "…")
                            .font(.dsCaption).foregroundStyle(Color.dsTextTertiary)
                            .lineLimit(5)

                        if AIConfiguration.shared.isEnabled {
                            PrimaryActionButton("Create cards with AI", systemImage: "sparkles") {
                                creatingWithAI = true
                            }
                        } else {
                            Text("AI isn't set up, so this text can't be turned into cards automatically. Add your OpenRouter API key in Settings → AI, or copy the text and use Paste import instead.")
                                .font(.dsCaption).foregroundStyle(.orange)
                        }
                    }
                    .recallCard(fill: .dsSurfaceElevated)
                }

                if let errorMessage {
                    Text(errorMessage).font(.dsCaption).foregroundStyle(.red)
                }
            }
            .padding(DS.Spacing.m)
        }
        .recallScreenBackground()
        .inlineNavTitle("PDF import")
        .fileImporter(isPresented: $pickingFile, allowedContentTypes: [.pdf]) { result in
            load(result)
        }
        .sheet(isPresented: $creatingWithAI) {
            AICreateView(deck: deck, initialText: extracted)
        }
    }

    private func load(_ result: Result<URL, Error>) {
        errorMessage = nil
        extracted = nil
        truncated = false
        #if canImport(PDFKit)
        do {
            let url = try result.get()
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            guard let document = PDFDocument(url: url) else {
                errorMessage = "Couldn't open this PDF."
                return
            }
            fileName = url.lastPathComponent
            pageCount = document.pageCount

            var text = ""
            for index in 0..<document.pageCount {
                guard let page = document.page(at: index), let pageText = page.string else { continue }
                text += pageText + "\n"
                if text.count > characterLimit {
                    truncated = true
                    break
                }
            }
            let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleaned.isEmpty else {
                errorMessage = "This PDF has no extractable text (it may be a scan). Try a text-based PDF."
                return
            }
            extracted = String(cleaned.prefix(characterLimit))
            haptics.notify(.success)
        } catch {
            errorMessage = error.localizedDescription
        }
        #else
        errorMessage = "PDF import isn't available on this platform."
        #endif
    }
}
