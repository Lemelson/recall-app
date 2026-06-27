import Foundation
import SwiftData
import RecallCore

/// Карточка. Значения полей хранятся по ключам NoteType (гибкий шаблон, не «front/back»).
@Model
public final class Card {
    public var id: UUID = UUID()
    public var createdAt: Date = Date.now
    public var updatedAt: Date = Date.now

    public var noteTypeIDRaw: String = NoteTypeIdentifier.basic.rawValue
    private var fieldValuesData: Data = Data()

    public var tags: [String] = []
    /// «Заморозка» — временно исключить из учёбы (мягко, без потери прогресса).
    public var isFrozen: Bool = false

    public var deck: Deck?

    @Relationship(deleteRule: .cascade, inverse: \ReviewState.card)
    public var reviewStates: [ReviewState] = []

    public init(
        id: UUID = UUID(),
        noteTypeID: NoteTypeIdentifier = .basic,
        fieldValues: CardFieldValues = [:],
        tags: [String] = []
    ) {
        self.id = id
        self.createdAt = .now
        self.updatedAt = .now
        self.noteTypeIDRaw = noteTypeID.rawValue
        self.tags = tags
        self.fieldValues = fieldValues
    }

    // MARK: Типизированные аксессоры

    public var noteTypeID: NoteTypeIdentifier {
        get { NoteTypeIdentifier(noteTypeIDRaw) }
        set { noteTypeIDRaw = newValue.rawValue }
    }

    public var fieldValues: CardFieldValues {
        get { (try? JSONDecoder().decode(CardFieldValues.self, from: fieldValuesData)) ?? [:] }
        set { fieldValuesData = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }

    public var noteType: NoteTypeBlueprint {
        NoteTypeRegistry.shared.blueprintOrBasic(for: noteTypeID)
    }

    // MARK: Производные представления для списков

    public var frontPreview: String { fieldValues.renderedText(for: noteType.front) }
    public var backPreview: String { fieldValues.renderedText(for: noteType.back) }

    /// Заголовок карточки в списке (первое непустое поле).
    public var listTitle: String {
        let front = frontPreview.trimmingCharacters(in: .whitespacesAndNewlines)
        return front.isEmpty ? backPreview : front
    }
}
