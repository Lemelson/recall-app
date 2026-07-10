import SwiftUI
import RecallDesignSystem

/// Первое знакомство: 3 страницы (метод → создание карточек → обмен).
/// Показывается один раз до табов (флаг hasCompletedOnboarding в RootTabView),
/// пропускается кнопкой Skip — онбординг не должен быть турникетом.
struct OnboardingView: View {
    var onFinish: () -> Void

    @State private var page = 0

    /// Контент страниц отделён от view — правки текста не трогают вёрстку.
    private struct Page: Identifiable {
        let icon: String
        let title: String
        let message: String
        var id: String { title }
    }

    private static let pages: [Page] = [
        Page(
            icon: "brain.head.profile",
            title: "Remember for the long run",
            message: "Recall uses spaced repetition: cards come back right before you'd forget them. A few honest minutes a day beat cramming."
        ),
        Page(
            icon: "square.stack.3d.up",
            title: "Build decks your way",
            message: "Type cards by hand, import from Anki, CSV or Quizlet, extract them from a PDF — or let AI draft cards from any text or voice note."
        ),
        Page(
            icon: "person.2",
            title: "Share what you learn",
            message: "Send decks as files, grab starter decks from the Library, set up a profile and keep your streak going."
        ),
    ]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                if page < Self.pages.count - 1 {
                    Button("Skip") { onFinish() }
                        .font(.dsBody)
                        .foregroundStyle(Color.dsTextSecondary)
                        .padding(DS.Spacing.m)
                }
            }
            // Skip исчезает на последней странице — высота шапки не прыгает.
            .frame(minHeight: 52)

            TabView(selection: $page) {
                ForEach(Array(Self.pages.enumerated()), id: \.element.id) { index, item in
                    pageView(item).tag(index)
                }
            }
            .pagedTabViewStyle()

            dots
                .padding(.vertical, DS.Spacing.l)

            Group {
                if page == Self.pages.count - 1 {
                    PrimaryActionButton("Get started", systemImage: "checkmark") { onFinish() }
                } else {
                    PrimaryActionButton("Continue", systemImage: "arrow.right") {
                        withAnimation(DS.Motion.snappy) { page += 1 }
                    }
                }
            }
            .padding(.horizontal, DS.Spacing.m)
            .padding(.bottom, DS.Spacing.l)
        }
        .recallScreenBackground()
    }

    private func pageView(_ item: Page) -> some View {
        VStack(spacing: DS.Spacing.xl) {
            Spacer(minLength: 0)
            Image(systemName: item.icon)
                .font(.system(size: 56, weight: .semibold))
                .foregroundStyle(Color.dsAccent)
                .accessibilityHidden(true)
            VStack(spacing: DS.Spacing.s) {
                Text(item.title)
                    .font(.dsScreenTitle)
                    .foregroundStyle(Color.dsTextPrimary)
                    .multilineTextAlignment(.center)
                Text(item.message)
                    .font(.dsBody)
                    .foregroundStyle(Color.dsTextSecondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, DS.Spacing.xl)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
    }

    /// Свои точки-индикаторы: системные скрыты (pagedTabViewStyle),
    /// чтобы цвет совпадал с DS-палитрой в обеих темах.
    private var dots: some View {
        HStack(spacing: DS.Spacing.xs) {
            ForEach(Self.pages.indices, id: \.self) { index in
                Circle()
                    .fill(index == page ? Color.dsAccent : Color.dsSeparator)
                    .frame(width: 8, height: 8)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Page \(page + 1) of \(Self.pages.count)")
    }
}

#Preview {
    OnboardingView {}
}
