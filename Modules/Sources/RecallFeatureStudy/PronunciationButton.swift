import SwiftUI
import RecallDesignSystem

struct PronunciationButton: View {
    let isAvailable: Bool
    let action: () -> Void

    var body: some View {
        Button("Listen", systemImage: "speaker.wave.2.fill", action: action)
            .font(.system(.subheadline, weight: .semibold))
            .buttonStyle(.glass)
            .tint(.dsAccent)
            .disabled(!isAvailable)
            .accessibilityHint(isAvailable
                ? "Speaks with the best available Serbian-compatible system voice."
                : "Install a compatible system voice in iPhone settings to enable pronunciation.")
    }
}
