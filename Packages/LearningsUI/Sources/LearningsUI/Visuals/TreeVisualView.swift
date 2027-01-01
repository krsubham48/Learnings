import LearningsCore
import SwiftUI

/// An indented outline with connecting lines. Fits a phone, unlike a tree that grows sideways.
struct TreeVisualView: View {
    @Environment(\.readingScale) private var scale
    var content: TreeVisual
    var state: VisualState
    var onTap: ((String) -> Void)?

    private struct Row: Identifiable {
        var node: TreeNode
        /// For each level above, whether its line carries on below this row.
        var lines: [Bool]
        var id: String { node.id }
    }

    private var rows: [Row] {
        func walk(_ node: TreeNode, _ lines: [Bool]) -> [Row] {
            [Row(node: node, lines: lines)] + node.children.enumerated().flatMap { index, child in
                walk(child, lines + [index < node.children.count - 1])
            }
        }
        return walk(content.root, [])
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(rows) { row in
                let node = row.node
                HStack(spacing: 8) {
                    HStack(spacing: 10) {
                        PartLabel(id: node.id, label: node.label, state: state)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .toned(node.tone, lit: state.highlighted.contains(node.id), radius: 6)
                            .tappable(node.id, label: node.label, onTap)
                        if let detail = node.detail {
                            Text(detail).visual(.detail).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .padding(.leading, CGFloat(row.lines.count) * VisualMetrics.treeIndent * scale)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(alignment: .leading) { connector(row.lines) }
                .opacity(state.visible.contains(node.id) ? 1 : 0)
            }
        }
    }

    private func connector(_ lines: [Bool]) -> some View {
        let indent = VisualMetrics.treeIndent * scale
        return Canvas { context, size in
            var path = Path()
            for (level, goesOn) in lines.enumerated() {
                let x = CGFloat(level) * indent + indent / 2
                let isOwn = level == lines.count - 1
                if isOwn || goesOn {
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: goesOn ? size.height : size.height / 2))
                }
                if isOwn {
                    path.move(to: CGPoint(x: x, y: size.height / 2))
                    path.addLine(to: CGPoint(x: CGFloat(level + 1) * indent - 1, y: size.height / 2))
                }
            }
            context.stroke(path, with: .color(Tone.neutral.color.opacity(0.6)), lineWidth: 1.2)
        }
        .frame(width: CGFloat(lines.count) * indent)
    }
}
