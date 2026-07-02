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
    @State private var pushedDeck: Deck?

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
        }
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
            _ = try? DeckRepository(context: context).duplicate(deck)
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
            try? DeckRepository(context: context).delete(deck)
        } label: { Label("Delete", systemImage: "trash") }
    }
}
