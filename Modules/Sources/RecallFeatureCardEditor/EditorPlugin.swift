import SwiftUI
import RecallDesignSystem

/// Слот тулбара редактора. Премиум/AI-инструменты заложены архитектурно сразу,
/// реализация (вставка изображения, рисунок, OCR, AI Builder) — фазы 2-3.
public struct EditorPlugin: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let systemImage: String
    public let isPremium: Bool
    public let isAI: Bool

    public init(id: String, title: String, systemImage: String, isPremium: Bool = false, isAI: Bool = false) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
        self.isPremium = isPremium
        self.isAI = isAI
    }

    public static let editorSet: [EditorPlugin] = [
        EditorPlugin(id: "ai", title: "AI Builder", systemImage: "sparkles", isAI: true),
        EditorPlugin(id: "image", title: "Image", systemImage: "photo", isPremium: true),
        EditorPlugin(id: "draw", title: "Drawing", systemImage: "scribble.variable"),
        EditorPlugin(id: "crop", title: "Snip", systemImage: "dashed.rectangle"),
        EditorPlugin(id: "image-ai", title: "AI Image", systemImage: "photo.badge.plus", isPremium: true),
        EditorPlugin(id: "audio", title: "Audio", systemImage: "speaker.wave.2", isPremium: true),
        EditorPlugin(id: "ocr", title: "Scan", systemImage: "text.viewfinder"),
    ]
}

/// Стеклянная кнопка инструмента в тулбаре над клавиатурой.
struct EditorPluginButton: View {
    let plugin: EditorPlugin
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if plugin.isAI {
                    HStack(spacing: DS.Spacing.xxs) {
                        Image(systemName: plugin.systemImage)
                        Text(plugin.title).font(.system(size: 14, weight: .semibold))
                    }
                    .padding(.horizontal, DS.Spacing.s)
                    .frame(height: 36)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(
                                LinearGradient(colors: [.purple, .pink, .orange], startPoint: .leading, endPoint: .trailing),
                                lineWidth: 1.5
                            )
                    )
                } else {
                    Image(systemName: plugin.systemImage)
                        .frame(width: 38, height: 36)
                        .overlay(alignment: .topTrailing) {
                            if plugin.isPremium {
                                Image(systemName: "lock.fill")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(3)
                                    .background(Color.purple, in: Circle())
                                    .offset(x: 4, y: -4)
                            }
                        }
                }
            }
            .font(.system(size: 16, weight: .medium))
            .foregroundStyle(Color.dsTextPrimary)
        }
    }
}
