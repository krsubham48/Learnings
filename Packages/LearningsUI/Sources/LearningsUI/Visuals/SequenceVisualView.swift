import LearningsCore
import SwiftUI

/// People or programs side by side, with messages between them from top to bottom.
struct SequenceVisualView: View {
    @Environment(\.readingScale) private var scale
    @Environment(\.laterLabels) private var laterLabels
    var content: SequenceVisual
    var state: VisualState
    var onTap: ((String) -> Void)?

    private struct Places {
        var centers: [String: CGFloat] = [:]
        var column: CGFloat = 0
        var header: CGFloat = 0
        /// Where each message's arrow goes, and how high its label is.
        var rows: [(line: CGFloat, label: CGFloat)] = []
        var height: CGFloat = 0
    }

    private nonisolated static func places(_ content: SequenceVisual, _ later: [String: [String]], _ width: CGFloat, _ scale: CGFloat) -> Places {
        var places = Places()
        places.column = width / CGFloat(max(1, content.participants.count))
        for (index, person) in content.participants.enumerated() {
            places.centers[person.id] = places.column * (CGFloat(index) + 0.5)
            let size = textSize(person.label, .label, scale: scale, maxWidth: places.column - 2 * VisualMetrics.boxPadding)
            places.header = max(places.header, size.height + 18)
        }
        var y = places.header + 14
        for message in content.messages {
            let room = room(message, places)
            let label = ([message.label] + (later[message.id] ?? [])).map { textSize($0, .edge, scale: scale, maxWidth: room).height }.max() ?? 0
            places.rows.append((line: y + label + 5, label: label))
            y += label + 5 + (message.from == message.to ? 22 : 0) + 16
        }
        places.height = y
        return places
    }

    private nonisolated static func room(_ message: Message, _ places: Places) -> CGFloat {
        guard let from = places.centers[message.from], let to = places.centers[message.to] else { return 0 }
        return max(abs(from - to), places.column) - 16
    }

    var body: some View {
        let places = { @Sendable [content, laterLabels, scale] width in Self.places(content, laterLabels, width, scale) }
        WidthDriven { places($0).height } content: { width in
            let places = places(width)
            ZStack(alignment: .topLeading) {
                ForEach(content.participants) { person in
                    let x = places.centers[person.id] ?? 0
                    Group {
                        Path { path in
                            path.move(to: CGPoint(x: x, y: places.header))
                            path.addLine(to: CGPoint(x: x, y: places.height))
                        }
                        .stroke(Color.hairline, lineWidth: 1.5)
                        PartLabel(id: person.id, label: person.label, state: state)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, VisualMetrics.boxPadding)
                            .frame(height: places.header)
                            .toned(person.tone, lit: state.highlighted.contains(person.id))
                            .tappable(person.id, label: person.label, onTap)
                            .frame(width: places.column)
                            .offset(x: x - places.column / 2)
                    }
                    .opacity(state.visible.contains(person.id) ? 1 : 0)
                }
                ForEach(Array(content.messages.enumerated()), id: \.element.id) { index, message in
                    row(message, places.rows[index], places)
                        .opacity(state.visible.contains(message.id) ? 1 : 0)
                }
            }
        }
    }

    @ViewBuilder private func row(_ message: Message, _ row: (line: CGFloat, label: CGFloat), _ places: Places) -> some View {
        let from = places.centers[message.from] ?? 0, to = places.centers[message.to] ?? 0
        let isLit = state.highlighted.contains(message.id)
        let room = Self.room(message, places)
        let points = message.from == message.to
            ? [CGPoint(x: from, y: row.line), CGPoint(x: from + 26, y: row.line), CGPoint(x: from + 26, y: row.line + 20), CGPoint(x: from, y: row.line + 20)]
            : [CGPoint(x: from, y: row.line), CGPoint(x: to, y: row.line)]
        ArrowShape(points: points)
            .stroke(isLit ? Color.primary : Tone.neutral.color, style: StrokeStyle(
                lineWidth: isLit ? 2.2 : 1.4, lineCap: .round, lineJoin: .round, dash: message.reply ? [5, 4] : []))
        PartLabel(id: message.id, label: message.label, state: state, style: .edge)
            .fontWeight(isLit ? .bold : nil)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 4)
            .background(Color.page)
            .tappable(message.id, label: message.label, onTap)
            .frame(width: room + 8, height: row.label)
            .offset(x: (from + to) / 2 - room / 2 - 4, y: row.line - row.label - 4)
    }
}
