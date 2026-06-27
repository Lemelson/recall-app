import SwiftUI
import SwiftData
import RecallPersistence
import RecallDesignSystem
import RecallServices

/// Перенос карточки в другую колоду. Самодостаточный лист (сам тянет список колод),
/// поэтому переиспользуется и в списке карточек, и в учебной сессии.
public struct MoveCardSheet: View {
    let card: Card
    @Environment(\.modelContext) private var context
    @Environment(\.haptics) private var haptics
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Deck.name) private var decks: [Deck]

    public init(card: Card) { self.card = card }

    public var body: some View {
        NavigationStack {
            List {
                ForEach(decks) { deck in
                    Button {
                        move(to: deck)
                    } label: {
                        HStack {
                            Text(deck.name).foregroundStyle(Color.dsTextPrimary)
                            Spacer()
                            if deck.id == card.deck?.id {
                                Image(systemName: "checkmark").foregroundStyle(Color.dsAccent)
                            }
                        }
                    }
                    .listRowBackground(Color.dsSurface)
                }
            }
            .scrollContentBackground(.hidden)
            .recallScreenBackground()
            .inlineNavTitle("Move card")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                }
            }
        }
    }

    private func move(to deck: Deck) {
        guard deck.id != card.deck?.id else { dismiss(); return }
        try? CardRepository(context: context).move(card, to: deck)
        haptics.notify(.success)
        dismiss()
    }
}
