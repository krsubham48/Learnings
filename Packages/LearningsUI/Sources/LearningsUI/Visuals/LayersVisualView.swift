import LearningsCore
import SwiftUI

/// Slabs on top of each other, or boxes inside boxes.
struct LayersVisualView: View {
    var content: LayersVisual
    var state: VisualState
    var onTap: ((String) -> Void)?

    var body: some View {
        switch content.mode {
        case .stack:
            VStack(spacing: 6) {
                ForEach(content.layers.reversed()) { layer in
                    label(layer)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .toned(layer.tone, lit: state.highlighted.contains(layer.id))
                        .tappable(layer.id, label: layer.label, onTap)
                        .opacity(state.visible.contains(layer.id) ? 1 : 0)
                }
            }
            .frame(maxWidth: VisualMetrics.stackMaxWidth)
            .frame(maxWidth: .infinity)
        case .wrap:
            wrapped(content.layers[...])
                .frame(maxWidth: VisualMetrics.wrapMaxWidth)
                .frame(maxWidth: .infinity)
        }
    }

    private func wrapped(_ layers: ArraySlice<Layer>) -> AnyView {
        guard let layer = layers.first else { return AnyView(EmptyView()) }
        let isLast = layers.count == 1
        let isVisible = state.visible.contains(layer.id)
        // Only this layer's own box and name fade; the layers inside it may already be showing.
        return AnyView(
            VStack(spacing: 10) {
                label(layer)
                    .frame(maxWidth: .infinity)
                    .tappable(layer.id, label: layer.label, onTap)
                    .opacity(isVisible ? 1 : 0)
                if !isLast { wrapped(layers.dropFirst()) }
            }
            .padding(.top, 10)
            .padding(.bottom, isLast ? 10 : VisualMetrics.wrapInset)
            .padding(.horizontal, VisualMetrics.wrapInset)
            .background {
                Color.clear
                    .toned(layer.tone, lit: state.highlighted.contains(layer.id))
                    .opacity(isVisible ? 1 : 0)
            })
    }

    private func label(_ layer: Layer) -> some View {
        VStack(spacing: 1) {
            PartLabel(id: layer.id, label: layer.label, state: state)
            if let detail = layer.detail {
                Text(detail).visual(.detail).foregroundStyle(.secondary)
            }
        }
        .multilineTextAlignment(.center)
    }
}
