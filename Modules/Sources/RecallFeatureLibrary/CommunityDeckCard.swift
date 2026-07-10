import SwiftUI
import SwiftData
import RecallPersistence
import RecallDesignSystem
import RecallSocial

/// Карточка колоды каталога в горизонтальных секциях. Без выдуманных метрик:
/// кураторские колоды помечены «Curated», рейтинг — только реальные оценки.
struct CommunityDeckCard: View {
    let deck: CommunityDeck
    var width: CGFloat? = 280
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: DS.Spacing.m) {
                HStack(alignment: .top, spacing: DS.Spacing.s) {
                    iconCircle
                    VStack(alignment: .leading, spacing: 2) {
                        Text(deck.title)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(Color.dsTextPrimary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        Text("By \(deck.authorName)")
                            .font(.dsCaption)
                            .foregroundStyle(Color.dsTextTertiary)
                    }
                    Spacer(minLength: 0)
                }

                HStack {
                    if deck.curated {
                        Label("Curated", systemImage: "checkmark.seal")
                            .font(.dsCaption)
                            .foregroundStyle(Color.dsTextSecondary)
                    }
                    Label("\(deck.cardCount) cards", systemImage: "rectangle.on.rectangle")
                        .font(.dsCaption)
                        .foregroundStyle(Color.dsTextSecondary)
                    Spacer()
                    Image(systemName: "rectangle.portrait.on.rectangle.portrait.angled")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.dsTextTertiary)
                        .frame(width: 36, height: 36)
                        .overlay(Circle().strokeBorder(Color.dsSeparator, lineWidth: 1))
                }
            }
            .padding(DS.Spacing.m)
            .frame(width: width, alignment: .leading)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
            .background(Color.dsSurface, in: RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous)
                    .strokeBorder(Color.dsSeparator, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var iconCircle: some View {
        Image(systemName: deck.symbol)
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 40, height: 40)
            .background(deck.tint, in: Circle())
    }
}

/// Полный список колод категории («See all»).
struct CommunityCategoryListView: View {
    let title: String
    let decks: [CommunityDeck]
    var onSelect: (CommunityDeck) -> Void

    var body: some View {
        ScrollView {
            LazyVStack(spacing: DS.Spacing.m) {
                ForEach(decks) { deck in
                    CommunityDeckCard(deck: deck, width: nil) { onSelect(deck) }
                }
            }
            .padding(DS.Spacing.m)
        }
        .recallScreenBackground()
        .inlineNavTitle(title)
    }
}
