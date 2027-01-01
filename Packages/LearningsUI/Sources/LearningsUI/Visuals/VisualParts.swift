import LearningsCore
import SwiftUI

extension VisualText {
    func font(scale: CGFloat) -> Font {
        let weight: Font.Weight = switch self { case .label: .semibold; case .detail: .regular; case .edge: .medium }
        return .system(size: pointSize * scale, weight: weight)
    }
}

private struct VisualTextStyle: ViewModifier {
    @Environment(\.readingScale) private var scale
    var style: VisualText

    func body(content: Content) -> some View { content.font(style.font(scale: scale)) }
}

/// Calls back when a part of a diagram is tapped. Only used when a question asks for it.
private struct ElementTap: ViewModifier {
    var id: String
    var label: String
    var onTap: ((String) -> Void)?

    func body(content: Content) -> some View {
        if let onTap {
            Button { onTap(id) } label: { content.contentShape(.rect) }
                .buttonStyle(.plain)
                .accessibilityLabel(label)
                .accessibilityIdentifier("part-\(id)")
        } else {
            content
        }
    }
}

extension View {
    func visual(_ style: VisualText) -> some View { modifier(VisualTextStyle(style: style)) }

    func tappable(_ id: String, label: String, _ onTap: ((String) -> Void)?) -> some View {
        modifier(ElementTap(id: id, label: label, onTap: onTap))
    }

    /// The look every box in every visual shares: tone for the border and a light tint, stronger when lit.
    func toned(_ tone: Tone, lit: Bool, radius: CGFloat = 8) -> some View {
        background {
            RoundedRectangle(cornerRadius: radius).fill(Color.page)
            RoundedRectangle(cornerRadius: radius).fill(tone.color.opacity(lit ? 0.28 : 0.12))
        }
        .overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(tone.color, lineWidth: lit ? 2.5 : 1) }
    }
}

/// Gives its content an exact width, and takes the height that width needs.
struct WidthDriven<Content: View>: View {
    var height: @Sendable (CGFloat) -> CGFloat
    @ViewBuilder var content: (CGFloat) -> Content

    var body: some View {
        HeightForWidth(height: height) {
            GeometryReader { space in
                content(space.size.width).frame(width: space.size.width, height: space.size.height, alignment: .topLeading)
            }
        }
    }

    private struct HeightForWidth: Layout {
        var height: @Sendable (CGFloat) -> CGFloat

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? VisualMetrics.macWidth
            return CGSize(width: width, height: height(width))
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
        }
    }
}

/// A line through points with an arrowhead at the end.
struct ArrowShape: Shape {
    var points: [CGPoint]
    var head: CGFloat = 7

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard let first = points.first, let tip = points.last, let before = points.last(where: { hypot($0.x - tip.x, $0.y - tip.y) >= head }) ?? points.first else { return path }
        path.move(to: first)
        for point in points.dropFirst() { path.addLine(to: point) }
        let angle = atan2(tip.y - before.y, tip.x - before.x)
        for side in [-0.5, 0.5] {
            path.move(to: tip)
            path.addLine(to: CGPoint(x: tip.x - head * cos(angle + side), y: tip.y - head * sin(angle + side)))
        }
        return path
    }
}

extension EnvironmentValues {
    /// The labels each part gets in later steps, so room for the longest is there from the start.
    @Entry var laterLabels: [String: [String]] = [:]
}

/// A part's current label, in a space big enough for every label it will have.
struct PartLabel: View {
    @Environment(\.laterLabels) private var laterLabels
    var id: String
    var label: String
    var state: VisualState
    var style = VisualText.label

    var body: some View {
        ZStack {
            ForEach(laterLabels[id] ?? [], id: \.self) { Text($0).visual(style).hidden() }
            Text(state.labels[id] ?? label).visual(style)
        }
    }
}
