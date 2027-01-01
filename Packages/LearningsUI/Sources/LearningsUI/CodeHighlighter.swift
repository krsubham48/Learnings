import SwiftUI

/// Light highlighting for the languages lessons use most. Anything else stays plain.
enum CodeHighlighter {
    enum Kind { case keyword, string, comment }

    struct Piece {
        var range: Range<String.Index>
        var kind: Kind
    }

    static func pieces(_ code: String, language: String) -> [Piece] {
        guard let rules = rules(for: language.lowercased()) else { return [] }
        // One pattern with one group per kind: whichever starts first wins, so a # inside quotes is not a comment.
        let pattern = "(\(rules.string))|(\(rules.comment))|(\(rules.keyword))"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines]) else { return [] }
        return regex.matches(in: code, range: NSRange(code.startIndex..., in: code)).compactMap { match in
            for (group, kind) in [(1, Kind.string), (2, .comment), (3, .keyword)] {
                if let range = Range(match.range(at: group), in: code) { return Piece(range: range, kind: kind) }
            }
            return nil
        }
    }

    private static func rules(for language: String) -> (string: String, comment: String, keyword: String)? {
        let quoted = #""(?:\\.|[^"\\\n])*"|'[^'\n]*'"#
        let hash = #"(?<!\S)#.*$"#
        let never = #"(?!)"#
        return switch language {
        case "dockerfile", "docker":
            (quoted, hash, #"^\s*(?:FROM|RUN|CMD|COPY|ADD|ENV|ARG|WORKDIR|EXPOSE|ENTRYPOINT|USER|VOLUME|LABEL|HEALTHCHECK|SHELL|STOPSIGNAL|ONBUILD)\b|\bAS\b"#)
        case "bash", "sh", "shell", "zsh":
            (quoted, hash, #"\b(?:if|then|else|elif|fi|for|while|do|done|case|esac|in|function|export|sudo)\b"#)
        case "yaml", "yml":
            (quoted, hash, #"(?<=^|\s|-)[\w./-]+:(?=\s|$)"#)
        case "json":
            (#""(?:\\.|[^"\\\n])*""#, never, #"\b(?:true|false|null)\b"#)
        default:
            nil
        }
    }

    static func styled(_ code: String, language: String) -> AttributedString {
        var text = AttributedString(code)
        for piece in pieces(code, language: language) {
            guard let range = Range(piece.range, in: text) else { continue }
            text[range].foregroundColor = switch piece.kind {
            case .keyword: Shade.accent.color
            case .string: Shade(light: 0x15803D, dark: 0x86EFAC).color
            case .comment: Color.secondary
            }
        }
        return text
    }
}

extension Range where Bound == AttributedString.Index {
    fileprivate init?(_ range: Range<String.Index>, in text: AttributedString) {
        guard let lower = AttributedString.Index(range.lowerBound, within: text),
              let upper = AttributedString.Index(range.upperBound, within: text) else { return nil }
        self = lower..<upper
    }
}
