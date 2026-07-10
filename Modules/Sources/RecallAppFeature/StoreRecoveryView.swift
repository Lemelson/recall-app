import SwiftUI
import RecallDesignSystem

/// Выбор пользователя на recovery-экране.
enum StoreRecoveryChoice {
    case retry
    case reset
    case continueInMemory
}

/// Блокирующий экран «база не открылась». Ничего не делает молча:
/// пересоздание стора и работа без сохранения — только по явному выбору.
struct StoreRecoveryView: View {
    let error: any Error
    let onChoice: (StoreRecoveryChoice) -> Void

    @State private var confirmingReset = false

    var body: some View {
        VStack(spacing: DS.Spacing.l) {
            Spacer()

            Image(systemName: "externaldrive.badge.exclamationmark")
                .font(.system(size: 52, weight: .medium))
                .foregroundStyle(Color.dsError)

            Text("Your data could not be opened")
                .font(.dsScreenTitle)
                .foregroundStyle(Color.dsTextPrimary)
                .multilineTextAlignment(.center)

            Text("Recall couldn't open its database. Your decks are still on this device — nothing has been deleted. You can try again, or reset the database if the problem persists.")
                .font(.dsBody)
                .foregroundStyle(Color.dsTextSecondary)
                .multilineTextAlignment(.center)

            Text(error.localizedDescription)
                .font(.dsCaption)
                .foregroundStyle(Color.dsTextTertiary)
                .multilineTextAlignment(.center)
                .textSelection(.enabled)

            Spacer()

            VStack(spacing: DS.Spacing.s) {
                PrimaryActionButton("Try again", systemImage: "arrow.clockwise") {
                    onChoice(.retry)
                }

                Button(role: .destructive) {
                    confirmingReset = true
                } label: {
                    Text("Reset data…")
                        .font(.system(size: 17, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, DS.Spacing.s)
                }
                .buttonStyle(.glass)
                .tint(.dsError)

                Button {
                    onChoice(.continueInMemory)
                } label: {
                    Text("Continue without saving")
                        .font(.dsBody)
                        .foregroundStyle(Color.dsTextSecondary)
                        .padding(.vertical, DS.Spacing.xs)
                }
                .buttonStyle(.plain)

                Text("“Continue without saving” opens a temporary empty workspace. Changes made there are lost when the app closes.")
                    .font(.dsCaption)
                    .foregroundStyle(Color.dsTextTertiary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(DS.Spacing.xl)
        .recallScreenBackground()
        .alert("Reset all data?", isPresented: $confirmingReset) {
            Button("Reset and erase everything", role: .destructive) {
                onChoice(.reset)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This permanently deletes the database with all decks, cards and progress on this device, then starts fresh. This cannot be undone.")
        }
    }
}
