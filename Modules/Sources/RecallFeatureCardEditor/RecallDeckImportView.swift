import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import RecallCore
import RecallPersistence
import RecallDesignSystem
import RecallServices
import RecallSharing

/// Импорт карточек из файла `.recalldeck` в текущую колоду.
/// (Файл, открытый снаружи — AirDrop/Files — устанавливается как новая колода
/// на уровне приложения; этот экран — путь «добавить карточки сюда».)
public struct RecallDeckImportView: View {
    let deck: Deck
    @Environment(\.modelContext) private var context
    @Environment(\.haptics) private var haptics
    @Environment(\.dismiss) private var dismiss

    @State private var pickingFile = false
    @State private var loaded: SharedDeck?
    @State private var importedCount: Int?
    @State private var errorMessage: String?

    public init(deck: Deck) { self.deck = deck }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.m) {
                Text("Pick a .recalldeck file — a deck exported from Recall on another device. Its cards will be added to this deck as new.")
                    .font(.dsBody)
                    .foregroundStyle(Color.dsTextSecondary)

                PrimaryActionButton("Choose file", systemImage: "folder.fill") {
                    pickingFile = true
                }

                if let loaded {
                    VStack(alignment: .leading, spacing: DS.Spacing.s) {
                        Text(loaded.name).font(.dsCardTitle).foregroundStyle(Color.dsTextPrimary)
                        Text("\(loaded.cards.count) cards ready to import")
                            .font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
                        PrimaryActionButton("Add \(loaded.cards.count) cards", systemImage: "square.and.arrow.down.fill") {
                            merge(loaded)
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
        .inlineNavTitle("Recall deck")
        .fileImporter(isPresented: $pickingFile, allowedContentTypes: [.recallDeck, .json]) { result in
            load(result)
        }
    }

    private func load(_ result: Result<URL, Error>) {
        errorMessage = nil
        importedCount = nil
        do {
            let url = try result.get()
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            loaded = try RecallDeckFile.decode(try Data(contentsOf: url))
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func merge(_ shared: SharedDeck) {
        do {
            importedCount = try DeckSharingService(context: context).merge(shared, into: deck)
            loaded = nil
            haptics.notify(.success)
        } catch {
            errorMessage = error.localizedDescription
            haptics.notify(.error)
        }
    }
}
