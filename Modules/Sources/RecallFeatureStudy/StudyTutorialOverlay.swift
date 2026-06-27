import SwiftUI
import RecallCore
import RecallDesignSystem

/// Коачмарк первого запуска учёбы — объясняет интервальное повторение.
/// Показывается поверх сессии один раз (флаг в AppStorage), закрывается крестиком,
/// тапом по фону или кнопкой «Got it».
struct StudyTutorialOverlay: View {
    var onDismiss: () -> Void

    /// Демо-интервалы для иллюстрации 4 кнопок (как в референсе).
    private let demoIntervals: [Rating: String] = [
        .again: "1m", .hard: "8m", .good: "15m", .easy: "4d"
    ]

    var body: some View {
        ZStack {
            Color.dsBackground.opacity(0.98).ignoresSafeArea()
                .onTapGesture(perform: onDismiss)

            VStack(spacing: 0) {
                header
                Spacer(minLength: 0)
                tutorialCard
                Spacer(minLength: 0)
                ratingPreview
            }
        }
    }

    private var header: some View {
        HStack {
            Button(action: onDismiss) {
                Image(systemName: "xmark").font(.system(size: 16, weight: .semibold))
                    .frame(width: 40, height: 40)
            }
            .buttonStyle(.glass)
            .tint(.dsTextSecondary)
            Spacer()
        }
        .foregroundStyle(Color.dsTextPrimary)
        .padding(.horizontal, DS.Spacing.m)
        .padding(.top, DS.Spacing.s)
    }

    private var tutorialCard: some View {
        VStack(spacing: DS.Spacing.l) {
            Text("Quick tutorial")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.dsAccent)
                .padding(.horizontal, DS.Spacing.m)
                .padding(.vertical, 8)
                .background(Color.dsAccent.opacity(0.16), in: Capsule())

            Text("What is Spaced repetition?")
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(Color.dsTextPrimary)
                .multilineTextAlignment(.center)

            Divider().overlay(Color.dsSeparator)

            Text("Spaced repetition means practicing things you've learned again and again with smart intervals.")
                .font(.dsBody).foregroundStyle(Color.dsTextPrimary)
                .multilineTextAlignment(.center)

            Text("\(Text("4 buttons below appear after each card to ").foregroundStyle(Color.dsTextPrimary))\(Text("rate your understanding of material.").foregroundStyle(Color.dsAccent))")
            .font(.dsBody)
            .multilineTextAlignment(.center)

            diagram

            Button(action: onDismiss) {
                Text("Got it")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, DS.Spacing.s)
            }
            .buttonStyle(.glassProminent)
            .tint(.dsAccent)
            .padding(.top, DS.Spacing.s)
        }
        .padding(DS.Spacing.xl)
        .background(Color.dsSurface, in: RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
        .padding(.horizontal, DS.Spacing.m)
    }

    /// Easy 1d ╌╌▶ Time for next card review.
    private var diagram: some View {
        HStack(spacing: DS.Spacing.s) {
            VStack(spacing: 2) {
                Text("Easy").font(.system(size: 20, weight: .bold)).foregroundStyle(Color.dsAccent)
                Text("1d").font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
            }
            .padding(.horizontal, DS.Spacing.l)
            .padding(.vertical, DS.Spacing.m)
            .background(Color.dsAccent.opacity(0.14), in: RoundedRectangle(cornerRadius: DS.Radius.control, style: .continuous))

            Image(systemName: "arrow.right")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Color.dsAccent)

            Text("\(Text("Time ").foregroundStyle(Color.dsAccent))\(Text("for next card review").foregroundStyle(Color.dsTextPrimary))")
            .font(.system(size: 17, weight: .semibold))
            .multilineTextAlignment(.leading)
            .padding(.horizontal, DS.Spacing.m)
            .padding(.vertical, DS.Spacing.m)
            .background(Color.dsSurfaceElevated, in: RoundedRectangle(cornerRadius: DS.Radius.control, style: .continuous))
        }
        .padding(.vertical, DS.Spacing.s)
    }

    private var ratingPreview: some View {
        VStack(spacing: DS.Spacing.m) {
            Text("\(Text("Rate your understanding ").foregroundStyle(Color.dsAccent))\(Text("of the card").foregroundStyle(Color.dsTextPrimary))")
            .font(.system(size: 17, weight: .semibold))

            Image(systemName: "hand.point.up.fill")
                .font(.system(size: 26))
                .foregroundStyle(Color.dsAccent)
                .rotationEffect(.degrees(180))

            GlassEffectContainer(spacing: DS.Spacing.s) {
                HStack(spacing: DS.Spacing.s) {
                    ForEach(Rating.allCases) { rating in
                        VStack(spacing: 2) {
                            Text(rating.title).font(.system(size: 15, weight: .semibold))
                            Text(demoIntervals[rating] ?? "")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(Color.dsTextSecondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, DS.Spacing.s)
                        .glassEffect(.regular.tint(rating.color.opacity(0.5)), in: .rect(cornerRadius: DS.Radius.control))
                    }
                }
            }
        }
        .padding(.horizontal, DS.Spacing.m)
        .padding(.bottom, DS.Spacing.l)
    }
}
