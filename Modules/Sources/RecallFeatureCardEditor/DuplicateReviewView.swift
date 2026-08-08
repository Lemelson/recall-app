import SwiftUI
import RecallAI
import RecallDesignSystem
import RecallServices

/// Перепроверка почти-дубликатов в стиле Anki: сверху новая карточка, снизу — самая
/// похожая. Тап переворачивает обе; совпадающие слова подсвечены маркером. Две кнопки:
/// Keep (оставить) / Delete (выбросить). Возвращает id карточек, которые нужно выбросить.
struct DuplicateReviewView: View {
    let matches: [DuplicateMatch]
    var onFinish: (_ dropped: Set<UUID>) -> Void
    var onCancel: () -> Void

    @Environment(\.haptics) private var haptics
    @Environment(\.dismiss) private var dismiss
    @State private var index = 0
    @State private var revealed = false
    @State private var dropped: Set<UUID> = []

    private var match: DuplicateMatch? { index < matches.count ? matches[index] : nil }

    var body: some View {
        VStack(spacing: 0) {
            header
            if let match {
                ScrollView {
                    VStack(spacing: DS.Spacing.m) {
                        explanation(match)
                        cardPair(match)
                    }
                    .padding(.horizontal, DS.Spacing.m)
                    .padding(.vertical, DS.Spacing.m)
                }
                buttons(match)
                    .padding(.horizontal, DS.Spacing.m)
                    .padding(.bottom, DS.Spacing.l)
            } else {
                Spacer(); ProgressView().tint(.dsAccent); Spacer()
            }
        }
        .background(Color.dsBackground)
        .presentationDetents([.large])
        .presentationBackground(.thinMaterial)
    }

    private var header: some View {
        VStack(spacing: DS.Spacing.s) {
            HStack {
                Button { cancel() } label: {
                    Label("Cancel duplicate review", systemImage: "xmark")
                        .labelStyle(.iconOnly)
                        .frame(width: 44, height: 44)
                }
                    .buttonStyle(.glass).tint(.dsTextSecondary)
                Spacer()
                Text("Review duplicates \(min(index + 1, matches.count))/\(matches.count)")
                    .font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
                Spacer()
                Color.clear.frame(width: 36, height: 36)
            }
            .padding(.horizontal, DS.Spacing.m)
            .padding(.top, DS.Spacing.m)
        }
        .foregroundStyle(Color.dsTextPrimary)
    }

    private func explanation(_ match: DuplicateMatch) -> some View {
        VStack(spacing: 4) {
            Label("\(Int(match.score * 100))% overlap", systemImage: "exclamationmark.triangle.fill")
                .font(.dsCardTitle).foregroundStyle(.orange)
            Text("This new card looks similar to one already in the deck. Keep it or delete it.")
                .font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, DS.Spacing.l)
        .padding(.bottom, DS.Spacing.m)
    }

    private func cardPair(_ match: DuplicateMatch) -> some View {
        let words = Set(match.overlappingWords.map { $0.lowercased() })
        return Button {
            withAnimation(DS.Motion.reveal) { revealed.toggle() }
        } label: {
            VStack(spacing: DS.Spacing.s) {
                card(title: "New card", tint: .dsAccent, front: match.candidate.front, back: match.candidate.back, words: words)
                Image(systemName: "arrow.up.arrow.down").font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Color.dsTextTertiary)
                card(title: "Already in deck", tint: .dsMastered, front: match.match.front, back: match.match.back, words: words)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(revealed ? "Hide card backs" : "Show card backs")
        .accessibilityValue(revealed ? "Revealed" : "Hidden")
    }

    private func card(title: String, tint: Color, front: String, back: String, words: Set<String>) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            Text(title.uppercased()).font(.system(size: 11, weight: .bold)).foregroundStyle(tint)
            Text(markered(front, words: words)).font(.system(size: 18, weight: .semibold))
            if revealed {
                Divider().overlay(Color.dsSeparator)
                Text(markered(back, words: words)).font(.dsBody).foregroundStyle(Color.dsTextSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Spacing.m)
        .background(Color.dsSurface, in: RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous)
                .strokeBorder(tint.opacity(0.4), lineWidth: 1)
        )
    }

    private func buttons(_ match: DuplicateMatch) -> some View {
        GlassEffectContainer(spacing: DS.Spacing.m) {
            HStack(spacing: DS.Spacing.m) {
                Button { decide(keep: false, match) } label: {
                    Label("Delete", systemImage: "trash").frame(maxWidth: .infinity).padding(.vertical, DS.Spacing.m)
                }
                .buttonStyle(.glass).tint(.red)
                Button { decide(keep: true, match) } label: {
                    Label("Keep", systemImage: "checkmark").frame(maxWidth: .infinity).padding(.vertical, DS.Spacing.m)
                }
                .buttonStyle(.glassProminent).tint(.dsLearning)
            }
        }
    }

    private func decide(keep: Bool, _ match: DuplicateMatch) {
        if !keep { dropped.insert(match.candidate.id) }
        haptics.selection()
        if index + 1 < matches.count {
            withAnimation(DS.Motion.snappy) { index += 1; revealed = false }
        } else {
            finish()
        }
    }

    private func finish() {
        onFinish(dropped)
        dismiss()
    }

    private func cancel() {
        onCancel()
        dismiss()
    }

    /// Подсвечивает совпадающие слова маркером (жёлтый фон), без сложного маппинга индексов.
    private func markered(_ text: String, words: Set<String>) -> AttributedString {
        var result = AttributedString("")
        var current = ""
        var lastIsWord: Bool?

        func flush(isWord: Bool) {
            guard !current.isEmpty else { return }
            var piece = AttributedString(current)
            piece.foregroundColor = .dsTextPrimary
            if isWord, words.contains(current.lowercased()) {
                piece.backgroundColor = Color.yellow.opacity(0.45)
                piece.foregroundColor = .white
            }
            result += piece
            current = ""
        }

        for ch in text {
            let isWord = ch.isLetter || ch.isNumber
            if let last = lastIsWord, last != isWord { flush(isWord: last) }
            current.append(ch)
            lastIsWord = isWord
        }
        if let last = lastIsWord { flush(isWord: last) }
        return result
    }
}
