import SwiftUI
import RecallCore
import RecallDesignSystem

/// Рендер одной стороны карточки по шаблону NoteType — центрированно, как в референсе.
/// Одно поле → крупный текст; несколько → подписанные строки «Label: value»
/// (как Кириллица / Latinica / Произношение в референсе).
struct CardFaceContentView: View {
    let blueprint: NoteTypeBlueprint
    let values: CardFieldValues
    let face: CardFace
    var isPrompt: Bool = false

    private var nonEmptyKeys: [String] {
        face.fieldKeys.filter { !((values[$0]?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }
    }

    var body: some View {
        if nonEmptyKeys.count <= 1 {
            Text(nonEmptyKeys.first.flatMap { values[$0]?.text } ?? "")
                .font(isPrompt ? .system(size: 28, weight: .bold) : .system(size: 26, weight: .semibold))
                .multilineTextAlignment(.center)
                .foregroundStyle(Color.dsTextPrimary)
                .frame(maxWidth: .infinity)
        } else {
            VStack(spacing: DS.Spacing.s) {
                ForEach(nonEmptyKeys, id: \.self) { key in
                    labeledLine(key)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func labeledLine(_ key: String) -> some View {
        let label = blueprint.field(forKey: key)?.displayName ?? key
        let value = values[key]?.text ?? ""
        return Text("\(Text("\(label): ").foregroundStyle(Color.dsTextSecondary))\(Text(value).foregroundStyle(Color.dsTextPrimary))")
        .font(.system(size: 22, weight: .medium))
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }
}
