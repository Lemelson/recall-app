import SwiftUI
import RecallCore
import RecallPersistence
import RecallDesignSystem
import RecallServices

/// Редактирование существующей карточки.
public struct EditCardView: View {
    let card: Card
    @Environment(\.modelContext) private var context
    @Environment(\.haptics) private var haptics
    @Environment(\.dismiss) private var dismiss

    @State private var values: [String: String]
    @FocusState private var focus: String?

    public init(card: Card) {
        self.card = card
        _values = State(initialValue: card.fieldValues.mapValues(\.text))
    }

    private var blueprint: NoteTypeBlueprint { card.noteType }

    public var body: some View {
        NavigationStack {
            ScrollView {
                CardFieldsEditor(blueprint: blueprint, values: $values, focus: $focus)
                    .padding(DS.Spacing.m)
            }
            .recallScreenBackground()
            .inlineNavTitle("Edit card")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                }
            }
        }
    }

    private func save() {
        let fieldValues: CardFieldValues = values.reduce(into: [:]) { result, pair in
            let trimmed = pair.value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { result[pair.key] = .text(trimmed) }
        }
        try? CardRepository(context: context).update(card, fieldValues: fieldValues)
        haptics.notify(.success)
        dismiss()
    }
}
