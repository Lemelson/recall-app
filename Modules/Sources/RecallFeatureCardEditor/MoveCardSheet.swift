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
    @State private var errorMessage: String?

    public init(card: Card) { self.card = card }

    public var body: some View {
        NavigationStack {
            List {
                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .font(.dsCaption).foregroundStyle(Color.dsError)
                        .listRowBackground(Color.dsSurface)
                }
                ForEach(compatibleDecks) { deck in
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
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
        }
    }

    private var compatibleDecks: [Deck] {
        decks.filter { $0.noteTypeID == card.noteTypeID }
    }

    private func move(to deck: Deck) {
        guard deck.id != card.deck?.id else { dismiss(); return }
        // Сбой переноса не закрывает лист: карточка остаётся в исходной колоде.
        do {
            try CardRepository(context: context).move(card, to: deck)
            haptics.notify(.success)
            dismiss()
        } catch {
            haptics.notify(.error)
            errorMessage = (error as? LocalizedError)?.errorDescription
                ?? "Couldn't move the card. It stayed in its current deck — try again."
        }
    }
}
