import SwiftUI
import RecallCore
import RecallDesignSystem

/// Рендерит поля по шаблону NoteType. Один компонент обслуживает и Basic (Front/Back),
/// и языковые шаблоны (Кириллица/Latinica/Произношение) — без захардкоженных сторон.
public struct CardFieldsEditor: View {
    let blueprint: NoteTypeBlueprint
    @Binding var values: [String: String]
    var focus: FocusState<String?>.Binding
    /// nil — редактор без секции тегов (вызовы, где теги не редактируются).
    var tags: Binding<[String]>?

    public init(
        blueprint: NoteTypeBlueprint,
        values: Binding<[String: String]>,
        focus: FocusState<String?>.Binding,
        tags: Binding<[String]>? = nil
    ) {
        self.blueprint = blueprint
        self._values = values
        self.focus = focus
        self.tags = tags
    }

    public var body: some View {
        VStack(spacing: DS.Spacing.m) {
            ForEach(blueprint.fields) { field in
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text(field.displayName)
                        .font(.dsCaption)
                        .foregroundStyle(Color.dsTextSecondary)

                    TextField(field.placeholder ?? "Enter text here", text: binding(for: field.key), axis: .vertical)
                        .font(.dsBody)
                        .foregroundStyle(Color.dsTextPrimary)
                        .lineLimit(1...6)
                        .focused(focus, equals: field.key)
                        .submitLabel(.next)
                        .recallCard(fill: .dsSurfaceElevated, cornerRadius: DS.Radius.control)
                }
            }

            formattingHelp

            if let tags {
                TagChipsEditor(tags: tags)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func binding(for key: String) -> Binding<String> {
        Binding(
            get: { values[key] ?? "" },
            set: { values[key] = $0 }
        )
    }

    private var formattingHelp: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                formattingExample(
                    source: "**Bold**",
                    instruction: "Type **text**"
                )
                formattingExample(
                    source: "_Italic_",
                    instruction: "Type _text_"
                )
                Label(
                    "HTML is shown as plain text.",
                    systemImage: "chevron.left.forwardslash.chevron.right"
                )
                .font(.dsCaption)
                .foregroundStyle(Color.dsTextSecondary)
            }
            .padding(.top, DS.Spacing.xs)
        } label: {
            Label("Text formatting", systemImage: "textformat")
                .font(.dsCaption)
                .foregroundStyle(Color.dsTextSecondary)
        }
        .tint(.dsTextSecondary)
        .accessibilityHint("Shows how to enter bold and italic text.")
    }

    private func formattingExample(source: String, instruction: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.s) {
            Text(InlineMarkdown.attributedString(from: source))
                .font(.dsBody)
                .foregroundStyle(Color.dsTextPrimary)
            Text(instruction)
                .font(.dsCaption.monospaced())
                .foregroundStyle(Color.dsTextSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}
