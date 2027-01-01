import CoreGraphics
import Foundation

/// Where every box and arrow of a scene goes. Boxes never overlap, because each group is laid out on
/// its own and then treated as one box by the group around it.
public struct SceneLayout: Equatable, Sendable {
    public var size: CGSize
    public var isHorizontal: Bool
    public var frames: [String: CGRect]
    public var edges: [EdgePath]

    /// `relabels` are the labels boxes and arrows get in later steps, so room for them is there from the start.
    public static func make(_ scene: SceneVisual, relabels: [Relabel], width: CGFloat, scale: CGFloat) -> SceneLayout {
        if width >= VisualMetrics.wideFrom {
            let layout = Builder(scene, relabels, isHorizontal: true, scale: scale).build()
            if layout.size.width <= width { return layout }
        }
        return Builder(scene, relabels, isHorizontal: false, scale: scale).build()
    }
}

public struct EdgePath: Equatable, Identifiable, Sendable {
    public var id: String
    public var points: [CGPoint]
    public var labelFrame: CGRect?

    /// The point a fraction of the way along, measured by length so movement is even.
    public func point(at fraction: CGFloat) -> CGPoint {
        guard let first = points.first, let last = points.last else { return .zero }
        let lengths = zip(points, points.dropFirst()).map { hypot($1.x - $0.x, $1.y - $0.y) }
        var left = lengths.reduce(0, +) * min(max(fraction, 0), 1)
        if left == 0 { return first }
        for (index, length) in lengths.enumerated() {
            if left <= length, length > 0 {
                let (a, b) = (points[index], points[index + 1])
                return CGPoint(x: a.x + (b.x - a.x) * left / length, y: a.y + (b.y - a.y) * left / length)
            }
            left -= length
        }
        return last
    }
}

private struct Builder {
    typealias M = VisualMetrics

    let scene: SceneVisual
    let isHorizontal: Bool
    let scale: CGFloat
    private let labels: [String: [String]]

    private struct Placed {
        var size: CGSize
        /// Measured from this box's own corner.
        var frames: [String: CGRect]
    }

    init(_ scene: SceneVisual, _ relabels: [Relabel], isHorizontal: Bool, scale: CGFloat) {
        self.scene = scene
        self.isHorizontal = isHorizontal
        self.scale = scale
        labels = Dictionary(grouping: relabels, by: \.id).mapValues { $0.map(\.label) }
    }

    func build() -> SceneLayout {
        let placed = place(scene.items)
        var size = placed.size
        var frames = placed.frames

        // Arrows that point backwards run along a lane outside the boxes, one lane each.
        let backward = scene.edges.filter { edge in
            guard let a = frames[edge.from], let b = frames[edge.to] else { return false }
            return main(b).upperBound <= main(a).lowerBound
        }.map(\.id)
        let boxesEnd = isHorizontal ? size.height : size.width
        if !backward.isEmpty {
            let lanes = 20 + CGFloat(backward.count - 1) * 22 + 12 * scale
            if isHorizontal { size.height += lanes } else { size.width += lanes }
        }

        let edges = scene.edges.compactMap { edge -> EdgePath? in
            guard let a = frames[edge.from], let b = frames[edge.to] else { return nil }
            let lane = backward.firstIndex(of: edge.id).map { boxesEnd + 20 + CGFloat($0) * 22 }
            let points = route(from: a, to: b, lane: lane)
            var path = EdgePath(id: edge.id, points: points)
            if let text = names(of: edge).map({ textSize($0, .edge, scale: scale, maxWidth: .greatestFiniteMagnitude) }).max(by: { $0.width < $1.width }) {
                let middle = path.point(at: 0.5)
                path.labelFrame = CGRect(x: middle.x - text.width / 2 - 4, y: middle.y - text.height / 2 - 1, width: text.width + 8, height: text.height + 2)
            }
            return path
        }

        // A label can stick out past the boxes. Make room, so nothing is cut off at the edge.
        let all = frames.values.reduce(CGRect(origin: .zero, size: size)) { $0.union($1) }
        let drawn = edges.compactMap(\.labelFrame).reduce(all) { $0.union($1) }
        let shift = CGPoint(x: -drawn.minX, y: -drawn.minY)
        frames = frames.mapValues { $0.offsetBy(dx: shift.x, dy: shift.y) }
        let moved = edges.map { edge in
            EdgePath(id: edge.id, points: edge.points.map { CGPoint(x: $0.x + shift.x, y: $0.y + shift.y) },
                     labelFrame: edge.labelFrame?.offsetBy(dx: shift.x, dy: shift.y))
        }
        return SceneLayout(size: drawn.size, isHorizontal: isHorizontal, frames: frames, edges: moved)
    }

