import SwiftUI
import RecallDesignSystem

/// Редактор тегов карточки: чипы с удалением + поле ввода новых.
/// Return или запятая добавляют тег; ведущий «#» и дубли отбрасываются.
struct TagChipsEditor: View {
    @Binding var tags: [String]
    @State private var input = ""

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Text("Tags")
                .font(.dsCaption)
                .foregroundStyle(Color.dsTextSecondary)

            FlowLayout(spacing: DS.Spacing.xs) {
                ForEach(tags, id: \.self) { tag in
                    chip(tag)
                }
                TextField("Add tag", text: $input)
                    .font(.dsCaption)
                    .foregroundStyle(Color.dsTextPrimary)
                    .autocorrectionDisabled()
                    .noAutocapitalization()
                    .submitLabel(.done)
                    .onSubmit { commit() }
                    .onChange(of: input) { _, newValue in
                        // Запятая — быстрый ввод нескольких тегов подряд.
                        if newValue.contains(",") { commit() }
                    }
                    .frame(minWidth: 72, maxWidth: 160)
                    .padding(.vertical, 6)
            }
        }
    }

    private func chip(_ tag: String) -> some View {
        HStack(spacing: DS.Spacing.xxs) {
            Text(tag)
                .font(.dsCaption)
                .foregroundStyle(Color.dsTextPrimary)
                .lineLimit(1)
            Button {
                tags.removeAll { $0 == tag }
            } label: {
                Label("Remove tag \(tag)", systemImage: "xmark.circle.fill")
                    .labelStyle(.iconOnly)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.dsTextTertiary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove tag \(tag)")
        }
        .padding(.horizontal, DS.Spacing.s)
        .padding(.vertical, 6)
        .background(Color.dsSurfaceElevated, in: Capsule())
    }

    private func commit() {
        // Ввод может содержать несколько тегов через запятую.
        let pieces = input
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .map { $0.hasPrefix("#") ? String($0.dropFirst()) : $0 }
            .filter { !$0.isEmpty }
        for piece in pieces where !tags.contains(piece) {
            tags.append(piece)
        }
        input = ""
    }
}

/// Перенос по строкам для чипов переменной ширины (Layout-протокол, без гео-хаков).
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        rows(for: subviews, in: proposal.width ?? .infinity).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let layout = rows(for: subviews, in: bounds.width)
        for (index, origin) in layout.origins {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y),
                proposal: .unspecified
            )
        }
    }

    private func rows(for subviews: Subviews, in width: CGFloat) -> (origins: [(Int, CGPoint)], size: CGSize) {
        var origins: [(Int, CGPoint)] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        for (index, subview) in subviews.enumerated() {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            origins.append((index, CGPoint(x: x, y: y)))
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
            maxX = max(maxX, x - spacing)
        }
        return (origins, CGSize(width: maxX, height: y + rowHeight))
    }
}
