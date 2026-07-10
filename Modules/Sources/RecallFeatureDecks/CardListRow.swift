import SwiftUI
import RecallCore
import RecallPersistence
import RecallDesignSystem

/// Строка карточки в списке колоды с контекстным меню действий.
struct CardListRow: View {
    let card: Card
    var onEdit: () -> Void
    var onMove: () -> Void
    var onFreeze: () -> Void
    var onReset: () -> Void
    var onDelete: () -> Void

    private var detail: String {
        let blueprint = card.noteType
        let keys = blueprint.back.fieldKeys
        if keys.count <= 1 { return card.backPreview }
        return keys.compactMap { key -> String? in
            guard let value = card.fieldValues[key]?.text, !value.isEmpty else { return nil }
            let name = blueprint.field(forKey: key)?.displayName ?? key
            return "\(name): \(value)"
        }.joined(separator: "  ")
    }

    var body: some View {
        HStack(alignment: .top, spacing: DS.Spacing.s) {
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                HStack(spacing: DS.Spacing.xxs) {
                    if card.isFrozen {
                        Image(systemName: "snowflake").font(.caption).foregroundStyle(Color.dsMastered)
                    }
                    Text(card.listTitle)
                        .font(.dsCardTitle)
                        .foregroundStyle(Color.dsTextPrimary)
                        .lineLimit(2)
                }
                if !detail.isEmpty {
                    Text(detail)
                        .font(.dsCaption)
                        .foregroundStyle(Color.dsTextSecondary)
                        .lineLimit(2)
                }
                if !card.tags.isEmpty {
                    tagsRow
                }
            }
            Spacer(minLength: 0)
            Menu {
                Button { onEdit() } label: { Label("Edit card", systemImage: "pencil") }
                Button { onMove() } label: { Label("Move card", systemImage: "folder") }
                Button { onFreeze() } label: {
                    Label(card.isFrozen ? "Unfreeze" : "Freeze card", systemImage: "snowflake")
                }
                Button { onReset() } label: { Label("Reset progress", systemImage: "arrow.counterclockwise") }
                Button(role: .destructive) { onDelete() } label: { Label("Delete card", systemImage: "trash") }
            } label: {
                // Метка скрыта (.iconOnly), но триггер меню озвучивается VoiceOver.
                Label("Card actions", systemImage: "ellipsis")
                    .labelStyle(.iconOnly)
                    .font(.system(.subheadline, weight: .semibold))
                    .foregroundStyle(Color.dsTextSecondary)
                    .frame(width: 28, height: 28)
            }
        }
        .recallCard(padding: DS.Spacing.s, fill: .dsSurface)
    }

    /// Теги карточки: первые три чипами, остальные схлопнуты в «+N».
    private var tagsRow: some View {
        HStack(spacing: DS.Spacing.xxs) {
            ForEach(card.tags.prefix(3), id: \.self) { tag in
                Text(tag)
                    .font(.system(.caption2, weight: .medium))
                    .foregroundStyle(Color.dsTextSecondary)
                    .lineLimit(1)
                    .padding(.horizontal, DS.Spacing.xs)
                    .padding(.vertical, 3)
                    .background(Color.dsSurfaceElevated, in: Capsule())
            }
            if card.tags.count > 3 {
                Text("+\(card.tags.count - 3)")
                    .font(.system(.caption2, weight: .medium))
                    .foregroundStyle(Color.dsTextTertiary)
            }
        }
        .padding(.top, 2)
    }
}