    // MARK: Boxes

    private func place(_ items: [SceneItem]) -> Placed {
        let bands = Dictionary(grouping: items, by: \.rank).sorted { $0.key < $1.key }.map(\.value)
        let placedBands = bands.map { band in
            var boxes = band.map { (item: $0, placed: box($0)) }
            if isHorizontal {
                // Boxes stacked on top of each other look tidier when they are equally wide.
                let widest = boxes.filter(\.item.children.isEmpty).map(\.placed.size.width).max() ?? 0
                for index in boxes.indices where boxes[index].item.children.isEmpty { boxes[index].placed.size.width = widest }
            }
            return boxes
        }
        func mainSize(_ size: CGSize) -> CGFloat { isHorizontal ? size.width : size.height }
        func crossSize(_ size: CGSize) -> CGFloat { isHorizontal ? size.height : size.width }

        let crossTotals = placedBands.map { band in
            band.map { crossSize($0.placed.size) }.reduce(0, +) + M.siblingGap * CGFloat(band.count - 1)
        }
        let widest = crossTotals.max() ?? 0
        let gap = bandGap(between: items)

        var frames: [String: CGRect] = [:]
        var position: CGFloat = 0
        for (index, band) in placedBands.enumerated() {
            let depth = band.map { mainSize($0.placed.size) }.max() ?? 0
            var across = (widest - crossTotals[index]) / 2
            for (item, placed) in band {
                let along = position + (depth - mainSize(placed.size)) / 2
                let origin = isHorizontal ? CGPoint(x: along, y: across) : CGPoint(x: across, y: along)
                frames[item.id] = CGRect(origin: origin, size: placed.size)
                for (id, frame) in placed.frames { frames[id] = frame.offsetBy(dx: origin.x, dy: origin.y) }
                across += crossSize(placed.size) + M.siblingGap
            }
            position += depth + (index < placedBands.count - 1 ? gap : 0)
        }
        return Placed(size: isHorizontal ? CGSize(width: position, height: widest) : CGSize(width: widest, height: position), frames: frames)
    }

    private func box(_ item: SceneItem) -> Placed {
        let names = [item.label] + (labels[item.id] ?? [])
        let icon = item.icon == nil ? 0 : M.iconWidth * scale
        guard item.children.isEmpty else {
            let inner = place(item.children)
            let title = names.map { textSize($0, .label, scale: scale, maxWidth: .greatestFiniteMagnitude).width }.max() ?? 0
            let top = M.groupTitleHeight * scale + M.groupPadding
            let size = CGSize(width: max(inner.size.width, title + icon) + 2 * M.groupPadding, height: inner.size.height + top + M.groupPadding)
            let left = (size.width - inner.size.width) / 2
            return Placed(size: size, frames: inner.frames.mapValues { $0.offsetBy(dx: left, dy: top) })
        }

        let room = M.boxMaxWidth * scale - 2 * M.boxPadding
        let label = names.map { textSize($0, .label, scale: scale, maxWidth: room - icon) }.reduce(CGSize.zero) {
            CGSize(width: max($0.width, $1.width), height: max($0.height, $1.height))
        }
        let detail = item.detail.map { textSize($0, .detail, scale: scale, maxWidth: room) } ?? .zero
        let width = max(label.width + icon, detail.width) + 2 * M.boxPadding
        return Placed(
            size: CGSize(width: max(width, M.boxMinWidth * scale), height: label.height + detail.height + 2 * M.boxPadding), frames: [:])
    }

