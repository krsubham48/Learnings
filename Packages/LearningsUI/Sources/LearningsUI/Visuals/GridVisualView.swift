import LearningsCore
import SwiftUI

/// Cells in rows, such as the fields of a header or a table of permissions.
struct GridVisualView: View {
    @Environment(\.readingScale) private var scale
    @Environment(\.laterLabels) private var laterLabels
    var content: GridVisual
    var state: VisualState
    var onTap: ((String) -> Void)?

    private typealias M = VisualMetrics

    private struct Places {
        var left: CGFloat
        var column: CGFloat
        var top: CGFloat
        var rows: [[Cell]]
        var heights: [CGFloat]
        var height: CGFloat { top + heights.reduce(0, +) + M.cellGap * CGFloat(max(0, heights.count - 1)) }

        func width(_ span: Int) -> CGFloat { column * CGFloat(span) + M.cellGap * CGFloat(span - 1) }
    }

    private nonisolated static func places(_ content: GridVisual, _ later: [String: [String]], _ width: CGFloat, _ scale: CGFloat) -> Places {
        let left = content.rowLabels.isEmpty ? 0 : M.rowLabelWidth * scale
        let columns = CGFloat(max(1, content.columns))
        var places = Places(
            left: left, column: (width - left - M.cellGap * (columns - 1)) / columns,
            top: content.columnLabels.isEmpty ? 0 : 20 * scale, rows: content.rows ?? [], heights: [])
        places.heights = places.rows.map { row in
            row.map { cell in
                let room = places.width(cell.span) - 2 * M.cellPadding
                let label = ([cell.label] + (later[cell.id] ?? [])).map { textSize($0, .label, scale: scale, maxWidth: room).height }.max() ?? 0
                let detail = cell.detail.map { textSize($0, .detail, scale: scale, maxWidth: room).height } ?? 0
                return label + detail + 20
            }.max() ?? 0
        }
        return places
    }

    var body: some View {
        let places = { @Sendable [content, laterLabels, scale] width in Self.places(content, laterLabels, width, scale) }
        WidthDriven { places($0).height } content: { width in
            let places = places(width)
            VStack(alignment: .leading, spacing: M.cellGap) {
                if !content.columnLabels.isEmpty {
                    HStack(spacing: M.cellGap) {
                        ForEach(Array(content.columnLabels.enumerated()), id: \.offset) { _, label in
                            Text(label).visual(.detail).foregroundStyle(.secondary).lineLimit(1).frame(width: places.column)
                        }
                    }
                    .padding(.leading, places.left)
                    .frame(height: places.top - M.cellGap)
                }
                ForEach(Array(places.rows.enumerated()), id: \.offset) { index, row in
                    HStack(spacing: M.cellGap) {
                        ForEach(row) { cell($0, width: places.width($0.span), height: places.heights[index]) }
                    }
                    .padding(.leading, places.left)
                    .overlay(alignment: .leading) {
                        if index < content.rowLabels.count {
                            Text(content.rowLabels[index]).visual(.detail).foregroundStyle(.secondary)
                                .frame(width: max(0, places.left - 8), alignment: .leading)
                        }
                    }
                }
            }
        }
    }

    private func cell(_ cell: Cell, width: CGFloat, height: CGFloat) -> some View {
        VStack(spacing: 0) {
            PartLabel(id: cell.id, label: cell.label, state: state)
            if let detail = cell.detail { Text(detail).visual(.detail).foregroundStyle(.secondary) }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, M.cellPadding)
        .frame(width: width, height: height)
        .toned(cell.tone, lit: state.highlighted.contains(cell.id), radius: 6)
        .tappable(cell.id, label: cell.label, onTap)
        .opacity(state.visible.contains(cell.id) ? 1 : 0)
    }
}
