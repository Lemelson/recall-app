import SwiftUI
import RecallDesignSystem

/// Одна возможность в списке «What's new».
struct WhatsNewItem: Identifiable {
    let icon: String
    let title: String
    let detail: String
    var id: String { title }
}

/// Релиз: версия → список возможностей. Данные отделены от view: новый релиз —
/// это новая запись в `releases`, RootTabView сравнивает версию с последней
/// увиденной и показывает лист автоматически.
enum WhatsNewCatalog {
    struct Release: Identifiable {
        let version: String
        let items: [WhatsNewItem]
        var id: String { version }
    }

    /// Новые релизы добавляются В НАЧАЛО массива.
    static let releases: [Release] = [
        Release(version: "0.1.0", items: [
            WhatsNewItem(
                icon: "slider.horizontal.3",
                title: "Deck options & algorithm tuning",
                detail: "Daily limits, learning steps and per-deck scheduler settings — SM-2, FSRS or a preset, adjustable any time."
            ),
            WhatsNewItem(
                icon: "tag",
                title: "Tags, search & archive",
                detail: "Tag cards, search and filter them inside a deck, and archive whole decks without losing progress."
            ),
            WhatsNewItem(
                icon: "person.crop.circle",
                title: "Profiles, publishing & leaderboard",
                detail: "Set up an offline profile, publish decks to your Library and check the streak leaderboard. Community server comes later — the app says honestly what's local."
            ),
            WhatsNewItem(
                icon: "square.and.arrow.down",
                title: "Smarter imports & cloze cards",
                detail: "Anki, CSV, Quizlet, PDF and paste imports now warn about skipped rows, and cloze deletions get their own card template."
            ),
            WhatsNewItem(
                icon: "key",
                title: "Your own AI key",
                detail: "Add a personal OpenRouter key in Settings to lift the built-in usage caps. Stored in the Keychain, removable any time."
            ),
            WhatsNewItem(
                icon: "bell",
                title: "Reminders that tell the truth",
                detail: "The daily reminder toggle reflects real notification permissions and turns itself off if access is revoked."
            ),
            WhatsNewItem(
                icon: "tablecells",
                title: "Export your study history",
                detail: "Download every review as CSV from the Progress tab — your data stays yours."
            ),
        ]),
    ]

    /// Элементы для версии приложения; неизвестная версия → последний релиз,
    /// чтобы лист никогда не оказывался пустым.
    static func items(for version: String) -> [WhatsNewItem] {
        releases.first { $0.version == version }?.items ?? releases.first?.items ?? []
    }
}

/// Лист «What's new» — вызывается вручную из Settings и автоматически
/// (раз на версию) из RootTabView.
public struct WhatsNewSheet: View {
    @Environment(\.dismiss) private var dismiss

    private let items = WhatsNewCatalog.items(for: WhatsNewSheet.appVersion)

    public init() {}

    /// Текущая маркетинговая версия — общая точка для листа и трекинга показа.
    public static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.l) {
                    Text("Version \(Self.appVersion)")
                        .font(.dsCaption).foregroundStyle(Color.dsTextTertiary)
                    ForEach(items) { item in
                        HStack(alignment: .top, spacing: DS.Spacing.m) {
                            Image(systemName: item.icon)
                                .font(.system(.body, weight: .semibold))
                                .foregroundStyle(Color.dsAccent)
                                .frame(width: 28)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.title).font(.dsCardTitle).foregroundStyle(Color.dsTextPrimary)
                                Text(item.detail).font(.dsBody).foregroundStyle(Color.dsTextSecondary)
                            }
                        }
                    }
                }
                .padding(DS.Spacing.m)
            }
            .recallScreenBackground()
            .inlineNavTitle("What's new")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
