import SwiftUI
import RecallCore
import RecallPersistence
import RecallDesignSystem
import RecallServices

/// Экран потокового добавления карточек. Сохранил → поля очистились → фокус снова
/// в первом поле → остаёшься на экране. Создание десятка карточек «в потоке».
public struct AddCardsView: View {
    let deck: Deck
    @Environment(\.modelContext) private var context
    @Environment(\.haptics) private var haptics
    @Environment(\.dismiss) private var dismiss

    @State private var values: [String: String] = [:]
    @State private var tags: [String] = []
    @State private var reverse = false
    @State private var addedCount = 0
    @FocusState private var focus: String?

    public init(deck: Deck) { self.deck = deck }

    private var blueprint: NoteTypeBlueprint { deck.noteType }

    private var canSave: Bool {
        let required = blueprint.fields.filter(\.isRequired)
        let toCheck = required.isEmpty ? Array(blueprint.fields.prefix(1)) : required
        return toCheck.allSatisfy { !(values[$0.key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.l) {
                    CardFieldsEditor(blueprint: blueprint, values: $values, focus: $focus, tags: $tags)

                    Text("Tip: press the checkmark to save and immediately start the next card.")
                        .font(.dsCaption)
                        .foregroundStyle(Color.dsTextSecondary)

                    if blueprint.supportsReverse {
                        Divider().overlay(Color.dsSeparator)
                        reverseToggle
                    }
                }
                .padding(DS.Spacing.m)
            }
            .scrollDismissesKeyboard(.interactively)
            .recallScreenBackground()
            .inlineNavTitle("Add cards")
            .toolbar { toolbarContent }
            .onAppear { focus = blueprint.primaryFieldKey }
        }
    }

    private var reverseToggle: some View {
        Toggle(isOn: $reverse) {
            HStack(spacing: DS.Spacing.s) {
                Image(systemName: "arrow.left.arrow.right")
                    .foregroundStyle(Color.dsTextSecondary)
                Text("Reverse cards").font(.dsBody).foregroundStyle(Color.dsTextPrimary)
            }
        }
        .tint(.dsAccent)
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button { dismiss() } label: { Image(systemName: "xmark") }
        }
        ToolbarItem(placement: .principal) {
            if addedCount > 0 {
                Text("\(addedCount) added")
                    .font(.dsCaption)
                    .foregroundStyle(Color.dsTextSecondary)
            }
        }
        ToolbarItem(placement: .confirmationAction) {
            Button(action: save) {
                Image(systemName: "checkmark")
            }
            .disabled(!canSave)
        }
    }

    private func save() {
        guard canSave else { return }
        let fieldValues: CardFieldValues = values.reduce(into: [:]) { result, pair in
            let trimmed = pair.value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { result[pair.key] = .text(trimmed) }
        }
        let repo = CardRepository(context: context)
        do {
            try repo.addCard(to: deck, fieldValues: fieldValues, reverse: reverse, tags: tags)
            haptics.notify(.success)
            withAnimation(DS.Motion.snappy) { addedCount += 1 }
            // Теги «липкие» (как в Anki): серия карточек обычно тегируется одинаково.
            values = [:]
            focus = blueprint.primaryFieldKey
        } catch {
            haptics.notify(.error)
        }
    }
}
