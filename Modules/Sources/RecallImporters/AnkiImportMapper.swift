import Foundation
import RecallCore

/// Pure mapping rules between an extracted Anki note and a Recall template.
public enum AnkiImportMapper {
    /// Language templates are most useful in both directions; generic and
    /// unknown templates retain the conservative forward-only default.
    public static func defaultReverse(for noteTypeID: NoteTypeIdentifier) -> Bool {
        noteTypeID == .languageTriple || noteTypeID == .serbianTravel
    }

    /// Two-field templates keep Anki's first field on the front and aggregate
    /// every remaining source field on the back. Multi-field templates preserve
    /// the original positional field mapping.
    public static func fieldValues(
        for note: AnkiPackage.ImportedNote,
        destinationFields: [FieldDefinition]
    ) -> [String: String] {
        let source: [String]
        if destinationFields.count == 2 {
            source = [note.front, note.back]
        } else {
            source = note.sourceFields ?? [note.front, note.back]
        }

        var values: [String: String] = [:]
        for (index, field) in destinationFields.enumerated() where index < source.count {
            let text = source[index].trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty {
                values[field.key] = text
            }
        }
        return values
    }
}
