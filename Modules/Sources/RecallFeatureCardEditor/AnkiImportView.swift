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

    @State private var reverse: Bool
    @State private var pickingFile = false
    @State private var parsing = false
    @State private var extraction: AnkiPackage.ExtractionResult?
    @State private var fileName: String?
    @State private var importedCount: Int?
    @State private var skippedCount = 0
    @State private var duplicateCount = 0
    @State private var errorMessage: String?
    @State private var loadTask: Task<Void, Never>?

    init(deck: Deck) {
        self.deck = deck
        _reverse = State(initialValue: AnkiImportMapper.defaultReverse(for: deck.noteTypeID))
    }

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

                if let extraction, !extraction.notes.isEmpty {
                    VStack(alignment: .leading, spacing: DS.Spacing.s) {
                        if let fileName {
                            Text(fileName).font(.dsCardTitle).foregroundStyle(Color.dsTextPrimary)
                        }
                        Text("\(extraction.notes.count) cards found").font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
                        ForEach(Array(extraction.notes.prefix(3).enumerated()), id: \.offset) { _, note in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(note.front).font(.dsCaption).foregroundStyle(Color.dsTextPrimary).lineLimit(1)
                                Text(note.back).font(.dsCaption).foregroundStyle(Color.dsTextTertiary).lineLimit(1)
                            }
                        }
                        extractionNotices(extraction)
                        if deck.noteType.supportsReverse {
                            Toggle("Reverse cards", isOn: $reverse)
                                .font(.dsBody)
                                .tint(.dsAccent)
                        }
                        PrimaryActionButton("Add \(extraction.notes.count) cards", systemImage: "square.and.arrow.down.fill") {
                            saveNotes()
                        }
                    }
                    .recallCard(fill: .dsSurfaceElevated)
                }

                if let importedCount {
                    Label("Added \(importedCount) cards to “\(deck.name)”.", systemImage: "checkmark.circle.fill")
                        .font(.dsBody)
                        .foregroundStyle(Color.dsLearning)
                    if skippedCount > 0 {
                        Label("\(skippedCount) cards skipped — missing fields required by this deck's template.",
                              systemImage: "exclamationmark.triangle")
                            .font(.dsCaption)
                            .foregroundStyle(.orange)
                    }
                    if duplicateCount > 0 {
                        Label("\(duplicateCount) exact duplicates skipped.",
                              systemImage: "rectangle.on.rectangle.slash")
                            .font(.dsCaption)
                            .foregroundStyle(Color.dsTextSecondary)
                    }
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
        .onDisappear { loadTask?.cancel() }
    }

    private var allowedTypes: [UTType] {
        [UTType(filenameExtension: "apkg"), UTType(filenameExtension: "colpkg"), .zip].compactMap(\.self)
    }

    /// Честные предупреждения о том, что импорт меняет или теряет.
    @ViewBuilder
    private func extractionNotices(_ extraction: AnkiPackage.ExtractionResult) -> some View {
        if extraction.deckCount > 1 {
            Label("This file contains \(extraction.deckCount) decks — all decks in this file will be merged into “\(deck.name)”.",
                  systemImage: "tray.2")
                .font(.dsCaption)
                .foregroundStyle(Color.dsTextSecondary)
        }
        if extraction.mediaSkippedCount > 0 {
            Label("\(extraction.mediaSkippedCount) cards had media that was skipped.",
                  systemImage: "photo.on.rectangle.angled")
                .font(.dsCaption)
                .foregroundStyle(.orange)
        }
        // id по позиции: одинаковые тексты предупреждений не должны коллидировать
        ForEach(Array(extraction.warnings.enumerated()), id: \.offset) { _, warning in
            Label(warning, systemImage: "exclamationmark.triangle")
                .font(.dsCaption)
                .foregroundStyle(.orange)
        }
    }

    private func load(_ result: Result<URL, Error>) {
        loadTask?.cancel()
        errorMessage = nil
        importedCount = nil
        skippedCount = 0
        duplicateCount = 0
        extraction = nil
        do {
            let url = try result.get()
            fileName = url.lastPathComponent
            parsing = true
            loadTask = Task {
                do {
                    let parsed = try await Task.detached(priority: .userInitiated) {
                        let accessing = url.startAccessingSecurityScopedResource()
                        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                        let data = try Data(contentsOf: url)
                        try Task.checkCancellation()
                        return try AnkiPackage.extract(from: data)
                    }.value
                    guard !Task.isCancelled else { return }
                    extraction = parsed
                    parsing = false
                    haptics.notify(.success)
                } catch is CancellationError {
                    if !Task.isCancelled {
                        parsing = false
                    }
                } catch {
                    guard !Task.isCancelled else { return }
                    errorMessage = error.localizedDescription
                    parsing = false
                    haptics.notify(.error)
                }
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func saveNotes() {
        guard let extraction else { return }
        let fields = deck.noteType.fields
        let requiredKeys = fields.filter(\.isRequired).map(\.key)

        // Тот же гейт, что и в текстовых импортерах: записи без обязательных
        // полей блюпринта пропускаем с подсчётом, а не роняем всю пачку.
        var skipped = 0
        var rows: [CardFieldValues] = []
        for note in extraction.notes {
            let mapped = AnkiImportMapper.fieldValues(for: note, destinationFields: fields)
            let values = mapped.mapValues { CardContent.text($0) }
            if requiredKeys.contains(where: { values[$0]?.isEmpty ?? true }) {
                skipped += 1
                continue
            }
            rows.append(values)
        }
        guard !rows.isEmpty else {
            errorMessage = "None of these cards have the fields required by this deck's template."
            haptics.notify(.error)
            return
        }
        do {
            importedCount = try CardRepository(context: context).addCards(to: deck, rows: rows, reverse: reverse)
            skippedCount = skipped
            duplicateCount = rows.count - (importedCount ?? 0)
            self.extraction = nil
            haptics.notify(.success)
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "Couldn't save the cards."
            haptics.notify(.error)
        }
    }
}
