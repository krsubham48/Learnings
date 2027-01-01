import LearningsCore
import SwiftUI

struct CodeView: View {
    var code: CodeBlock

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                CodeHeader(title: code.language, copyText: code.code)
                CodeLines(code: code.code, language: code.language, lit: Set(code.highlight), dimOthers: false)
                    .padding(.bottom, 12)
            }
            .card()
            if let caption = code.caption {
                InlineText(caption, size: 12).foregroundStyle(.secondary)
            }
        }
    }
}

/// Code with line numbers. Long lines scroll sideways inside the box.
struct CodeLines: View {
    @Environment(\.readingScale) private var scale
    var code: String
    var language: String
    var lit: Set<Int>
    var dimOthers: Bool

    var body: some View {
        let lines = code.components(separatedBy: "\n")
        let digits = CGFloat(String(lines.count).count)
        let rows = VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                let isLit = lit.contains(index + 1)
                HStack(spacing: 12) {
                    Text("\(index + 1)")
                        .foregroundStyle(.tertiary)
                        .frame(width: digits * 8 * scale, alignment: .trailing)
                        .accessibilityHidden(true)
                    Text(line.isEmpty ? " " : CodeHighlighter.styled(line, language: language))
                        .fixedSize()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background { Rectangle().fill(isLit ? Color.appAccent.opacity(0.14) : .clear) }
                .overlay(alignment: .leading) { Rectangle().fill(isLit ? Color.appAccent : .clear).frame(width: 3) }
                .opacity(dimOthers && !isLit ? 0.4 : 1)
            }
        }
        .reading(.code)
        .textSelection(.enabled)

        // Short code fills the box, so a lit line reaches both edges.
        ViewThatFits(in: .horizontal) {
            rows
            ScrollView(.horizontal) { rows }
        }
    }
}

struct TerminalView: View {
    var entries: [TerminalEntry]

    static func copyText(_ entries: [TerminalEntry]) -> String {
        entries.map(\.command).joined(separator: "\n")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CodeHeader(title: "terminal", copyText: Self.copyText(entries))
            TerminalLines(entries: entries).padding(.bottom, 12)
        }
        .card()
    }
}

struct TerminalLines: View {
    var entries: [TerminalEntry]

    var body: some View {
        ScrollView(.horizontal) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(entries.enumerated()), id: \.offset) { _, entry in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("$").foregroundStyle(.tertiary).accessibilityHidden(true)
                            Text(entry.command).fontWeight(.medium).fixedSize()
                        }
                        if let output = entry.output {
                            Text(output).foregroundStyle(.secondary).fixedSize()
                        }
                    }
                }
            }
            .padding(.horizontal, 14)
            .reading(.code)
            .textSelection(.enabled)
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
    }
}

private struct CodeHeader: View {
    var title: String
    var copyText: String
    @State private var copied = false

    var body: some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Button(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc") {
                Clipboard.copy(copyText)
                copied = true
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .task(id: copied) {
                guard copied, (try? await Task.sleep(for: .seconds(1.5))) != nil else { return }
                copied = false
            }
        }
        .reading(.small)
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }
}

enum Clipboard {
    static func copy(_ text: String) {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #else
        UIPasteboard.general.string = text
        #endif
    }
}
