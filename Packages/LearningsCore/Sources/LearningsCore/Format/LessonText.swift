import Foundation

/// Lesson text is a line of Markdown. The reader and the checks read it here, so a check can't miss a link that the reader makes.
public enum LessonText {
    public static func parse(_ markdown: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: markdown, options: options)) ?? AttributedString(markdown)
    }

    /// Addresses someone could click, and those behind other words. A plain `http://localhost` is only text.
    public static func links(in markdown: String) -> [URL] {
        let text = parse(markdown)
        return text.runs.compactMap { run in
            guard let link = run.link, link.isWeb || !link.absoluteString.contains(String(text[run.range].characters)) else { return nil }
            return link
        }
    }

    /// The same text without links that `isKnown` refuses. Their words stay, unless they are an address themselves.
    public static func removingLinks(from markdown: String, unless isKnown: (URL) -> Bool) -> String {
        guard links(in: markdown).contains(where: { !isKnown($0) }) else { return markdown }
        let text = parse(markdown)
        return text.runs.map { run in
            let words = String(text[run.range].characters), intent = run.inlinePresentationIntent ?? []
            if intent.contains(.code) { return "`\(words)`" }
            var result = words
            if let link = run.link {
                result = isKnown(link) ? "[\(words)](\(link.absoluteString))" : words.contains("://") || words.contains("www.") ? "(link removed)" : words
            }
            if intent.contains(.stronglyEmphasized) { result = "**\(result)**" }
            if intent.contains(.emphasized) { result = "*\(result)*" }
            return result
        }.joined()
    }
}
