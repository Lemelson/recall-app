import SwiftUI
import SwiftData
import RecallPersistence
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
/// Уже установленные (по sourceLibraryID) помечаются бейджем «Installed»,
/// а установка становится второстепенным «Add again» — без двойных копий по ошибке.
struct CommunityDeckDetailView: View {
    let deck: CommunityDeck
    /// Возвращает true, если установка прошла успешно.
    var onAdd: () -> Bool
    @Environment(\.dismiss) private var dismiss
    @State private var added = false
    @State private var failed = false

    /// Локальные колоды, установленные из этой записи каталога.
    @Query private var installedCopies: [Deck]

    init(deck: CommunityDeck, onAdd: @escaping () -> Bool) {
        self.deck = deck
        self.onAdd = onAdd
        let id = deck.id
        _installedCopies = Query(filter: #Predicate<Deck> { $0.sourceLibraryID == id })
    }

    private var isInstalled: Bool { !installedCopies.isEmpty }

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

                    VStack(spacing: DS.Spacing.xs) {
                        Text(deck.title)
                            .font(.dsScreenTitle)
                            .foregroundStyle(Color.dsTextPrimary)
                            .multilineTextAlignment(.center)
                        if isInstalled {
                            Label("Installed", systemImage: "checkmark.seal.fill")
                                .font(.dsCaption)
                                .foregroundStyle(Color.dsLearning)
                                .padding(.horizontal, DS.Spacing.s)
                                .padding(.vertical, 5)
                                .background(Color.dsLearning.opacity(0.14), in: Capsule())
                        }
                    }

                    HStack(spacing: DS.Spacing.l) {
                        stat(String(format: "%.1f", deck.rating), "Rating", "star.fill")
                        stat("\(deck.studiers)", "Studiers", "graduationcap.fill")
                        stat("\(deck.cardCount)", "Cards", "rectangle.on.rectangle")
                    }

                    Text(deck.summary)
                        .font(.dsBody)
                        .foregroundStyle(Color.dsTextSecondary)
                        .multilineTextAlignment(.center)

                    installButton

                    if failed {
                        Text("Couldn’t add this deck. Please try again.")
                            .font(.dsCaption)
                            .foregroundStyle(Color.dsError)
                            .multilineTextAlignment(.center)
                    } else if isInstalled && !added {
                        Text("You already have this deck. Adding again installs a separate copy with fresh progress.")
                            .font(.dsCaption)
                            .foregroundStyle(Color.dsTextTertiary)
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

    /// Установленной колоде — второстепенная кнопка «Add again» вместо
    /// второго идентичного «Add to my decks».
    private var installButton: some View {
        Button {
            failed = false
            if onAdd() {
                withAnimation(DS.Motion.snappy) { added = true }
            } else {
                withAnimation(DS.Motion.snappy) { failed = true }
            }
        } label: {
            Label(buttonTitle, systemImage: buttonIcon)
                .font(.system(size: 17, weight: .semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, DS.Spacing.s)
        }
        .buttonStyle(.glassProminent)
        .tint(added ? .dsLearning : (isInstalled ? .dsTextSecondary : .dsAccent))
        .disabled(added)
    }

    private var buttonTitle: String {
        if added { return "Added to your decks" }
        return isInstalled ? "Add again" : "Add to my decks"
    }

    private var buttonIcon: String {
        if added { return "checkmark" }
        return isInstalled ? "plus.square.on.square" : "square.and.arrow.down"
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
