import Foundation

/// Значение одного поля карточки. В MVP — текст; структура заложена «на вырост»
/// под изображения / аудио / рисунок (фаза 3), чтобы не ломать схему позже.
public struct CardContent: Codable, Sendable, Equatable, Hashable {
    public var text: String

    // На вырост (пока не используются, поэтому опциональные и Codable-совместимые):
    public var imageReference: String?
    public var audioReference: String?
    public var drawingReference: String?

    public init(
        text: String,
        imageReference: String? = nil,
        audioReference: String? = nil,
        drawingReference: String? = nil
    ) {
        self.text = text
        self.imageReference = imageReference
        self.audioReference = audioReference
        self.drawingReference = drawingReference
    }

    public static func text(_ value: String) -> CardContent { CardContent(text: value) }

    public var isEmpty: Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && imageReference == nil && audioReference == nil && drawingReference == nil
    }
}

/// Значения полей карточки, ключ — `FieldDefinition.key`.
public typealias CardFieldValues = [String: CardContent]

public extension CardFieldValues {
    /// Сводный текст указанной стороны (поля через перевод строки) — для превью/списков.
    func renderedText(for face: CardFace) -> String {
        face.fieldKeys
            .compactMap { self[$0]?.text }
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .joined(separator: "\n")
    }
}
