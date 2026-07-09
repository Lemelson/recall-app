import SwiftUI
import SwiftData
import RecallPersistence
import RecallDesignSystem
import RecallServices

/// Главный экран: список колод со счётчиком «на сегодня» и созданием новой.
public struct DecksHomeView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.haptics) private var haptics
    @Query(sort: \Deck.createdAt, order: .reverse) private var decks: [Deck]
    @Query private var settingsRows: [UserSettings]
    @State private var showingNewDeck = false
    @State private var sharingDeck: Deck?
    @State private var deletingDeck: Deck?
    @State private var renamingDeck: Deck?
    @State private var renameText = ""

    public init() {}

    private var allowPublishing: Bool { settingsRows.first?.allowPublishing ?? false }

    public var body: some View {
        NavigationStack {
            Group {
                if decks.isEmpty {
                    emptyState
                } else {
                    ScrollView {
                        LazyVStack(spacing: DS.Spacing.s) {
                            ForEach(decks) { deck in
                                NavigationLink {
                                    DeckDetailView(deck: deck)
                                } label: {
                                    DeckRowView(deck: deck)
                                }
                                .buttonStyle(.plain)
                                .contextMenu { deckContextMenu(deck) }
                            }
                        }
                        .padding(DS.Spacing.m)
                    }
                }
            }
            .recallScreenBackground()
            .largeNavTitle("Decks")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showingNewDeck = true } label: { Image(systemName: "plus") }
                }
            }
            .sheet(isPresented: $showingNewDeck) {
                NewDeckSheet { _ in }
            }
            .sheet(item: $sharingDeck) { ShareDeckSheet(deck: $0) }
            .alert("Rename deck", isPresented: renameAlertPresented) {
                TextField("Deck name", text: $renameText)
                Button("Cancel", role: .cancel) { renamingDeck = nil }
                Button("Save") { commitRename() }
            }
            .confirmationDialog(
                deletingDeck.map { "Delete “\($0.name)”?" } ?? "Delete deck?",
                isPresented: deleteDialogPresented,
                titleVisibility: .visible
            ) {
                Button("Delete deck", role: .destructive) { confirmDelete() }
                Button("Cancel", role: .cancel) { deletingDeck = nil }
            } message: {
                if let deck = deletingDeck {
                    Text("This permanently removes the deck and its \(deck.cards.count) card\(deck.cards.count == 1 ? "" : "s"). This can't be undone.")
                }
            }
        }
    }

    private var renameAlertPresented: Binding<Bool> {
        Binding(get: { renamingDeck != nil }, set: { if !$0 { renamingDeck = nil } })
    }
    private var deleteDialogPresented: Binding<Bool> {
        Binding(get: { deletingDeck != nil }, set: { if !$0 { deletingDeck = nil } })
    }

    private func commitRename() {
        guard let deck = renamingDeck else { return }
        let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            try? DeckRepository(context: context).rename(deck, to: trimmed)
            haptics.selection()
        }
        renamingDeck = nil
    }

    private func confirmDelete() {
        guard let deck = deletingDeck else { return }
        try? DeckRepository(context: context).delete(deck)
        haptics.notify(.warning)
        deletingDeck = nil
    }

    private var emptyState: some View {
        VStack(spacing: DS.Spacing.l) {
            Image(systemName: "rectangle.stack.badge.plus")
                .font(.system(size: 52))
                .foregroundStyle(Color.dsTextTertiary)
            VStack(spacing: DS.Spacing.xs) {
                Text("No decks yet").font(.dsSectionTitle).foregroundStyle(Color.dsTextPrimary)
                Text("Create your first deck and start learning.")
                    .font(.dsBody).foregroundStyle(Color.dsTextSecondary)
                    .multilineTextAlignment(.center)
            }
            PrimaryActionButton("New deck", systemImage: "plus") { showingNewDeck = true }
                .fixedSize()
        }
        .padding(DS.Spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func deckContextMenu(_ deck: Deck) -> some View {
        Button {
            renameText = deck.name
            renamingDeck = deck
        } label: { Label("Rename", systemImage: "pencil") }
        Button {
            _ = try? DeckRepository(context: context).duplicate(deck)
            haptics.notify(.success)
        } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
        if !deck.cards.isEmpty {
            Button {
                sharingDeck = deck
            } label: { Label("Share deck…", systemImage: "square.and.arrow.up") }
        }
        if allowPublishing {
            Button {
                try? DeckRepository(context: context).setPublished(deck, !deck.isPublished)
                haptics.selection()
            } label: {
                Label(deck.isPublished ? "Unpublish" : "Publish to library",
                      systemImage: deck.isPublished ? "square.and.arrow.up.fill" : "square.and.arrow.up")
            }
        }
        Button(role: .destructive) {
            deletingDeck = deck
        } label: { Label("Delete", systemImage: "trash") }
    }
}