    /// Side by side, the gap also has to hold the longest label on an arrow that crosses it.
    private func bandGap(between items: [SceneItem]) -> CGFloat {
        guard isHorizontal else { return M.bandGap }
        var owner: [String: Int] = [:]
        func claim(_ item: SceneItem, _ index: Int) {
            owner[item.id] = index
            for child in item.children { claim(child, index) }
        }
        for (index, item) in items.enumerated() { claim(item, index) }
        let crossing = scene.edges.filter { edge in
            guard let from = owner[edge.from], let to = owner[edge.to] else { return false }
            return from != to && items[from].rank != items[to].rank
        }.flatMap(names)
        let widest = crossing.map { textSize($0, .edge, scale: scale, maxWidth: .greatestFiniteMagnitude).width }.max() ?? 0
        return max(M.bandGap, widest + 24)
    }

    // MARK: Arrows

    private func names(of edge: SceneEdge) -> [String] {
        [edge.label].compactMap(\.self) + (labels[edge.id] ?? [])
    }

    private func main(_ frame: CGRect) -> ClosedRange<CGFloat> {
        isHorizontal ? frame.minX...frame.maxX : frame.minY...frame.maxY
    }

    private func cross(_ frame: CGRect) -> ClosedRange<CGFloat> {
        isHorizontal ? frame.minY...frame.maxY : frame.minX...frame.maxX
    }

    private func at(main: CGFloat, cross: CGFloat) -> CGPoint {
        isHorizontal ? CGPoint(x: main, y: cross) : CGPoint(x: cross, y: main)
    }

    private func route(from a: CGRect, to b: CGRect, lane: CGFloat?) -> [CGPoint] {
        func middle(_ range: ClosedRange<CGFloat>) -> CGFloat { (range.lowerBound + range.upperBound) / 2 }
        let (aMain, bMain, aCross, bCross) = (main(a), main(b), cross(a), cross(b))

        if let lane {
            // Out of the far side, along the lane, and back in.
            let (start, end) = (middle(aMain), middle(bMain))
            return sample(at(main: start, cross: aCross.upperBound), at(main: start, cross: lane), at(main: start, cross: lane), at(main: start - 12, cross: lane))
                + [at(main: end + 12, cross: lane)]
                + sample(at(main: end + 12, cross: lane), at(main: end, cross: lane), at(main: end, cross: lane), at(main: end, cross: bCross.upperBound))
        }
        if bMain.lowerBound >= aMain.upperBound {
            let (from, to) = (middle(aCross), middle(bCross))
            let shared = (from + to) / 2
            if abs(from - to) < 16, aCross.contains(shared), bCross.contains(shared) {
                // Nearly lined up: a straight arrow looks better than one with a small kink.
                return sample(at(main: aMain.upperBound, cross: shared), at(main: aMain.upperBound, cross: shared),
                              at(main: bMain.lowerBound, cross: shared), at(main: bMain.lowerBound, cross: shared))
            }
            let (start, end) = (at(main: aMain.upperBound, cross: middle(aCross)), at(main: bMain.lowerBound, cross: middle(bCross)))
            let half = (aMain.upperBound + bMain.lowerBound) / 2
            return sample(start, at(main: half, cross: middle(aCross)), at(main: half, cross: middle(bCross)), end)
        }
        let isAfter = bCross.lowerBound >= aCross.upperBound
        let start = at(main: middle(aMain), cross: isAfter ? aCross.upperBound : aCross.lowerBound)
        let end = at(main: middle(bMain), cross: isAfter ? bCross.lowerBound : bCross.upperBound)
        return sample(start, start, end, end)
    }

    private func sample(_ p0: CGPoint, _ p1: CGPoint, _ p2: CGPoint, _ p3: CGPoint) -> [CGPoint] {
        (0...24).map { step in
            let t = CGFloat(step) / 24, u = 1 - t
            let (a, b, c, d) = (u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t)
            return CGPoint(x: a * p0.x + b * p1.x + c * p2.x + d * p3.x, y: a * p0.y + b * p1.y + c * p2.y + d * p3.y)
        }
    }
}
