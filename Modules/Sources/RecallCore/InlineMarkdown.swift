import Foundation

/// Converts user-authored card text into presentation-only inline Markdown.
///
/// Only inline syntax is interpreted, so card text cannot introduce headings,
/// lists, links with block layout, or other structural content. Whitespace is
/// preserved because it is meaningful in language-learning examples.
public enum InlineMarkdown {
    public static func attributedString(from source: String) -> AttributedString {
        do {
            let rendered = try AttributedString(
                markdown: source,
                options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
            )
            let containsUnsupportedSyntax = rendered.runs.contains { run in
                if run.link != nil || run.imageURL != nil { return true }
                guard let intent = run.inlinePresentationIntent else {
                    return false
                }
                return intent.contains(.code) || intent.contains(.strikethrough)
            }
            return containsUnsupportedSyntax ? AttributedString(source) : rendered
        } catch {
            return AttributedString(source)
        }
    }
}
