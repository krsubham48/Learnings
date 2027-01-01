import LearningsCore
import SwiftUI

/// Bars along a time axis, one row per thing, with markers for moments that matter.
struct TimelineVisualView: View {
    @Environment(\.readingScale) private var scale
    var content: TimelineVisual
    var state: VisualState
    var onTap: ((String) -> Void)?

    private struct Places {
        var left: CGFloat
        var track: CGFloat
        var markerRows: [Int]
        var top: CGFloat
        var lane: CGFloat
        var labelHeight: CGFloat
        var axis: CGFloat
        var height: CGFloat
        var end: Double

        func x(_ time: Double) -> CGFloat { left + track * CGFloat(time / max(end, 0.0001)) }
    }

    private nonisolated static func places(_ content: TimelineVisual, _ width: CGFloat, _ scale: CGFloat) -> Places {
        let isWide = width >= VisualMetrics.wideFrom
        let left = isWide ? 110 * scale : 0
        let track = width - left - 12
        // Marker names that would touch go on a row of their own.
        var ends: [CGFloat] = []
        let markerRows = content.markers.map { marker -> Int in
            let size = textSize(marker.label, .edge, scale: scale, maxWidth: .greatestFiniteMagnitude).width + 12
            let start = track * CGFloat(marker.at / max(content.end, 0.0001)) - size / 2
            let row = ends.firstIndex { $0 <= start } ?? ends.count
            if row == ends.count { ends.append(start + size) } else { ends[row] = start + size }
            return row
        }
        let labelHeight = isWide ? 0 : 18 * scale
        let lane = 30 * scale + labelHeight + 8
        let top = CGFloat(ends.count) * 18 * scale + (ends.isEmpty ? 0 : 6)
        let axis = top + lane * CGFloat(content.lanes.count)
        return Places(left: left, track: track, markerRows: markerRows, top: top, lane: lane, labelHeight: labelHeight,
                      axis: axis, height: axis + 24 * scale, end: content.end)
    }

    var body: some View {
        let places = { @Sendable [content, scale] width in Self.places(content, width, scale) }
        WidthDriven { places($0).height } content: { width in
            let places = places(width)
            ZStack(alignment: .topLeading) {
                axis(places)
                ForEach(Array(content.lanes.enumerated()), id: \.element.id) { index, lane in
                    row(lane, y: places.top + places.lane * CGFloat(index), places)
                        .opacity(state.visible.contains(lane.id) ? 1 : 0)
                }
                ForEach(Array(content.markers.enumerated()), id: \.element.id) { index, marker in
                    self.marker(marker, row: places.markerRows[index], places, width: width)
                        .opacity(state.visible.contains(marker.id) ? 1 : 0)
                }
            }
        }
    }

    private func axis(_ places: Places) -> some View {
        ZStack(alignment: .topLeading) {
            Path { path in
                path.move(to: CGPoint(x: places.left, y: places.axis))
                path.addLine(to: CGPoint(x: places.left + places.track, y: places.axis))
            }
            .stroke(Tone.neutral.color.opacity(0.6), lineWidth: 1)
            ForEach(0..<5) { tick in
                let time = content.end * Double(tick) / 4
                let isEdge = tick == 0 || tick == 4
                Text(time.formatted(.number.precision(.fractionLength(0...1))) + (tick == 4 ? " \(content.unit)" : ""))
                    .visual(.detail).foregroundStyle(.secondary).fixedSize()
                    .frame(width: 60, alignment: isEdge ? (tick == 0 ? .leading : .trailing) : .center)
                    .offset(x: places.x(time) - (tick == 0 ? 0 : tick == 4 ? 60 : 30), y: places.axis + 6)
            }
        }
    }

    @ViewBuilder private func row(_ lane: Lane, y: CGFloat, _ places: Places) -> some View {
        let isLit = state.highlighted.contains(lane.id)
        let height = 30 * scale
        PartLabel(id: lane.id, label: lane.label, state: state, style: .edge)
            .foregroundStyle(isLit ? .primary : .secondary)
            .frame(width: places.labelHeight == 0 ? places.left - 10 : nil, height: places.labelHeight == 0 ? height : places.labelHeight, alignment: .leading)
            .offset(y: y)
        ForEach(lane.bars) { bar in
            let start = places.x(bar.start), width = max(4, places.x(bar.end) - start)
            let text = textSize(state.labels[bar.id] ?? bar.label, .edge, scale: scale, maxWidth: .greatestFiniteMagnitude).width
            let fits = text + 12 <= width
            let goesRight = start + width + text + 8 <= places.left + places.track
            Color.clear
                .frame(width: width, height: height)
                .toned(bar.tone, lit: state.highlighted.contains(bar.id), radius: 6)
                .overlay(alignment: fits ? .leading : goesRight ? .trailing : .leading) {
                    Text(state.labels[bar.id] ?? bar.label).visual(.edge).fixedSize()
                        .padding(.horizontal, fits ? 8 : 4)
                        .offset(x: fits ? 0 : goesRight ? text + 8 : -text - 8)
                }
                .tappable(bar.id, label: bar.label, onTap)
                .offset(x: start, y: y + places.labelHeight)
                .opacity(state.visible.contains(bar.id) ? 1 : 0)
        }
    }

    @ViewBuilder private func marker(_ marker: Marker, row: Int, _ places: Places, width: CGFloat) -> some View {
        let x = places.x(marker.at)
        let isLit = state.highlighted.contains(marker.id)
        let y = CGFloat(row) * 18 * scale
        let text = textSize(state.labels[marker.id] ?? marker.label, .edge, scale: scale, maxWidth: .greatestFiniteMagnitude).width
        Path { path in
            path.move(to: CGPoint(x: x, y: y + 17 * scale))
            path.addLine(to: CGPoint(x: x, y: places.axis))
        }
        .stroke(isLit ? Color.primary : Tone.neutral.color, style: StrokeStyle(lineWidth: isLit ? 2 : 1.2, dash: [4, 3]))
        Text(state.labels[marker.id] ?? marker.label)
            .visual(.edge).fontWeight(isLit ? .bold : nil).fixedSize()
            .tappable(marker.id, label: marker.label, onTap)
            .offset(x: min(max(0, x - text / 2), width - text - 2), y: y)
    }
}
