import SwiftUI
import SwiftData
import RecallPersistence
import RecallDesignSystem
import RecallServices
import RecallSocial

/// Детальный лист колоды каталога: установка, честные метаданные (автор,
/// «Curated», число карточек), собственная оценка и заметки/комментарии.
/// Уже установленные (по sourceLibraryID) помечаются бейджем «Installed»,
/// а установка становится второстепенным «Add again» — без двойных копий по ошибке.
struct CommunityDeckDetailView: View {
    let deck: CommunityDeck
    /// Возвращает true, если установка прошла успешно.
    var onAdd: () -> Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.socialBackend) private var social
    @Environment(\.haptics) private var haptics
    @State private var added = false
    @State private var failed = false

    @State private var rating = RatingSummary()
    @State private var comments: [SocialComment] = []
    @State private var commentText = ""
    @State private var socialError: String?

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
                        Text("By \(deck.authorName)")
                            .font(.dsCaption)
                            .foregroundStyle(Color.dsTextSecondary)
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
                        stat("\(deck.cardCount)", "Cards", "rectangle.on.rectangle")
                        stat(deck.category, "Category", "square.grid.2x2")
                        if deck.curated {
                            stat("Curated", "By Recall", "checkmark.seal.fill")
                        }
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

                    ratingSection
                    commentsSection

                    if let socialError {
                        Text(socialError)
                            .font(.dsCaption)
                            .foregroundStyle(Color.dsError)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(DS.Spacing.l)
            }
        }
        .background(Color.dsBackground)
        .presentationDetents([.medium, .large])
        .presentationBackground(.thinMaterial)
        .task { await loadSocial() }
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
                .font(.system(.body, weight: .semibold))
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
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.dsTextPrimary)
            Text(value)
                .font(.dsStatNumber)
                .foregroundStyle(Color.dsTextPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .allowsTightening(true)
            Text(title)
                .font(.dsCaption)
                .foregroundStyle(Color.dsTextSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title): \(value)")
    }

    // MARK: Рейтинг

    private var ratingSection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            Text("Your rating")
                .font(.dsCardTitle)
                .foregroundStyle(Color.dsTextPrimary)
            RatingStarsControl(stars: rating.yourStars) { stars in
                rate(stars)
            }
            Text(ratingFootnote)
                .font(.dsCaption)
                .foregroundStyle(Color.dsTextTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .recallCard(fill: .dsSurface)
    }

    private var ratingFootnote: String {
        if social.isRemote {
            return rating.count > 0
                ? String(format: "Community rating: %.1f (%d)", rating.average, rating.count)
                : "No ratings yet — be the first."
        }
        return "Stored only on this device."
    }

    // MARK: Комментарии

    private var commentsSection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            Text(social.isRemote ? "Comments" : "Your notes")
                .font(.dsCardTitle)
                .foregroundStyle(Color.dsTextPrimary)

            HStack(spacing: DS.Spacing.s) {
                TextField(social.isRemote ? "Add a comment" : "Add a note about this deck", text: $commentText, axis: .vertical)
                    .font(.dsBody)
                    .foregroundStyle(Color.dsTextPrimary)
                    .lineLimit(1...4)
                    .padding(.horizontal, DS.Spacing.m)
                    .padding(.vertical, DS.Spacing.s)
                    .background(Color.dsSurfaceElevated, in: RoundedRectangle(cornerRadius: DS.Radius.control, style: .continuous))
                Button {
                    submitComment()
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 28))
                        .foregroundStyle(canSubmitComment ? Color.dsAccent : Color.dsTextTertiary)
                }
                .buttonStyle(.plain)
                .disabled(!canSubmitComment)
                .accessibilityLabel("Post")
            }

            if comments.isEmpty {
                Text(social.isRemote ? "No comments yet." : "No notes yet.")
                    .font(.dsCaption)
                    .foregroundStyle(Color.dsTextTertiary)
            } else {
                ForEach(comments) { comment in
                    commentRow(comment)
                }
            }

            if !social.isRemote {
                Text("Stored only on this device.")
                    .font(.dsCaption)
                    .foregroundStyle(Color.dsTextTertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .recallCard(fill: .dsSurface)
    }

    private func commentRow(_ comment: SocialComment) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(comment.isMine ? "\(comment.authorName) (you)" : comment.authorName)
                    .font(.dsCaption)
                    .foregroundStyle(Color.dsTextSecondary)
                Spacer()
                Text(comment.createdAt, style: .date)
                    .font(.dsCaption)
                    .foregroundStyle(Color.dsTextTertiary)
            }
            Text(comment.text)
                .font(.dsBody)
                .foregroundStyle(Color.dsTextPrimary)
        }
        .padding(.vertical, DS.Spacing.xs)
    }

    private var canSubmitComment: Bool {
        !commentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // MARK: Действия

    private func loadSocial() async {
        do {
            rating = try await social.ratingSummary(deckID: deck.id)
            comments = try await social.comments(deckID: deck.id)
        } catch {
            // Не показываем ошибку на первичной загрузке: секции просто пустые,
            // ошибка всплывёт при попытке действия (rate/comment).
        }
    }

    private func rate(_ stars: Int) {
        socialError = nil
        Task {
            do {
                try await social.rate(deckID: deck.id, stars: stars)
                rating = try await social.ratingSummary(deckID: deck.id)
                haptics.selection()
            } catch {
                socialError = error.localizedDescription
                haptics.notify(.error)
            }
        }
    }

    private func submitComment() {
        let text = commentText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        socialError = nil
        Task {
            do {
                _ = try await social.addComment(deckID: deck.id, text: text)
                comments = try await social.comments(deckID: deck.id)
                commentText = ""
                haptics.notify(.success)
            } catch {
                socialError = error.localizedDescription
                haptics.notify(.error)
            }
        }
    }
}

/// Пять звёзд, тап по звезде ставит оценку 1–5.
struct RatingStarsControl: View {
    let stars: Int?
    var onRate: (Int) -> Void

    var body: some View {
        HStack(spacing: DS.Spacing.s) {
            ForEach(1...5, id: \.self) { value in
                Button {
                    onRate(value)
                } label: {
                    Image(systemName: value <= (stars ?? 0) ? "star.fill" : "star")
                        .font(.system(size: 26))
                        .foregroundStyle(value <= (stars ?? 0) ? Color.dsAccent : Color.dsTextTertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Rate \(value) star\(value == 1 ? "" : "s")")
            }
            if let stars {
                Text("\(stars)/5")
                    .font(.dsCaption)
                    .foregroundStyle(Color.dsTextSecondary)
                    .padding(.leading, DS.Spacing.xs)
            }
        }
    }
}
