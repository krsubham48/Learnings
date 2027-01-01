import LearningsCore
import SwiftUI

/// A run of lesson text with bold, italics, `code` and web links.
public struct InlineText: View {
    @Environment(\.readingScale) private var scale
    private let markdown: String
    private let size: CGFloat

    public init(_ markdown: String) {
        self.init(markdown, size: 15)
    }

    init(_ markdown: String, size: CGFloat) {
        self.markdown = markdown
        self.size = size
    }

    public var body: some View {
        Text(Self.styled(markdown, size: size * scale))
            .font(.system(size: size * scale))
            .lineSpacing(size * 0.4 * scale)
            .fixedSize(horizontal: false, vertical: true)
    }

    static func styled(_ markdown: String, size: CGFloat) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        var text = (try? AttributedString(markdown: markdown, options: options)) ?? AttributedString(markdown)
        for run in text.runs {
            if run.inlinePresentationIntent?.contains(.code) == true {
                text[run.range].font = .system(size: size * 0.92, design: .monospaced)
                text[run.range].backgroundColor = Color.primary.opacity(0.08)
            }
            if let link = run.link, !link.isWeb {
                text[run.range].link = nil
            }
        }
        return text
    }
}
