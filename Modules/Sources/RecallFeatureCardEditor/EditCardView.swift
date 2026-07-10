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
    @State private var tags: [String]
    @State private var errorMessage: String?
    @FocusState private var focus: String?

    public init(card: Card) {
        self.card = card
        _values = State(initialValue: card.fieldValues.mapValues(\.text))
        _tags = State(initialValue: card.tags)
    }

    private var blueprint: NoteTypeBlueprint { card.noteType }

    /// Нельзя сохранить карточку, у которой пусты обязательные поля (иначе она
    /// «пропадёт» из учёбы — рендерится пустой). Зеркалит логику AddCardsView.
    private var canSave: Bool {
        let required = blueprint.fields.filter(\.isRequired)
        let toCheck = required.isEmpty ? Array(blueprint.fields.prefix(1)) : required
        return toCheck.allSatisfy { !(values[$0.key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.s) {
                    CardFieldsEditor(blueprint: blueprint, values: $values, focus: $focus, tags: $tags)
                    if let errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.triangle")
                            .font(.dsCaption).foregroundStyle(Color.dsError)
                    }
                }
                .padding(DS.Spacing.m)
            }
            .recallScreenBackground()
            .inlineNavTitle("Edit card")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(!canSave)
                }
            }
        }
    }

    private func save() {
        guard canSave else { return }
        let fieldValues: CardFieldValues = values.reduce(into: [:]) { result, pair in
            let trimmed = pair.value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { result[pair.key] = .text(trimmed) }
        }
        // Сбой сохранения не закрывает экран: правки пользователя остаются в полях.
        do {
            try CardRepository(context: context).update(card, fieldValues: fieldValues, tags: tags)
            haptics.notify(.success)
            dismiss()
        } catch {
            haptics.notify(.error)
            errorMessage = "Couldn't save the card. Your edits are still here — try again."
        }
    }
}
