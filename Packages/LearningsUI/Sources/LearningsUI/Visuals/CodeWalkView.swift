import LearningsCore
import SwiftUI

/// Code with the lines being explained lit up and a note about them.
struct CodeWalkView: View {
    @Environment(\.readingScale) private var scale
    var content: CodeWalkVisual
    var state: VisualState
    var onTap: ((String) -> Void)?

    private var active: [CodeNote] {
        content.notes.filter { state.highlighted.contains($0.id) && state.visible.contains($0.id) }
    }

    var body: some View {
        let lit = Set(active.filter { $0.from <= $0.to }.flatMap { Array($0.from...$0.to) })
        let code = CodeLines(code: content.code, language: content.language, lit: lit, dimOthers: !lit.isEmpty)
            .padding(.vertical, 12)
            .card()
        // Long code gets the full width, with the note underneath.
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 18) {
                code
                notes.frame(width: 200 * scale)
            }
            .frame(minWidth: VisualMetrics.wideFrom)
            VStack(alignment: .leading, spacing: 14) {
                code
                notes
            }
        }
    }

    private var notes: some View {
        ZStack(alignment: .topLeading) {
            ForEach(content.notes) { note in
                let isActive = active.contains(note)
                VStack(alignment: .leading, spacing: 4) {
                    Text(note.from == note.to ? "Line \(note.from)" : "Lines \(note.from) to \(note.to)")
                        .visual(.edge).foregroundStyle(Color.appAccent)
                    InlineText(state.labels[note.id] ?? note.text, size: 13)
                }
                .opacity(isActive ? 1 : 0)
                .accessibilityHidden(!isActive)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}
