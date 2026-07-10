import SwiftUI
import RecallCore
import RecallPersistence
import RecallScheduling
import RecallDesignSystem
import RecallServices

/// Экран «Choose learning algorithm» — выбор алгоритма обучения колоды.
/// Список строится из `LearningAlgorithmCatalog`; доступные пресеты выбираются,
/// премиум/нереализованные показываются с замком. Выбор сразу сохраняется в колоду.
public struct LearningAlgorithmPickerView: View {
    let deck: Deck
    @Environment(\.modelContext) private var context
    @Environment(\.haptics) private var haptics
    @Environment(\.dismiss) private var dismiss

    @State private var selected: SchedulerIdentifier

    public init(deck: Deck) {
        self.deck = deck
        _selected = State(initialValue: deck.schedulerType)
    }

    public var body: some View {
        VStack(spacing: 0) {
            SheetHandleHeader(title: "Choose learning algorithm") { dismiss() }
            ScrollView {
                VStack(spacing: DS.Spacing.m) {
                    ForEach(LearningAlgorithmCatalog.all) { preset in
                        card(preset)
                    }
                }
                .padding(DS.Spacing.m)
            }
        }
        .background(Color.dsBackground)
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationBackground(.thinMaterial)
    }

    private func card(_ preset: LearningAlgorithmPreset) -> some View {
        let isSelected = selected == preset.id && !preset.isLocked
        return Button {
            choose(preset)
        } label: {
            VStack(alignment: .leading, spacing: DS.Spacing.m) {
                HStack(alignment: .top, spacing: DS.Spacing.m) {
                    Image(systemName: preset.systemImage)
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(Color.dsAccent)
                        .frame(width: 52, height: 52)
                        .background(Color.dsAccent.opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                    Text(preset.title)
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(Color.dsTextPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 0)

                    badge(isSelected: isSelected, isLocked: preset.isLocked)
                }

                if let family = preset.baseFamily {
                    Label(family, systemImage: "plus")
                        .font(.dsCaption)
                        .foregroundStyle(Color.dsAccent)
                        .padding(.horizontal, DS.Spacing.s)
                        .padding(.vertical, 6)
                        .background(Color.dsAccent.opacity(0.14), in: Capsule())
                }

                Text(preset.summary)
                    .font(.dsBody)
                    .foregroundStyle(Color.dsTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                // Побочный эффект пресета виден ДО выбора — лимит не меняется втихую.
                if let recommended = preset.recommendedNewCardsPerDay {
                    Label(LearningAlgorithmPreset.recommendedLimitText(recommended), systemImage: "calendar.badge.clock")
                        .font(.dsCaption)
                        .foregroundStyle(Color.dsTextSecondary)
                }
            }
            .padding(DS.Spacing.l)
            .background(Color.dsSurface, in: RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous)
                    .strokeBorder(isSelected ? Color.dsAccent : Color.clear, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func badge(isSelected: Bool, isLocked: Bool) -> some View {
        if isLocked {
            Image(systemName: "lock.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color(red: 0.62, green: 0.55, blue: 0.98))
                .frame(width: 36, height: 36)
                .background(Color(red: 0.62, green: 0.55, blue: 0.98).opacity(0.18),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        } else if isSelected {
            Image(systemName: "checkmark")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(Color.dsAccent, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        } else {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.dsSeparator, lineWidth: 1.5)
                .frame(width: 36, height: 36)
        }
    }

    private func choose(_ preset: LearningAlgorithmPreset) {
        guard !preset.isLocked else {
            haptics.notify(.warning)   // премиум — апселл придёт в фазе 3
            return
        }
        guard preset.id != deck.schedulerType else {
            withAnimation(DS.Motion.snappy) { selected = preset.id }
            return
        }
        withAnimation(DS.Motion.snappy) { selected = preset.id }
        // Через applyPreset — общий путь с NewDeckSheet (алгоритм+конфиг+лимит атомарно).
        do {
            try DeckRepository(context: context).applyPreset(preset, to: deck)
            haptics.notify(.success)
        } catch {
            haptics.notify(.error)
        }
    }
}
