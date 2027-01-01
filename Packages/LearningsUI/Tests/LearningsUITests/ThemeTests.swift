import AppKit
@testable import LearningsCore
import SwiftUI
import Testing
@testable import LearningsUI

@MainActor @Suite struct ThemeTests {
    /// WCAG contrast between two colours.
    static func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        func luminance(_ hex: UInt32) -> Double {
            let parts = [16, 8, 0].map { shift -> Double in
                let c = Double((hex >> UInt32(shift)) & 0xFF) / 255
                return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * parts[0] + 0.7152 * parts[1] + 0.0722 * parts[2]
        }
        let (x, y) = (luminance(a), luminance(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    @Test(arguments: Tone.allCases.map(\.shade) + [Shade.accent]) func bordersAreVisible(shade: Shade) {
        #expect(Self.contrast(shade.light, 0xFFFFFF) >= 3)
        #expect(Self.contrast(shade.dark, 0x1E1E1E) >= 3)
    }

    @Test func toneColoursAreAllDifferent() {
        #expect(Set(Tone.allCases.map(\.shade.light)).count == Tone.allCases.count)
        #expect(Set(Tone.allCases.map(\.shade.dark)).count == Tone.allCases.count)
        #expect(Tone.allCases.allSatisfy { !$0.meaning.isEmpty })
    }

    @Test func coloursFollowDarkMode() throws {
        let shots = try snapshot(Rectangle().fill(Tone.storage.color).frame(height: 10), "tone", width: 10)
        #expect(shots[.light]!.png != shots[.dark]!.png)
    }

    @Test(arguments: NodeIcon.allCases) func everyIconExists(icon: NodeIcon) {
        #expect(NSImage(systemSymbolName: icon.symbol, accessibilityDescription: nil) != nil, "\(icon.symbol)")
    }

    @Test func inlineCodeStandsOut() {
        let text = InlineText.styled("Run `docker ps` **now**", size: 15)
        let code = text.runs.filter { $0.backgroundColor != nil }.map { String(text[$0.range].characters) }
        #expect(code == ["docker ps"])
    }

    @Test func onlyWebLinksAreKept() {
        let text = InlineText.styled("[ok](https://docs.docker.com) [no](file:///etc/passwd)", size: 15)
        #expect(text.runs.compactMap(\.link).map(\.absoluteString) == ["https://docs.docker.com"])
        #expect(String(text.characters) == "ok no")
    }

    @Test(arguments: [
        ("dockerfile", "FROM nginx # base", ["FROM"], ["# base"]),
        ("bash", "if true; then echo \"hi\"; fi", ["if", "then", "fi"], ["\"hi\""]),
        ("yaml", "kind: Pod # one", ["kind:"], ["# one"]),
        ("json", #"{"a": true}"#, ["true"], [#""a""#]),
        ("cobol", "FROM \"x\"", [], []),
    ]) func codeIsHighlighted(language: String, code: String, keywords: [String], others: [String]) {
        let pieces = CodeHighlighter.pieces(code, language: language)
        #expect(pieces.filter { $0.kind == .keyword }.map { String(code[$0.range]) } == keywords)
        #expect(pieces.filter { $0.kind != .keyword }.map { String(code[$0.range]) } == others)
    }
}
