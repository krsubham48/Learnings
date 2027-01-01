import Charts
import LearningsCore
import SwiftUI

struct ChartVisualView: View {
    @Environment(\.readingScale) private var scale
    var content: ChartVisual
    var state: VisualState
    var onTap: ((String) -> Void)?

    private static let symbols: [BasicChartSymbolShape] = [.circle, .square, .triangle, .diamond]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            legend
            chart
                .frame(height: 220 * scale)
                .chartYScale(domain: yDomain)
                .chartXAxisLabel { Text(content.xLabel).visual(.detail) }
                .chartYAxisLabel { Text(content.yLabel).visual(.detail) }
                .chartLegend(.hidden)
        }
    }

    /// Names with their symbol, above the chart. Names at the line ends collide when lines end close together.
    private var legend: some View {
        HStack(spacing: 16) {
            ForEach(Array(content.series.enumerated()), id: \.element.id) { index, series in
                HStack(spacing: 6) {
                    Self.symbols[index % Self.symbols.count].fill(series.tone.color).frame(width: 9 * scale, height: 9 * scale)
                    PartLabel(id: series.id, label: series.label, state: state, style: .edge)
                        .fontWeight(state.highlighted.contains(series.id) ? .bold : nil)
                }
                .tappable(series.id, label: series.label, onTap)
                .opacity(state.visible.contains(series.id) ? 1 : 0)
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder private var chart: some View {
        if content.form == .bar {
            Chart { bars; rules }
        } else {
            Chart { lines; rules }
                // The space keeps the first and last dot inside the chart and off the numbers.
                .chartXScale(domain: xDomain, range: .plotDimension(padding: 8))
        }
    }

    @ChartContentBuilder private var bars: some ChartContent {
        ForEach(content.series) { series in
            ForEach(Array(series.points.enumerated()), id: \.offset) { _, point in
                BarMark(x: .value(content.xLabel, point.label ?? point.x.formatted()), y: .value(content.yLabel, point.y), width: .ratio(0.6))
                    .position(by: .value("Series", series.id))
                    .foregroundStyle(series.tone.color.opacity(state.highlighted.contains(series.id) ? 1 : 0.7))
                    .annotation(position: .top) {
                        Text(point.y.formatted()).visual(.detail).opacity(state.visible.contains(series.id) ? 1 : 0)
                    }
                    .opacity(state.visible.contains(series.id) ? 1 : 0)
            }
        }
    }

    @ChartContentBuilder private var lines: some ChartContent {
        ForEach(Array(content.series.enumerated()), id: \.element.id) { index, series in
            let opacity: Double = state.visible.contains(series.id) ? 1 : 0
            ForEach(Array(series.points.enumerated()), id: \.offset) { _, point in
                if content.form == .area {
                    AreaMark(x: .value(content.xLabel, point.x), y: .value(content.yLabel, point.y), series: .value("Series", series.id), stacking: .unstacked)
                        .foregroundStyle(series.tone.color.opacity(0.18))
                        .opacity(opacity)
                }
                LineMark(x: .value(content.xLabel, point.x), y: .value(content.yLabel, point.y), series: .value("Series", series.id))
                    .foregroundStyle(series.tone.color)
                    .lineStyle(StrokeStyle(lineWidth: state.highlighted.contains(series.id) ? 4 : 2, lineCap: .round, lineJoin: .round))
                    .opacity(opacity)
                PointMark(x: .value(content.xLabel, point.x), y: .value(content.yLabel, point.y))
                    .foregroundStyle(series.tone.color)
                    .symbol(Self.symbols[index % Self.symbols.count])
                    .symbolSize(45 * scale)
                    .opacity(opacity)
            }
        }
    }

    @ChartContentBuilder private var rules: some ChartContent {
        ForEach(content.rules) { rule in
            let isVisible = state.visible.contains(rule.id), isLit = state.highlighted.contains(rule.id)
            RuleMark(y: .value(rule.label, rule.y))
                .foregroundStyle(Tone.danger.color)
                .lineStyle(StrokeStyle(lineWidth: isLit ? 2.5 : 1.5, dash: [6, 4]))
                .annotation(position: .top, alignment: .leading) {
                    Text(state.labels[rule.id] ?? rule.label).visual(.edge).foregroundStyle(Tone.danger.color).opacity(isVisible ? 1 : 0)
                }
                .opacity(isVisible ? 1 : 0)
        }
    }

    // The scales cover everything from the start, so the axes stay still while lines appear.
    private var yDomain: ClosedRange<Double> {
        let values = content.series.flatMap(\.points).map(\.y) + content.rules.map(\.y)
        let low = min(0, values.min() ?? 0), high = max(0, values.max() ?? 1)
        return low...(high > low ? high + (high - low) * 0.12 : low + 1)
    }

    private var xDomain: ClosedRange<Double> {
        let values = content.series.flatMap(\.points).map(\.x)
        let low = values.min() ?? 0, high = values.max() ?? 1
        return low...(high > low ? high : low + 1)
    }
}
