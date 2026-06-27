import SwiftUI
import SwiftData
import RecallPersistence
import RecallDesignSystem

/// Главный экран: список колод со счётчиком «на сегодня» и созданием новой.
public struct DecksHomeView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Deck.createdAt, order: .reverse) private var decks: [Deck]
    @State private var showingNewDeck = false
    @State private var pushedDeck: Deck?

    public init() {}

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
            try? DeckRepository(context: context).duplicate(deck)
        } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
        Button(role: .destructive) {
            try? DeckRepository(context: context).delete(deck)
        } label: { Label("Delete", systemImage: "trash") }
    }
}
