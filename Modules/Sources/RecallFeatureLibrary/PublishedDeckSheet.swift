import SwiftUI
import SwiftData
import RecallPersistence
import RecallDesignSystem
import RecallServices
import RecallSharing
import RecallSocial

/// Лист опубликованной колоды: код обмена (если есть), автор, экспорт файлом
/// и снятие с публикации. Открывается тапом по карточке в «Your published decks».
struct PublishedDeckSheet: View {
    let deck: Deck
    @Environment(\.modelContext) private var context
    @Environment(\.haptics) private var haptics
    @Environment(\.dismiss) private var dismiss
    @Environment(\.socialBackend) private var social

    @State private var exported: SharedDeck?
    @State private var unpublishing = false
    @State private var errorMessage: String?

    /// Профили (единственная строка) — для строки автора.
    @Query private var profiles: [UserProfile]

    private var authorName: String? {
        guard let authorID = deck.authorProfileID else { return nil }
        return profiles.first { $0.id == authorID }?.displayName
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetHandleHeader(title: "Published deck") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.m) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(deck.name).font(.dsCardTitle).foregroundStyle(Color.dsTextPrimary)
                        HStack(spacing: DS.Spacing.s) {
                            Label("\(deck.cards.count) cards", systemImage: "rectangle.on.rectangle")
                            if let authorName {
                                Label("By \(authorName)", systemImage: "person")
                            }
                            if let publishedAt = deck.publishedAt {
                                Label { Text(publishedAt, style: .date) } icon: { Image(systemName: "calendar") }
                            }
                        }
                        .font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
                    }

                    if !social.isRemote {
                        Label(
                            "Published locally — visible only to you until the community server launches. Sharing by file or code works now.",
                            systemImage: "info.circle"
                        )
                        .font(.dsCaption)
                        .foregroundStyle(Color.dsTextTertiary)
                    }

                    if let code = deck.shareCode {
                        VStack(spacing: DS.Spacing.xs) {
                            Text(code)
                                .font(.system(size: 32, weight: .bold, design: .monospaced))
                                .foregroundStyle(Color.dsAccent)
                                .frame(maxWidth: .infinity)
                            Text("Anyone can add this deck via Library → Add by code.")
                                .font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
                                .multilineTextAlignment(.center)
                        }
                        .recallCard(fill: .dsSurfaceElevated)
                    }

                    if let exported {
                        ShareLink(
                            item: SharedDeckFile(deck: exported),
                            preview: SharePreview(RecallDeckFile.fileName(for: exported))
                        ) {
                            HStack(spacing: DS.Spacing.m) {
                                Image(systemName: "square.and.arrow.up.fill")
                                    .font(.system(size: 22))
                                    .frame(width: 32)
                                    .foregroundStyle(Color.dsAccent)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Send as a file").font(.dsCardTitle).foregroundStyle(Color.dsTextPrimary)
                                    Text("AirDrop, Messages, any messenger. Opens in Recall on the other device.")
                                        .font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
                                }
                                Spacer(minLength: 0)
                            }
                            .recallCard(fill: .dsSurfaceElevated)
                        }
                        .buttonStyle(.plain)
                        .simultaneousGesture(TapGesture().onEnded { haptics.impact(.light) })
                    }

                    Button(role: .destructive) {
                        unpublish()
                    } label: {
                        Label(unpublishing ? "Unpublishing…" : "Unpublish", systemImage: "square.and.arrow.up.badge.clock")
                            .font(.system(size: 17, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, DS.Spacing.s)
                    }
                    .buttonStyle(.glass)
                    .tint(.dsError)
                    .disabled(unpublishing)

                    if let errorMessage {
                        Text(errorMessage).font(.dsCaption).foregroundStyle(Color.dsError)
                    }
                }
                .padding(DS.Spacing.m)
            }
        }
        .background(Color.dsBackground)
        .presentationDetents([.medium])
        .presentationBackground(.thinMaterial)
        .task { exported = DeckSharingService(context: context).export(deck) }
    }

    private func unpublish() {
        unpublishing = true
        errorMessage = nil
        Task {
            do {
                let service = DeckPublishingService(
                    context: context,
                    social: social,
                    sharing: SharingConfiguration.shared.defaultBackend
                )
                try await service.unpublish(deck)
                haptics.notify(.success)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
                haptics.notify(.error)
            }
            unpublishing = false
        }
    }
}
