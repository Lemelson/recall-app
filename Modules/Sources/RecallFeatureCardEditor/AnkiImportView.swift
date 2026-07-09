import SwiftUI
import UniformTypeIdentifiers
import RecallCore
import RecallPersistence
import RecallImporters
import RecallDesignSystem
import RecallServices

/// Импорт Anki-экспорта (.apkg / legacy .colpkg): распаковка ZIP, чтение SQLite,
/// чистка HTML — карточки добавляются в текущую колоду.
struct AnkiImportView: View {
    let deck: Deck
    @Environment(\.modelContext) private var context
    @Environment(\.haptics) private var haptics

    @State private var pickingFile = false
    @State private var parsing = false
    @State private var notes: [AnkiPackage.ImportedNote] = []
    @State private var fileName: String?
    @State private var importedCount: Int?
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.m) {
                Text("Pick an Anki export (.apkg). The deck's cards are unpacked on device — text fields become front/back, media is skipped.")
                    .font(.dsBody)
                    .foregroundStyle(Color.dsTextSecondary)

                PrimaryActionButton(parsing ? "Reading…" : "Choose file", systemImage: "folder.fill") {
                    pickingFile = true
                }
                .disabled(parsing)

                if !notes.isEmpty {
                    VStack(alignment: .leading, spacing: DS.Spacing.s) {
                        if let fileName {
                            Text(fileName).font(.dsCardTitle).foregroundStyle(Color.dsTextPrimary)
                        }
                        Text("\(notes.count) cards found").font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
                        ForEach(Array(notes.prefix(3).enumerated()), id: \.offset) { _, note in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(note.front).font(.dsCaption).foregroundStyle(Color.dsTextPrimary).lineLimit(1)
                                Text(note.back).font(.dsCaption).foregroundStyle(Color.dsTextTertiary).lineLimit(1)
                            }
                        }
                        PrimaryActionButton("Add \(notes.count) cards", systemImage: "square.and.arrow.down.fill") {
                            saveNotes()
                        }
                    }
                    .recallCard(fill: .dsSurfaceElevated)
                }

                if let importedCount {
                    Label("Added \(importedCount) cards to “\(deck.name)”.", systemImage: "checkmark.circle.fill")
                        .font(.dsBody)
                        .foregroundStyle(Color.dsLearning)
                }

                if let errorMessage {
                    Text(errorMessage).font(.dsCaption).foregroundStyle(.red)
                }
            }
            .padding(DS.Spacing.m)
        }
        .recallScreenBackground()
        .inlineNavTitle("Anki import")
        .fileImporter(isPresented: $pickingFile, allowedContentTypes: allowedTypes) { result in
            load(result)
        }
    }

    private var allowedTypes: [UTType] {
        [UTType(filenameExtension: "apkg"), UTType(filenameExtension: "colpkg"), .zip].compactMap(\.self)
    }

    private func load(_ result: Result<URL, Error>) {
        errorMessage = nil
        importedCount = nil
        notes = []
        do {
            let url = try result.get()
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            fileName = url.lastPathComponent
            parsing = true
            Task.detached(priority: .userInitiated) {
                do {
                    let parsed = try AnkiPackage.extractNotes(from: data)
                    await MainActor.run {
                        notes = parsed
                        parsing = false
                        haptics.notify(.success)
                    }
                } catch {
                    await MainActor.run {
                        errorMessage = error.localizedDescription
                        parsing = false
                        haptics.notify(.error)
                    }
                }
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func saveNotes() {
        let fields = deck.noteType.fields.map(\.key)
        let frontKey = fields.first ?? "front"
        let backKey = fields.count > 1 ? fields[1] : frontKey
        let rows: [CardFieldValues] = notes.map { note in
            var values: CardFieldValues = [frontKey: .text(note.front)]
            if !note.back.isEmpty { values[backKey] = .text(note.back) }
            return values
        }
        do {
            importedCount = try CardRepository(context: context).addCards(to: deck, rows: rows, reverse: false)
            notes = []
            haptics.notify(.success)
        } catch {
            errorMessage = "Couldn't save the cards."
            haptics.notify(.error)
        }
    }
}
