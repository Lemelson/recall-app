import Foundation
import Testing
@testable import RecallCore

@Suite("Safe inline Markdown presentation")
struct InlineMarkdownTests {
    @Test("Bold and italic render while whitespace is preserved")
    func emphasisAndWhitespace() {
        let rendered = InlineMarkdown.attributedString(
            from: "  **Важно**\n_пример_  "
        )

        #expect(String(rendered.characters) == "  Важно\nпример  ")
        #expect(rendered.runs.contains { run in
            run.inlinePresentationIntent?.contains(.stronglyEmphasized) == true
        })
        #expect(rendered.runs.contains { run in
            run.inlinePresentationIntent?.contains(.emphasized) == true
        })
    }

    @Test("HTML stays literal and cannot style card content")
    func htmlStaysLiteral() {
        let rendered = InlineMarkdown.attributedString(
            from: "<b>не HTML</b> and **Markdown**"
        )

        #expect(String(rendered.characters) == "<b>не HTML</b> and Markdown")
        #expect(rendered.runs.filter { run in
            run.inlinePresentationIntent?.contains(.stronglyEmphasized) == true
        }.count == 1)
    }

    @Test("Malformed Markdown falls back without losing source text")
    func malformedSourceIsPreserved() {
        let source = "Незакрыто **жирное"

        #expect(
            String(InlineMarkdown.attributedString(from: source).characters)
                == source
        )
    }

    @Test("Links, code, and strikethrough stay literal")
    func unsupportedInlineSyntaxStaysLiteral() {
        let source = "[link](https://example.com) `code` ~~removed~~"
        let rendered = InlineMarkdown.attributedString(from: source)

        #expect(String(rendered.characters) == source)
        #expect(rendered.runs.allSatisfy { $0.link == nil })
    }

    @Test("Images stay literal and never attach remote content")
    func imagesStayLiteral() {
        let source = "![image](https://example.com/a.png)"
        let rendered = InlineMarkdown.attributedString(from: source)

        #expect(String(rendered.characters) == source)
        #expect(rendered.runs.allSatisfy { $0.imageURL == nil })
    }
}
