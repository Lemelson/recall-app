import SwiftUI
import RecallDesignSystem

/// Built-in policy, terms and help remain readable offline. Verified third-party
/// policies can still be opened from the relevant section.
struct LegalDocumentView: View {
    let title: String
    let sections: [DocSection]

    struct DocSection: Identifiable {
        let id = UUID()
        let heading: String
        let body: String
        var linkTitle: String? = nil
        var linkURL: URL? = nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.l) {
                ForEach(sections) { section in
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        if !section.heading.isEmpty {
                            Text(section.heading)
                                .font(.dsSectionTitle)
                                .foregroundStyle(Color.dsTextPrimary)
                        }
                        Text(section.body)
                            .font(.dsBody)
                            .foregroundStyle(Color.dsTextSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if let linkTitle = section.linkTitle,
                           let linkURL = section.linkURL {
                            Link(destination: linkURL) {
                                Label(linkTitle, systemImage: "arrow.up.right.square")
                                    .font(.dsBody.weight(.semibold))
                            }
                            .accessibilityHint("Opens in your browser")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(DS.Spacing.m)
            .padding(.bottom, DS.Spacing.xl)
        }
        .recallScreenBackground()
        .inlineNavTitle(title)
    }
}

extension LegalDocumentView {
    /// Mirrors the actual local, AI, sharing and optional community data flows.
    static var privacy: LegalDocumentView {
        LegalDocumentView(title: "Privacy Policy", sections: [
            .init(heading: "", body: "Effective August 8, 2026. Recall is offline-first, but some features send data to services you choose to use. This policy explains those cases."),
            .init(heading: "Stored on your device", body: "Decks, cards, study history, settings, AI usage counters and an optional offline profile are stored in the app’s local database. A personal OpenRouter key and, in builds with cloud accounts, the account session are stored in Apple’s Keychain."),
            .init(
                heading: "AI features",
                body: "When you start AI card generation, Recall sends your instructions, source text and requested card structure to OpenRouter. When you start dictation, Recall sends the recorded audio. Recall requests only Zero Data Retention endpoints and denies providers that collect request data; a request fails when no compatible endpoint exists. Do not submit sensitive personal information. These requests happen only when you use an AI feature.",
                linkTitle: "Read OpenRouter’s privacy policy",
                linkURL: URL(string: "https://openrouter.ai/privacy/")
            ),
            .init(heading: "Notifications", body: "If you enable study reminders, they are scheduled locally on your device. No reminder data is sent anywhere."),
            .init(heading: "File sharing", body: "When you export a deck, Recall creates a file containing the selected deck and cards. The destination you choose in Apple’s share sheet receives that file. Recall does not upload file exports automatically."),
            .init(heading: "Deck codes and community", body: "If the build is connected to a community service, creating a short deck code uploads the selected deck and cards so anyone with the exact code can import a copy. Publishing uploads the selected deck, cards and profile attribution to the community catalog. Account features can also send your email, public profile, ratings, comments and streak activity to the configured Supabase service."),
            .init(heading: "Deleting data", body: "“Delete local data” in Settings removes Recall data, saved keys and the saved account session from this device. It does not delete exported files, device backups or a cloud account. To delete a cloud account and its associated community data, open Profile and choose “Delete account.” Data already copied by another person cannot be recalled."),
        ])
    }

    static var terms: LegalDocumentView {
        LegalDocumentView(title: "Terms of Use", sections: [
            .init(heading: "", body: "Effective August 8, 2026. By using Recall you agree to these terms."),
            .init(heading: "Your content", body: "You own the decks and cards you create. You are responsible for the content you import, generate and share, and for having the right to use it."),
            .init(heading: "Acceptable use", body: "Don’t use Recall to create or distribute unlawful, infringing or harmful content, and don’t attempt to disrupt the app or its AI provider."),
            .init(heading: "AI output", body: "AI-generated cards may contain mistakes. Always review generated content before relying on it, especially for medical, legal or safety-critical topics."),
            .init(heading: "Third-party services", body: "AI, cloud-account and community features depend on third-party services and their terms. Availability, model output and network access are not guaranteed."),
            .init(heading: "Back up important decks", body: "Device data can be lost if the app or device is erased. Export important decks and keep the files somewhere you control."),
            .init(heading: "Changes", body: "We may update these terms as the app evolves. Continued use after an update means you accept the revised terms."),
        ])
    }

    static var help: LegalDocumentView {
        LegalDocumentView(title: "Help", sections: [
            .init(heading: "Getting started", body: "Create a deck from the Home tab, then add cards manually, by importing (CSV, Anki .apkg, PDF or a shared deck), or with AI. Tap “Study cards” to begin a session."),
            .init(heading: "How scheduling works", body: "Each card is scheduled with spaced repetition. Rate how well you recalled it (Again / Hard / Good / Easy) and Recall picks the next review date. Pick an algorithm per deck from the deck’s detail screen."),
            .init(heading: "Studying", body: "Tap a card to reveal the answer, then choose a rating. Swipe to answer quickly, and use Undo if you mis-tapped. Cards on short learning steps come back later in the same session."),
            .init(heading: "Importing", body: "Use “Add cards → Import” to bring in CSV/TSV files, Anki packages, PDFs or shared .recalldeck files. Excel exports in other encodings are handled automatically."),
            .init(heading: "Profiles and community", body: "Without a configured community service, profiles and published-library activity stay on this device. In a connected build, sign-in, publishing, ratings, comments and streak activity use the community service. Delete a cloud account from Profile."),
            .init(heading: "AI and dictation", body: "AI features require an OpenRouter key. Recall sends the source text or recorded audio to OpenRouter only after you start generation or dictation. Review generated cards before studying them."),
            .init(heading: "Sharing and backups", body: "Use a .recalldeck file for a backup you control. A short deck code uploads a copy to the configured sharing service; anyone with the exact code can import it."),
            .init(heading: "Reminders", body: "Turn on daily reminders in Settings and pick a time to keep your streak alive."),
            .init(heading: "Deleting data", body: "Settings → Delete local data clears data and saved credentials from this device. It does not delete a cloud account; use Profile → Delete account for that."),
        ])
    }
}
