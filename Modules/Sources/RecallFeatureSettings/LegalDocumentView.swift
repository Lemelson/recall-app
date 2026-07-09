import SwiftUI
import RecallDesignSystem

/// Простые встроенные документы (Политика/Условия/Помощь). Полностью офлайн —
/// не зависят от живого домена, поэтому не превращаются в «битые ссылки» в ревью App Store.
struct LegalDocumentView: View {
    let title: String
    let sections: [DocSection]

    struct DocSection: Identifiable {
        let id = UUID()
        let heading: String
        let body: String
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
    /// Privacy — отражает реальное поведение приложения (offline-first, без аккаунтов,
    /// ключ ИИ и запросы идут напрямую в OpenRouter).
    static var privacy: LegalDocumentView {
        LegalDocumentView(title: "Privacy Policy", sections: [
            .init(heading: "", body: "Recall is built to keep your data on your device. This policy explains what the app stores and what leaves your phone."),
            .init(heading: "What we store", body: "Your decks, cards, study history and settings are stored locally on your device using Apple’s on-device database. We do not run accounts and we do not upload your study data to our servers."),
            .init(heading: "AI features", body: "If you use AI card generation or dictation, the text or audio you submit is sent to our AI provider (OpenRouter) solely to produce the requested cards or transcription. It is not used to identify you. Don’t paste sensitive personal information into AI prompts."),
            .init(heading: "Notifications", body: "If you enable study reminders, they are scheduled locally on your device. No reminder data is sent anywhere."),
            .init(heading: "Deck sharing", body: "When you export or share a deck, only the deck you choose is included in the shared file or code. Nothing is shared automatically."),
            .init(heading: "Contact", body: "Questions about privacy? Reach us from the Help section in Settings."),
        ])
    }

    static var terms: LegalDocumentView {
        LegalDocumentView(title: "Terms of Use", sections: [
            .init(heading: "", body: "By using Recall you agree to these terms."),
            .init(heading: "Your content", body: "You own the decks and cards you create. You are responsible for the content you import, generate and share, and for having the right to use it."),
            .init(heading: "Acceptable use", body: "Don’t use Recall to create or distribute unlawful, infringing or harmful content, and don’t attempt to disrupt the app or its AI provider."),
            .init(heading: "AI output", body: "AI-generated cards may contain mistakes. Always review generated content before relying on it, especially for medical, legal or safety-critical topics."),
            .init(heading: "No warranty", body: "Recall is provided “as is”, without warranties of any kind. We are not liable for lost data — please export important decks as backups."),
            .init(heading: "Changes", body: "We may update these terms as the app evolves. Continued use after an update means you accept the revised terms."),
        ])
    }

    static var help: LegalDocumentView {
        LegalDocumentView(title: "Help", sections: [
            .init(heading: "Getting started", body: "Create a deck from the Home tab, then add cards manually, by importing (CSV, Anki .apkg, PDF or a shared deck), or with AI. Tap “Study cards” to begin a session."),
            .init(heading: "How scheduling works", body: "Each card is scheduled with spaced repetition. Rate how well you recalled it (Again / Hard / Good / Easy) and Recall picks the next review date. Pick an algorithm per deck from the deck’s detail screen."),
            .init(heading: "Studying", body: "Tap a card to reveal the answer, then choose a rating. Swipe to answer quickly, and use Undo if you mis-tapped. Cards on short learning steps come back later in the same session."),
            .init(heading: "Importing", body: "Use “Add cards → Import” to bring in CSV/TSV files, Anki packages, PDFs or shared .recalldeck files. Excel exports in other encodings are handled automatically."),
            .init(heading: "Backups", body: "Recall stores everything on-device. Export decks you care about (deck menu → Share) to keep a backup you can re-import later."),
            .init(heading: "Reminders", body: "Turn on daily reminders in Settings and pick a time to keep your streak alive."),
        ])
    }
}
