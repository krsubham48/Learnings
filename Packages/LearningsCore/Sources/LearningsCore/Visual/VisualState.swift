import Foundation

/// What a visual shows at one step.
public struct VisualState: Equatable, Sendable {
    public var visible: Set<String>
    public var highlighted: Set<String>
    /// Labels that differ from the ones the element started with.
    public var labels: [String: String]
    public var moves: [Move]
}

extension Visual {
    /// Showing, hiding and relabelling carry forward; highlights and moves last one step.
    public func state(at index: Int) -> VisualState {
        let all = kind.elements
        let played = steps.isEmpty ? [] : Array(steps[0...min(max(index, 0), steps.count - 1)])

        var shown = Set(all.map(\.id)).subtracting(hiddenAtStart)
        var labels: [String: String] = [:]
        for step in played {
            shown.formUnion(step.show)
            shown.subtract(step.hide)
            for change in step.relabel { labels[change.id] = change.label }
        }

        // An element also needs its group, or both its ends, to be visible. Groups come before
        // their contents and boxes before edges, so one pass in order is enough.
        var visible: Set<String> = []
        for element in all where shown.contains(element.id) && element.needs.allSatisfy(visible.contains) {
            visible.insert(element.id)
        }
        return VisualState(
            visible: visible, highlighted: Set(played.last?.highlight ?? []), labels: labels, moves: played.last?.moves ?? [])
    }

    public var elementIDs: [String] { kind.elements.map(\.id) }

    /// Elements whose first mention is being shown.
    private var hiddenAtStart: Set<String> {
        var mentioned: Set<String> = []
        var hidden: Set<String> = []
        for step in steps {
            hidden.formUnion(Set(step.show).subtracting(mentioned))
            mentioned.formUnion(step.show + step.hide)
        }
        return hidden
    }
}

struct VisualElement {
    var id: String
    var label: String
    /// Other elements that must be visible for this one to be.
    var needs: [String] = []
}

extension VisualKind {
    /// Every element a step can refer to, containers before their contents.
    var elements: [VisualElement] {
        switch self {
        case .scene(let scene):
            func walk(_ items: [SceneItem], in group: String?) -> [VisualElement] {
                items.flatMap { item in
                    [VisualElement(id: item.id, label: item.label, needs: group.map { [$0] } ?? [])] + walk(item.children, in: item.id)
                }
            }
            return walk(scene.items, in: nil)
                + scene.edges.map { VisualElement(id: $0.id, label: $0.label ?? "", needs: [$0.from, $0.to]) }
        case .sequence(let sequence):
            return sequence.participants.map { VisualElement(id: $0.id, label: $0.label) }
                + sequence.messages.map { VisualElement(id: $0.id, label: $0.label, needs: [$0.from, $0.to]) }
        case .layers(let layers):
            return layers.layers.map { VisualElement(id: $0.id, label: $0.label) }
        case .tree(let tree):
            func walk(_ node: TreeNode, under parent: String?) -> [VisualElement] {
                [VisualElement(id: node.id, label: node.label, needs: parent.map { [$0] } ?? [])]
                    + node.children.flatMap { walk($0, under: node.id) }
            }
            return walk(tree.root, under: nil)
        case .grid(let grid):
            return grid.cells.map { VisualElement(id: $0.id, label: $0.label) }
        case .timeline(let timeline):
            return timeline.lanes.flatMap { lane in
                [VisualElement(id: lane.id, label: lane.label)]
                    + lane.bars.map { VisualElement(id: $0.id, label: $0.label, needs: [lane.id]) }
            } + timeline.markers.map { VisualElement(id: $0.id, label: $0.label) }
        case .chart(let chart):
            return chart.series.map { VisualElement(id: $0.id, label: $0.label) }
                + chart.rules.map { VisualElement(id: $0.id, label: $0.label) }
        case .codeWalk(let walk):
            return walk.notes.map { VisualElement(id: $0.id, label: $0.text) }
        }
    }
}

extension VisualKind {
    /// The parts a person can tap when a question asks them to.
    public var tappableIDs: Set<String> {
        switch self {
        // Arrows are too thin to hit.
        case .scene(let scene): Set(elements.map(\.id)).subtracting(scene.edges.map(\.id))
        case .sequence, .layers, .tree, .grid: Set(elements.map(\.id))
        case .timeline(let timeline): Set(timeline.lanes.flatMap(\.bars).map(\.id) + timeline.markers.map(\.id))
        case .chart(let chart): Set(chart.series.map(\.id))
        case .codeWalk: []
        }
    }
}

extension Visual {
    /// The name a part starts with.
    public func label(of id: String) -> String {
        kind.elements.first { $0.id == id }?.label ?? id
    }
}
