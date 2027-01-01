import LearningsCore
import SwiftUI

/// The drawing of any visual at one step.
struct VisualCanvas: View {
    var visual: Visual
    var state: VisualState
    var motion: VisualMotion?
    var onTap: ((String) -> Void)?

    var body: some View {
        let relabels = visual.steps.flatMap(\.relabel)
        Group {
            switch visual.kind {
            case .scene(let scene):
                SceneVisualView(scene: scene, relabels: relabels, state: state, motion: motion, onTap: onTap)
            case .sequence(let content): SequenceVisualView(content: content, state: state, onTap: onTap)
            case .layers(let content): LayersVisualView(content: content, state: state, onTap: onTap)
            case .tree(let content): TreeVisualView(content: content, state: state, onTap: onTap)
            case .grid(let content): GridVisualView(content: content, state: state, onTap: onTap)
            case .timeline(let content): TimelineVisualView(content: content, relabels: relabels, state: state, onTap: onTap)
            case .chart(let content): ChartVisualView(content: content, state: state, onTap: onTap)
            case .codeWalk(let content): CodeWalkView(content: content, state: state, onTap: onTap)
            }
        }
        .environment(\.laterLabels, Dictionary(grouping: relabels, by: \.id).mapValues { $0.map(\.label) })
    }
}

/// A visual with its title, caption and controls.
public struct VisualPlayerView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.readingScale) private var scale
    private let model: VisualPlayerModel
    private let onTapElement: ((String) -> Void)?

    public init(model: VisualPlayerModel, onTapElement: ((String) -> Void)? = nil) {
        self.model = model
        self.onTapElement = onTapElement
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(model.visual.title)
                .reading(.body).fontWeight(.semibold)
                .padding(.bottom, 16)
            drawing
            if !model.visual.steps.isEmpty {
                caption.padding(.top, 18)
                if model.visual.steps.count > 1 { controls.padding(.top, 12) }
            }
        }
        .padding(.vertical, 18)
        .onDisappear { model.stop() }
    }

    @ViewBuilder private var drawing: some View {
        let canvas = VisualCanvas(visual: model.visual, state: model.state, motion: model.motion, onTap: onTapElement)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: model.index)
            .onScrollVisibilityChange(threshold: 0.5) { model.isSeen = $0 }
        if onTapElement == nil {
            canvas
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(model.visual.alt)
                .accessibilityAddTraits(.isImage)
        } else {
            canvas
        }
    }

    /// Every caption is laid out and one is shown, so the longest one sets the height.
    private var caption: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(model.visual.steps.enumerated()), id: \.offset) { index, step in
                InlineText(step.caption)
                    .opacity(index == model.index ? 1 : 0)
                    .accessibilityHidden(index != model.index)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("visual-caption")
    }

    private var controls: some View {
        HStack(spacing: 14) {
            button("Previous step", "chevron.left", isOn: model.index > 0) { model.previous() }
            button(model.isPlaying ? "Pause" : "Play", model.isPlaying ? "pause.fill" : "play.fill") { model.toggle() }
            button("Next step", "chevron.right", isOn: model.index < model.visual.steps.count - 1) { model.next() }
            HStack(spacing: 0) {
                ForEach(model.visual.steps.indices, id: \.self) { index in
                    Button { model.seek(to: index) } label: {
                        Circle()
                            .fill(index <= model.index ? Color.appAccent : Color.hairline)
                            .frame(width: 8, height: 8)
                            .padding(5)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Step \(index + 1)")
                }
            }
            Text("\(model.index + 1) of \(model.visual.steps.count)")
                .reading(.small).monospacedDigit().foregroundStyle(.secondary)
                .accessibilityIdentifier("visual-step")
            Spacer(minLength: 0)
            button(model.narrationOn ? "Turn narration off" : "Turn narration on",
                   model.narrationOn ? "speaker.wave.2.fill" : "speaker.slash") { model.narrationOn.toggle() }
        }
    }

    private func button(_ name: String, _ symbol: String, isOn: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13 * scale, weight: .semibold))
                .frame(width: 28 * scale, height: 28 * scale)
                .background(Color.surface, in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .foregroundStyle(isOn ? Color.appAccent : Color.secondary.opacity(0.4))
        .disabled(!isOn)
        .help(name)
        .accessibilityLabel(name)
    }
}
