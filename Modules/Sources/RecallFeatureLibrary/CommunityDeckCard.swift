import SwiftUI
import RecallDesignSystem

/// Карточка колоды сообщества в горизонтальных секциях.
struct CommunityDeckCard: View {
    let deck: CommunityDeck
    var width: CGFloat? = 280
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: DS.Spacing.m) {
                HStack(alignment: .top, spacing: DS.Spacing.s) {
                    iconCircle
                    Text(deck.title)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Color.dsTextPrimary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }

                HStack(spacing: DS.Spacing.m) {
                    Label(String(format: "%.1f", deck.rating), systemImage: "star")
                        .labelStyle(.titleAndIcon)
                    Label("\(deck.studiers) studiers", systemImage: "graduationcap")
                        .labelStyle(.titleAndIcon)
                }
                .font(.dsCaption)
                .foregroundStyle(Color.dsTextSecondary)

                HStack {
                    Label("\(deck.cardCount)", systemImage: "rectangle.on.rectangle")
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

/// Детальный лист колоды сообщества с действием «Add to my decks».
struct CommunityDeckDetailView: View {
    let deck: CommunityDeck
    /// Возвращает true, если установка прошла успешно.
    var onAdd: () -> Bool
    @Environment(\.dismiss) private var dismiss
    @State private var added = false
    @State private var failed = false

    var body: some View {
        VStack(spacing: 0) {
            SheetHandleHeader(title: "Deck") { dismiss() }
            ScrollView {
                VStack(spacing: DS.Spacing.l) {
                    Image(systemName: deck.symbol)
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 72, height: 72)
                        .background(deck.tint, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                    Text(deck.title)
                        .font(.dsScreenTitle)
                        .foregroundStyle(Color.dsTextPrimary)
                        .multilineTextAlignment(.center)

                    HStack(spacing: DS.Spacing.l) {
                        stat(String(format: "%.1f", deck.rating), "Rating", "star.fill")
                        stat("\(deck.studiers)", "Studiers", "graduationcap.fill")
                        stat("\(deck.cardCount)", "Cards", "rectangle.on.rectangle")
                    }

                    Text(deck.summary)
                        .font(.dsBody)
                        .foregroundStyle(Color.dsTextSecondary)
                        .multilineTextAlignment(.center)

                    Button {
                        failed = false
                        if onAdd() {
                            withAnimation(DS.Motion.snappy) { added = true }
                        } else {
                            withAnimation(DS.Motion.snappy) { failed = true }
                        }
                    } label: {
                        Label(added ? "Added to your decks" : "Add to my decks",
                              systemImage: added ? "checkmark" : "square.and.arrow.down")
                            .font(.system(size: 17, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, DS.Spacing.s)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(added ? .dsLearning : .dsAccent)
                    .disabled(added)

                    if failed {
                        Text("Couldn’t add this deck. Please try again.")
                            .font(.dsCaption)
                            .foregroundStyle(Color.dsError)
                            .multilineTextAlignment(.center)
                    } else {
                        Text("The full deck is installed on your device and works offline. Your study progress starts fresh.")
                            .font(.dsCaption)
                            .foregroundStyle(Color.dsTextTertiary)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(DS.Spacing.l)
            }
        }
        .background(Color.dsBackground)
        .presentationDetents([.medium, .large])
        .presentationBackground(.thinMaterial)
    }

    private func stat(_ value: String, _ title: String, _ symbol: String) -> some View {
        VStack(spacing: 4) {
            Label(value, systemImage: symbol)
                .font(.dsStatNumber)
                .foregroundStyle(Color.dsTextPrimary)
                .labelStyle(.titleAndIcon)
            Text(title).font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
        }
        .frame(maxWidth: .infinity)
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
