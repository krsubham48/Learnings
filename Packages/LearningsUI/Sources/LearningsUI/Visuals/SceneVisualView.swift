import LearningsCore
import SwiftUI

/// Boxes, groups and arrows, with things moving along the arrows.
struct SceneVisualView: View {
    @Environment(\.readingScale) private var scale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var scene: SceneVisual
    var relabels: [Relabel]
    var state: VisualState
    /// Changes when the movement should start from the beginning. Nothing moves while it is nil.
    var motion: VisualMotion?
    var onTap: ((String) -> Void)?

    var body: some View {
        let layout = { @Sendable [scene, relabels, scale] width in
            SceneLayout.make(scene, relabels: relabels, width: width, scale: scale)
        }
        WidthDriven { layout($0).size.height } content: { width in
            let layout = layout(width)
            let moving = Set(state.moves.map(\.edge))
            ZStack(alignment: .topLeading) {
                ForEach(allItems.filter { !$0.children.isEmpty }) { group($0, layout.frames[$0.id] ?? .zero) }
                ForEach(Array(zip(scene.edges, layout.edges)), id: \.0.id) { edge, path in
                    let isLit = moving.contains(edge.id) || state.highlighted.contains(edge.id)
                    ArrowShape(points: path.points)
                        .stroke(isLit ? Color.primary : Tone.neutral.color, style: StrokeStyle(
                            lineWidth: isLit ? 2.2 : 1.4, lineCap: .round, lineJoin: .round, dash: edge.dashed ? [5, 4] : []))
                        .opacity(state.visible.contains(edge.id) ? 1 : 0)
                        .allowsHitTesting(false)
                }
                ForEach(allItems.filter(\.children.isEmpty)) { box($0, layout.frames[$0.id] ?? .zero) }
                ForEach(Array(zip(scene.edges, layout.edges)), id: \.0.id) { edge, path in
                    if let frame = path.labelFrame {
                        let label = state.labels[edge.id] ?? edge.label ?? ""
                        Text(label)
                            .visual(.edge)
                            .foregroundStyle(.secondary)
                            .background(Color.page)
                            .frame(width: frame.width, height: frame.height)
                            .offset(x: frame.minX, y: frame.minY)
                            .opacity(state.visible.contains(edge.id) && !label.isEmpty ? 1 : 0)
                            .allowsHitTesting(false)
                    }
                }
                if !reduceMotion, let motion {
                    ForEach(Array(state.moves.enumerated()), id: \.offset) { order, move in
                        if let path = layout.edges.first(where: { $0.id == move.edge }) {
                            MovingDot(path: path, label: move.label, reverse: move.reverse, delay: Double(order) * 0.9)
                        }
                    }
                    .id(motion)
                }
            }
            .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
            .frame(maxWidth: .infinity)
        }
    }

    private var allItems: [SceneItem] {
        func walk(_ items: [SceneItem]) -> [SceneItem] { items.flatMap { [$0] + walk($0.children) } }
        return walk(scene.items)
    }

    private func group(_ item: SceneItem, _ frame: CGRect) -> some View {
        let isLit = state.highlighted.contains(item.id)
        return RoundedRectangle(cornerRadius: 12)
            .fill(item.tone.color.opacity(isLit ? 0.12 : 0.05))
            .strokeBorder(item.tone.color.opacity(isLit ? 1 : 0.5), lineWidth: isLit ? 2.5 : 1)
            .overlay(alignment: .topLeading) {
                title(item)
                    .foregroundStyle(.secondary)
                    .frame(height: VisualMetrics.groupTitleHeight * scale)
                    .padding(.top, 6)
                    .padding(.leading, VisualMetrics.groupPadding)
            }
            .tappable(item.id, label: state.labels[item.id] ?? item.label, onTap)
            .placed(frame)
            .opacity(state.visible.contains(item.id) ? 1 : 0)
    }

    private func box(_ item: SceneItem, _ frame: CGRect) -> some View {
        VStack(spacing: 0) {
            title(item)
            if let detail = item.detail {
                Text(detail).visual(.detail).foregroundStyle(.secondary)
            }
        }
        .multilineTextAlignment(.center)
        .frame(width: frame.width, height: frame.height)
        .toned(item.tone, lit: state.highlighted.contains(item.id))
        .tappable(item.id, label: state.labels[item.id] ?? item.label, onTap)
        .placed(frame)
        .opacity(state.visible.contains(item.id) ? 1 : 0)
    }

    private func title(_ item: SceneItem) -> some View {
        HStack(spacing: 6 * scale) {
            if let icon = item.icon {
                Image(systemName: icon.symbol)
                    .resizable().scaledToFit()
                    .frame(width: 16 * scale, height: 14 * scale)
                    .foregroundStyle(item.tone.color)
            }
            Text(state.labels[item.id] ?? item.label).visual(.label)
        }
    }
}

extension View {
    fileprivate func placed(_ frame: CGRect) -> some View {
        self.frame(width: frame.width, height: frame.height).offset(x: frame.minX, y: frame.minY)
    }
}

/// A labelled dot that travels along an arrow once.
private struct MovingDot: View {
    var path: EdgePath
    var label: String?
    var reverse: Bool
    var delay: Double
    @State private var progress: CGFloat = 0

    var body: some View {
        Group {
            if let label {
                Text(label).visual(.edge).foregroundStyle(Color.page).padding(.horizontal, 7).padding(.vertical, 3)
                    .background(Color.primary, in: .capsule)
                    .fixedSize()
            } else {
                Circle().fill(Color.primary).frame(width: 12, height: 12)
            }
        }
        .modifier(Along(path: path, progress: progress, reverse: reverse))
        .onAppear {
            withAnimation(.easeInOut(duration: 0.9).delay(delay)) { progress = 1 }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private struct Along: ViewModifier, Animatable {
        var path: EdgePath
        var progress: CGFloat
        var reverse: Bool

        nonisolated var animatableData: CGFloat {
            get { progress }
            set { progress = newValue }
        }

        func body(content: Content) -> some View {
            content
                .position(path.point(at: reverse ? 1 - progress : progress))
                .opacity(progress > 0 && progress < 1 ? 1 : 0)
        }
    }
}
