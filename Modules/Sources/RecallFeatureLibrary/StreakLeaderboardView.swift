import SwiftUI
import RecallDesignSystem
import RecallServices
import RecallSocial

/// Лидерборд стриков: реальный стрик пользователя (тот же расчёт, что и на
/// экране Progress) среди демо-записей. Сэмплы явно помечены — до запуска
/// серверного сообщества настоящих соперников нет, и мы этого не скрываем.
struct StreakLeaderboardView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.socialBackend) private var social

    @State private var entries: [LeaderboardEntry] = []
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 0) {
            SheetHandleHeader(title: "Streak leaderboard") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.m) {
                    if let errorMessage {
                        Text(errorMessage)
                            .font(.dsCaption).foregroundStyle(Color.dsError)
                    }

                    VStack(spacing: 0) {
                        ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                            row(rank: index + 1, entry: entry)
                            if entry.id != entries.last?.id {
                                Divider().overlay(Color.dsSeparator)
                            }
                        }
                    }
                    .recallCard(padding: DS.Spacing.m, fill: .dsSurface)

                    if !social.isRemote {
                        Label(
                            "Rows marked “Sample” are examples — the real community leaderboard arrives with the community server. Your streak is real.",
                            systemImage: "info.circle"
                        )
                        .font(.dsCaption)
                        .foregroundStyle(Color.dsTextTertiary)
                    }
                }
                .padding(DS.Spacing.m)
            }
        }
        .background(Color.dsBackground)
        .presentationDetents([.medium, .large])
        .presentationBackground(.thinMaterial)
        .task { await load() }
    }

    private func row(rank: Int, entry: LeaderboardEntry) -> some View {
        HStack(spacing: DS.Spacing.m) {
            Text("#\(rank)")
                .font(.dsStatNumber)
                .foregroundStyle(rank == 1 ? Color.dsAccent : Color.dsTextTertiary)
                .frame(width: 44, alignment: .leading)
            Text(entry.avatarEmoji)
                .font(.system(size: 24))
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.isYou ? "\(entry.displayName) (you)" : entry.displayName)
                    .font(.dsCardTitle)
                    .foregroundStyle(entry.isYou ? Color.dsAccent : Color.dsTextPrimary)
                if entry.isSample {
                    Text("Sample — community coming soon")
                        .font(.dsCaption)
                        .foregroundStyle(Color.dsTextTertiary)
                }
            }
            Spacer()
            Label("\(entry.streakDays)d", systemImage: "flame.fill")
                .font(.dsCardTitle)
                .foregroundStyle(entry.streakDays > 0 ? Color.dsLearning : Color.dsTextTertiary)
        }
        .padding(.vertical, DS.Spacing.s)
    }

    private func load() async {
        do {
            entries = try await social.leaderboard()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
