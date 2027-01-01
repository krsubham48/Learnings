import CoreGraphics
import Foundation

/// Finds what would look wrong in a visual at a given width, before anyone sees it.
public enum VisualFit {
    public static func issues(_ visual: Visual, width: CGFloat, scale: CGFloat) -> [String] {
        switch visual.kind {
        case .scene(let scene): issues(scene, visual.steps.flatMap(\.relabel), width, scale)
        case .sequence(let sequence): issues(sequence, width, scale)
        case .grid(let grid): issues(grid, width, scale)
        case .tree(let tree): issues(tree, width, scale)
        case .layers(let layers): issues(layers, width, scale)
        case .timeline, .chart, .codeWalk: []
        }
    }

    private typealias M = VisualMetrics

    private static func issues(_ scene: SceneVisual, _ relabels: [Relabel], _ width: CGFloat, _ scale: CGFloat) -> [String] {
        let layout = SceneLayout.make(scene, relabels: relabels, width: width, scale: scale)
        var found: [String] = []
        if layout.size.width > width {
            found.append("the scene is \(Int(layout.size.width)) wide and only \(Int(width)) fits; put fewer boxes side by side")
        }

        var parents: [String: [String]] = [:]
        var boxes: [SceneItem] = []
        func walk(_ items: [SceneItem], _ above: [String]) {
            for item in items {
                parents[item.id] = above
                boxes.append(item)
                walk(item.children, above + [item.id])
            }
        }
        walk(scene.items, [])

        for box in boxes where box.children.isEmpty {
            let room = M.boxMaxWidth * scale - 2 * M.boxPadding - (box.icon == nil ? 0 : M.iconWidth * scale)
            for label in [box.label] + relabels.filter({ $0.id == box.id }).map(\.label)
            where !textFits(label, .label, scale: scale, maxWidth: room, lines: 2) {
                found.append("the label '\(label)' doesn't fit its box in 2 lines")
            }
        }

        for (edge, path) in zip(scene.edges, layout.edges) {
            let above = (parents[edge.from] ?? []) + (parents[edge.to] ?? [])
            if above.contains(edge.from) || above.contains(edge.to) {
                found.append("the arrow '\(edge.id)' joins a box to its own group")
                continue
            }
            let related = Set(above + [edge.from, edge.to])
            // Inside an unrelated group, naming the group is enough.
            for box in boxes where !related.contains(box.id) && !(parents[box.id] ?? []).contains(where: { !related.contains($0) }) {
                guard let frame = layout.frames[box.id]?.insetBy(dx: 2, dy: 2) else { continue }
                if path.points.contains(where: frame.contains) || crosses(path.points, frame) {
                    found.append("the arrow '\(edge.id)' runs through '\(box.id)'; change their ranks or route it through a box")
                }
            }
            if let label = path.labelFrame {
                for box in boxes where box.children.isEmpty && layout.frames[box.id]!.intersects(label) {
                    found.append("the label '\(edge.label ?? "")' covers '\(box.id)'; shorten it")
                }
            }
        }
        for (index, first) in layout.edges.enumerated() {
            for second in layout.edges[(index + 1)...] {
                if let a = first.labelFrame, let b = second.labelFrame, a.intersects(b) {
                    found.append("the labels on '\(first.id)' and '\(second.id)' cover each other")
                }
            }
        }
        return found
    }

    /// Long straight pieces can jump over a box between two points, so look in between as well.
    private static func crosses(_ points: [CGPoint], _ frame: CGRect) -> Bool {
        zip(points, points.dropFirst()).contains { a, b in
            let pieces = max(1, Int(hypot(b.x - a.x, b.y - a.y) / 4))
            return (0...pieces).contains { piece in
                let t = CGFloat(piece) / CGFloat(pieces)
                return frame.contains(CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
            }
        }
    }

    private static func issues(_ sequence: SequenceVisual, _ width: CGFloat, _ scale: CGFloat) -> [String] {
        let people = sequence.participants
        guard !people.isEmpty else { return ["a sequence needs participants"] }
        var found: [String] = []
        if width < M.wideFrom && people.count > 4 { found.append("at most 4 participants fit on a phone, this has \(people.count)") }
        let column = width / CGFloat(people.count)
        for person in people where !textFits(person.label, .label, scale: scale, maxWidth: column - 2 * M.boxPadding, lines: 2) {
            found.append("the name '\(person.label)' doesn't fit its column")
        }
        let places = Dictionary(people.enumerated().map { ($1.id, $0) }) { first, _ in first }
        for message in sequence.messages {
            guard let from = places[message.from], let to = places[message.to] else { continue }
            let room = column * CGFloat(max(1, abs(from - to))) - 16
            if !textFits(message.label, .edge, scale: scale, maxWidth: room, lines: 2) {
                found.append("the message '\(message.label)' doesn't fit in 2 lines")
            }
        }
        return found
    }

    private static func issues(_ grid: GridVisual, _ width: CGFloat, _ scale: CGFloat) -> [String] {
        let labels = grid.rowLabels.isEmpty ? 0 : M.rowLabelWidth * scale
        let column = (width - labels - M.cellGap * CGFloat(grid.columns - 1)) / CGFloat(max(1, grid.columns))
        return grid.cells.compactMap { cell in
            let room = column * CGFloat(cell.span) + M.cellGap * CGFloat(cell.span - 1) - 2 * M.cellPadding
            let fits = textFits(cell.label, .label, scale: scale, maxWidth: room, lines: 2)
                && (cell.detail.map { textFits($0, .detail, scale: scale, maxWidth: room, lines: 2) } ?? true)
            return fits ? nil : "the cell '\(cell.label)' doesn't fit; shorten it or use fewer columns"
        }
    }

    private static func issues(_ tree: TreeVisual, _ width: CGFloat, _ scale: CGFloat) -> [String] {
        func depth(_ node: TreeNode) -> Int { 1 + (node.children.map(depth).max() ?? 0) }
        let left = width - CGFloat(depth(tree.root)) * M.treeIndent * scale
        return left < 120 ? ["the tree is too deep to leave room for its labels"] : []
    }

    private static func issues(_ layers: LayersVisual, _ width: CGFloat, _ scale: CGFloat) -> [String] {
        let inset = layers.mode == .wrap ? 2 * M.wrapInset * CGFloat(layers.layers.count - 1) : 0
        let room = width - inset - 2 * M.boxPadding
        return layers.layers.compactMap {
            textFits($0.label, .label, scale: scale, maxWidth: room, lines: 2) ? nil : "the layer '\($0.label)' doesn't fit"
        }
    }
}
