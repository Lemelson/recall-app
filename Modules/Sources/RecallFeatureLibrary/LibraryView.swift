import SwiftUI
import RecallDesignSystem

/// Библиотека сообщества (фаза 3). Навигационный слот и каркас экрана заложены сразу;
/// каталог/скачивание/рейтинги подключаются поверх без изменения навигации.
public struct LibraryView: View {
    @State private var search = ""

    public init() {}

    private let categories = ["Law", "Geography", "Math", "Languages", "Medicine", "History"]

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.l) {
                    Text("Explore decks shared by the community")
                        .font(.dsBody).foregroundStyle(Color.dsTextSecondary)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: DS.Spacing.s) {
                            ForEach(categories, id: \.self) { category in
                                Text(category)
                                    .font(.dsCaption).foregroundStyle(Color.dsTextPrimary)
                                    .padding(.horizontal, DS.Spacing.m).padding(.vertical, DS.Spacing.s)
                                    .background(Color.dsSurfaceElevated, in: Capsule())
                            }
                        }
                    }

                    ContentUnavailableView {
                        Label("Community library", systemImage: "books.vertical")
                    } description: {
                        Text("Ready-made decks from the community are coming soon. The screen and data model are already wired for it.")
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, DS.Spacing.xl)
                }
                .padding(DS.Spacing.m)
            }
            .recallScreenBackground()
            .largeNavTitle("Library")
            .searchable(text: $search, prompt: "Search decks")
        }
    }
}
