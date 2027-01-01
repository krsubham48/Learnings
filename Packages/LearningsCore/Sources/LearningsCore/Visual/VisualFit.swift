import CoreGraphics
import Foundation

/// Finds what would look wrong in a visual at a given width, before anyone sees it.
public enum VisualFit {
    /// Checks every picture in a lesson. `width` is the width of the lesson text.
    public static func issues(in lesson: Lesson, width: CGFloat, scale: CGFloat) -> [ValidationIssue] {
        var found: [ValidationIssue] = []
        func check(_ visual: Visual, _ width: CGFloat, _ path: String) {
            found += issues(visual, width: width, scale: scale).map { ValidationIssue(path: path + ".visual", message: $0) }
        }
        for section in lesson.sections {
            for (index, block) in section.blocks.enumerated() {
                if case .visual(let visual) = block.content { check(visual, width, "\(section.name)[\(index)]") }
            }
        }
        for (index, question) in lesson.quiz.enumerated() {
            if case .tapDiagram(let visual, _, _) = question.body { check(visual, width - 2 * M.quizPadding, "quiz[\(index)]") }
        }
        return found
    }

    public static func issues(_ visual: Visual, width: CGFloat, scale: CGFloat) -> [String] {
        let relabels = visual.steps.flatMap(\.relabel)
        return switch visual.kind {
        case .scene(let scene): issues(scene, relabels, width, scale)
        case .sequence(let sequence): issues(sequence, relabels, width, scale)
        case .grid(let grid): issues(grid, relabels, width, scale)
        case .tree(let tree): issues(tree, relabels, width, scale)
        case .layers(let layers): issues(layers, relabels, width, scale)
        case .timeline(let timeline): issues(timeline, relabels, width, scale)
        case .chart(let chart): issues(chart, relabels, width, scale)
        // Code scrolls inside its own box and notes wrap, so nothing can be cut off.
        case .codeWalk: []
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

    private static func issues(_ sequence: SequenceVisual, _ relabels: [Relabel], _ width: CGFloat, _ scale: CGFloat) -> [String] {
        let people = sequence.participants
        guard !people.isEmpty else { return ["a sequence needs participants"] }
        var found: [String] = []
        if width < M.wideFrom && people.count > 4 { found.append("at most 4 participants fit on a phone, this has \(people.count)") }
        let column = width / CGFloat(people.count)
        for person in people {
            for name in names(person.id, person.label, relabels)
            where !textFits(name, .label, scale: scale, maxWidth: column - 2 * M.boxPadding, lines: 2) {
                found.append("the name '\(name)' doesn't fit its column")
            }
        }
        let places = Dictionary(people.enumerated().map { ($1.id, $0) }) { first, _ in first }
        for message in sequence.messages {
            guard let from = places[message.from], let to = places[message.to] else { continue }
            let room = column * CGFloat(max(1, abs(from - to))) - 16
            for name in names(message.id, message.label, relabels) where !textFits(name, .edge, scale: scale, maxWidth: room, lines: 2) {
                found.append("the message '\(name)' doesn't fit in 2 lines")
            }
        }
        return found
    }

    private static func issues(_ grid: GridVisual, _ relabels: [Relabel], _ width: CGFloat, _ scale: CGFloat) -> [String] {
        let labels = grid.rowLabels.isEmpty ? 0 : M.rowLabelWidth * scale
        let column = (width - labels - M.cellGap * CGFloat(grid.columns - 1)) / CGFloat(max(1, grid.columns))
        let headings = grid.columnLabels.filter { !textFits($0, .detail, scale: scale, maxWidth: column, lines: 1) }
            + grid.rowLabels.filter { !textFits($0, .detail, scale: scale, maxWidth: labels - 8, lines: 2) }
        return headings.map { "the heading '\($0)' doesn't fit; shorten it" } + grid.cells.flatMap { cell in
            let room = column * CGFloat(cell.span) + M.cellGap * CGFloat(cell.span - 1) - 2 * M.cellPadding
            let isDetailFine = cell.detail.map { textFits($0, .detail, scale: scale, maxWidth: room, lines: 2) } ?? true
            return names(cell.id, cell.label, relabels)
                .filter { !isDetailFine || !textFits($0, .label, scale: scale, maxWidth: room, lines: 2) }
                .map { "the cell '\($0)' doesn't fit; shorten it or use fewer columns" }
        }
    }

    private static func issues(_ tree: TreeVisual, _ relabels: [Relabel], _ width: CGFloat, _ scale: CGFloat) -> [String] {
        func walk(_ node: TreeNode, _ level: Int) -> [(node: TreeNode, room: CGFloat)] {
            [(node, width - CGFloat(level) * M.treeIndent * scale - 18)] + node.children.flatMap { walk($0, level + 1) }
        }
        let rows = walk(tree.root, 0)
        if rows.contains(where: { $0.room < 120 }) { return ["the tree is too deep to leave room for its labels"] }
        return rows.flatMap { row in
            names(row.node.id, row.node.label, relabels)
                .filter { !textFits($0, .label, scale: scale, maxWidth: row.room, lines: 2) }
                .map { "the name '\($0)' doesn't fit in 2 lines" }
        }
    }

    private static func issues(_ layers: LayersVisual, _ relabels: [Relabel], _ width: CGFloat, _ scale: CGFloat) -> [String] {
        let inset = layers.mode == .wrap ? 2 * M.wrapInset * CGFloat(layers.layers.count) : 2 * M.boxPadding
        let room = min(width, layers.mode == .wrap ? M.wrapMaxWidth : M.stackMaxWidth) - inset
        return layers.layers.flatMap { layer in
            let isDetailFine = layer.detail.map { textFits($0, .detail, scale: scale, maxWidth: room, lines: 2) } ?? true
            return names(layer.id, layer.label, relabels)
                .filter { !isDetailFine || !textFits($0, .label, scale: scale, maxWidth: room, lines: 2) }
                .map { "the layer '\($0)' doesn't fit" }
        }
    }

    private static func issues(_ timeline: TimelineVisual, _ relabels: [Relabel], _ width: CGFloat, _ scale: CGFloat) -> [String] {
        let layout = TimelineLayout.make(timeline, relabels: relabels, width: width, scale: scale)
        var found: [String] = []
        for lane in timeline.lanes {
            let room = layout.lanes[lane.id]!
            for name in names(lane.id, lane.label, relabels)
            where !textFits(name, .edge, scale: scale, maxWidth: room.width, lines: width >= M.wideFrom ? 2 : 1) {
                found.append("the lane name '\(name)' doesn't fit; shorten it")
            }
            for (index, bar) in lane.bars.enumerated() {
                let place = layout.bars[bar.id]!
                if place.label.minX < layout.left || place.label.maxX > width {
                    found.append("the label '\(bar.label)' on '\(bar.id)' is cut off; shorten it")
                }
                for other in lane.bars[(index + 1)...] {
                    let next = layout.bars[other.id]!
                    if place.frame.insetBy(dx: 1, dy: 0).intersects(next.frame.insetBy(dx: 1, dy: 0)) {
                        found.append("the bars '\(bar.id)' and '\(other.id)' overlap; put them in separate lanes")
                    } else if place.label.intersects(next.frame) || place.label.intersects(next.label) || next.label.intersects(place.frame) {
                        found.append("the labels of '\(bar.id)' and '\(other.id)' collide; shorten them or use separate lanes")
                    }
                }
            }
        }
        for marker in timeline.markers where layout.markers[marker.id]!.label.width > width {
            found.append("the marker '\(marker.label)' doesn't fit; shorten it")
        }
        return found
    }

    /// The chart itself is drawn by the system, so its axis sizes here are estimates on the safe side.
    private static func issues(_ chart: ChartVisual, _ relabels: [Relabel], _ width: CGFloat, _ scale: CGFloat) -> [String] {
        func widest(_ names: [String], _ style: VisualText) -> CGFloat {
            names.map { textSize($0, style, scale: scale, maxWidth: .greatestFiniteMagnitude).width }.max() ?? 0
        }
        var found: [String] = []
        let plot = CGSize(width: width - 40 * scale, height: 170 * scale)

        let legend = chart.series.map { 9 * scale + 6 + widest(names($0.id, $0.label, relabels), .edge) + 16 }.reduce(0, +)
        if legend > width { found.append("the names of the series don't fit on one line; shorten them") }

        if chart.form == .bar {
            var labels: [String] = []
            for point in chart.series.flatMap(\.points) {
                let label = point.label ?? point.x.formatted()
                if !labels.contains(label) { labels.append(label) }
            }
            let room = plot.width / CGFloat(max(1, labels.count))
            for label in labels where widest([label], .detail) + 4 > room {
                found.append("the label '\(label)' doesn't fit under its bar; shorten it or show fewer bars")
            }
        }

        let values = chart.series.flatMap(\.points).map(\.y) + chart.rules.map(\.y)
        let range = max((values.max() ?? 1) - min(0, values.min() ?? 0), 0.0001)
        for (index, rule) in chart.rules.enumerated() {
            if widest(names(rule.id, rule.label, relabels), .edge) > plot.width {
                found.append("the line name '\(rule.label)' doesn't fit; shorten it")
            }
            for other in chart.rules[(index + 1)...] where abs(rule.y - other.y) / range * plot.height < 15 * scale {
                found.append("the names of the lines '\(rule.id)' and '\(other.id)' cover each other")
            }
        }
        return found
    }
}
