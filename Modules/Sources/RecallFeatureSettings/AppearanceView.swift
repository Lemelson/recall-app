import SwiftUI
import RecallPersistence
import RecallDesignSystem

/// Выбор темы оформления.
struct AppearanceView: View {
    @Environment(\.modelContext) private var context
    @Bindable var settings: UserSettings
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            VStack(spacing: DS.Spacing.xs) {
                ForEach(AppTheme.allCases) { theme in
                    Button {
                        settings.theme = theme
                        do {
                            try context.save()
                        } catch {
                            context.rollback()
                            errorMessage = "The appearance preference was not saved. \(error.localizedDescription)"
                        }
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
        .alert("Couldn’t save appearance", isPresented: errorPresented) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "Please try again.")
        }
    }

    private var errorPresented: Binding<Bool> {
        Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
    }
}
