import SwiftUI
import RecallPersistence
import RecallDesignSystem

/// Выбор темы оформления.
struct AppearanceView: View {
    @Environment(\.modelContext) private var context
    @Bindable var settings: UserSettings

    var body: some View {
        ScrollView {
            VStack(spacing: DS.Spacing.xs) {
                ForEach(AppTheme.allCases) { theme in
                    Button {
                        settings.theme = theme
                        try? context.save()
                    } label: {
                        HStack {
                            Text(theme.title).font(.dsBody).foregroundStyle(Color.dsTextPrimary)
                            Spacer()
                            if settings.theme == theme {
                                Image(systemName: "checkmark").foregroundStyle(Color.dsAccent)
                            }
                        }
                        .recallCard(fill: .dsSurface)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(DS.Spacing.m)
        }
        .recallScreenBackground()
        .inlineNavTitle("Appearance")
    }
}
