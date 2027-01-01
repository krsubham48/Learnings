import CoreGraphics
import Foundation

/// Where everything in a timeline goes. Used to draw it and to check that it fits.
public struct TimelineLayout: Equatable, Sendable {
    public struct BarPlace: Equatable, Sendable {
        public var frame: CGRect
        /// Inside the bar when it fits there, otherwise next to it.
        public var label: CGRect
    }

    public struct MarkerPlace: Equatable, Sendable {
        public var x: CGFloat
        public var label: CGRect
    }

    public var size: CGSize
    /// How far down the time axis is, where it starts and how long it is.
    public var axis: CGFloat
    public var left: CGFloat
    public var track: CGFloat
    public var end: Double
    /// Lane names.
    public var lanes: [String: CGRect] = [:]
    public var bars: [String: BarPlace] = [:]
    public var markers: [String: MarkerPlace] = [:]

    public func x(_ time: Double) -> CGFloat { left + track * CGFloat(time / max(end, 0.0001)) }

    public static func make(_ timeline: TimelineVisual, relabels: [Relabel], width: CGFloat, scale: CGFloat) -> TimelineLayout {
        /// Room for the longest name a part will have.
        func textWidth(_ id: String, _ label: String) -> CGFloat {
            names(id, label, relabels).map { textSize($0, .edge, scale: scale, maxWidth: .greatestFiniteMagnitude).width }.max() ?? 0
        }

        let isWide = width >= VisualMetrics.wideFrom
        let left = isWide ? 110 * scale : 0
        var layout = TimelineLayout(size: .zero, axis: 0, left: left, track: width - left - 12, end: timeline.end)

        // Marker names that would touch go on a row of their own.
        let row = 18 * scale
        var rowEnds: [CGFloat] = []
        for marker in timeline.markers.sorted(by: { $0.at < $1.at }) {
            let text = textWidth(marker.id, marker.label)
            let x = layout.x(marker.at)
            let start = max(0, min(x - text / 2, width - text))
            let index = rowEnds.firstIndex { $0 <= start } ?? rowEnds.count
            if index == rowEnds.count { rowEnds.append(0) }
            rowEnds[index] = start + text + 12
            layout.markers[marker.id] = MarkerPlace(x: x, label: CGRect(x: start, y: CGFloat(index) * row, width: text, height: row))
        }

        let bar = 30 * scale, nameHeight = isWide ? 0 : row
        var y = CGFloat(rowEnds.count) * row + (rowEnds.isEmpty ? 0 : 6)
        for lane in timeline.lanes {
            layout.lanes[lane.id] = CGRect(x: 0, y: y, width: isWide ? left - 10 : width, height: isWide ? bar : nameHeight)
            for item in lane.bars {
                let start = layout.x(item.start), text = textWidth(item.id, item.label)
                let frame = CGRect(x: start, y: y + nameHeight, width: max(4, layout.x(item.end) - start), height: bar)
                let textStart = if text + 12 <= frame.width { frame.minX + 8 }
                    else if frame.maxX + 4 + text <= width { frame.maxX + 4 }
                    else { frame.minX - 4 - text }
                layout.bars[item.id] = BarPlace(frame: frame, label: CGRect(x: textStart, y: frame.minY, width: text, height: bar))
            }
            y += nameHeight + bar + 8
        }
        layout.axis = y
        layout.size = CGSize(width: width, height: y + 24 * scale)
        return layout
    }
}

/// A part's first name and every later one.
func names(_ id: String, _ label: String, _ relabels: [Relabel]) -> [String] {
    [label] + relabels.filter { $0.id == id }.map(\.label)
}
