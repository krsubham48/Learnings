import LearningsCore
import SwiftUI

/// Bars along a time axis, one row per thing, with markers for moments that matter.
struct TimelineVisualView: View {
    @Environment(\.readingScale) private var scale
    var content: TimelineVisual
    var relabels: [Relabel]
    var state: VisualState
    var onTap: ((String) -> Void)?

    var body: some View {
        let layout = { @Sendable [content, relabels, scale] width in
            TimelineLayout.make(content, relabels: relabels, width: width, scale: scale)
        }
        WidthDriven { layout($0).size.height } content: { width in
            let layout = layout(width)
            ZStack(alignment: .topLeading) {
                axis(layout)
                ForEach(content.lanes) { lane in
                    row(lane, layout).opacity(state.visible.contains(lane.id) ? 1 : 0)
                }
                ForEach(content.markers) { marker in
                    if let place = layout.markers[marker.id] {
                        self.marker(marker, place, axis: layout.axis).opacity(state.visible.contains(marker.id) ? 1 : 0)
                    }
                }
            }
        }
    }

    private func axis(_ layout: TimelineLayout) -> some View {
        ZStack(alignment: .topLeading) {
            Path { path in
                path.move(to: CGPoint(x: layout.left, y: layout.axis))
                path.addLine(to: CGPoint(x: layout.left + layout.track, y: layout.axis))
            }
            .stroke(Tone.neutral.color.opacity(0.6), lineWidth: 1)
            ForEach(0..<5) { tick in
                let time = content.end * Double(tick) / 4
                let isEdge = tick == 0 || tick == 4
                Text(time.formatted(.number.precision(.fractionLength(0...1))) + (tick == 4 ? " \(content.unit)" : ""))
                    .visual(.detail).foregroundStyle(.secondary).fixedSize()
                    .frame(width: 60, alignment: isEdge ? (tick == 0 ? .leading : .trailing) : .center)
                    .offset(x: layout.x(time) - (tick == 0 ? 0 : tick == 4 ? 60 : 30), y: layout.axis + 6)
            }
        }
    }

    @ViewBuilder private func row(_ lane: Lane, _ layout: TimelineLayout) -> some View {
        let name = layout.lanes[lane.id] ?? .zero
        PartLabel(id: lane.id, label: lane.label, state: state, style: .edge)
            .foregroundStyle(state.highlighted.contains(lane.id) ? .primary : .secondary)
            .frame(width: name.width, height: name.height, alignment: .leading)
            .offset(y: name.minY)
        ForEach(lane.bars) { bar in
            if let place = layout.bars[bar.id] {
                let label = state.labels[bar.id] ?? bar.label
                let isBefore = place.label.maxX <= place.frame.minX
                Color.clear
                    .frame(width: place.frame.width, height: place.frame.height)
                    .toned(bar.tone, lit: state.highlighted.contains(bar.id), radius: 6)
                    .overlay(alignment: .leading) {
                        Text(label).visual(.edge).fixedSize()
                            .frame(width: place.label.width, alignment: isBefore ? .trailing : .leading)
                            .offset(x: place.label.minX - place.frame.minX)
                    }
                    .tappable(bar.id, label: label, onTap)
                    .offset(x: place.frame.minX, y: place.frame.minY)
                    .opacity(state.visible.contains(bar.id) ? 1 : 0)
            }
        }
    }

    @ViewBuilder private func marker(_ marker: Marker, _ place: TimelineLayout.MarkerPlace, axis: CGFloat) -> some View {
        let isLit = state.highlighted.contains(marker.id)
        let label = state.labels[marker.id] ?? marker.label
        Path { path in
            path.move(to: CGPoint(x: place.x, y: place.label.maxY - scale))
            path.addLine(to: CGPoint(x: place.x, y: axis))
        }
        .stroke(isLit ? Color.primary : Tone.neutral.color, style: StrokeStyle(lineWidth: isLit ? 2 : 1.2, dash: [4, 3]))
        .allowsHitTesting(false)
        Text(label)
            .visual(.edge).fontWeight(isLit ? .bold : nil).fixedSize()
            .frame(width: place.label.width)
            .tappable(marker.id, label: label, onTap)
            .offset(x: place.label.minX, y: place.label.minY)
    }
}
