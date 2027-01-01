import Foundation

/// What a colour means. The same in every visual.
public enum Tone: String, Codable, CaseIterable, Sendable {
    case neutral, compute, network, storage, control, success, danger
}

public enum NodeIcon: String, Codable, CaseIterable, Sendable {
    case person, laptop, server, container, image, database, file, folder, lock, key
    case shield, globe, gear, clock, bug, cloud, process, network
}

public struct Visual: Equatable, Sendable {
    public var title: String
    /// What the drawing shows, for someone who can't see it.
    public var alt: String
    public var kind: VisualKind
    public var steps: [VisualStep]
}

public struct VisualStep: Codable, Equatable, Sendable {
    public var caption: String
    /// Spoken instead of the caption when narration is on.
    public var narration: String?
    public var show: [String]
    public var hide: [String]
    public var highlight: [String]
    public var relabel: [Relabel]
    public var moves: [Move]
}

public struct Relabel: Codable, Equatable, Sendable {
    public var id: String
    public var label: String
}

/// Something travelling along an edge, such as a request.
public struct Move: Codable, Equatable, Sendable {
    public var edge: String
    public var label: String?
    public var reverse: Bool
}

public enum VisualKind: Equatable, Sendable {
    case scene(SceneVisual)
    case sequence(SequenceVisual)
    case layers(LayersVisual)
    case tree(TreeVisual)
    case grid(GridVisual)
    case timeline(TimelineVisual)
    case chart(ChartVisual)
    case codeWalk(CodeWalkVisual)
}

public struct SceneVisual: Codable, Equatable, Sendable {
    public var items: [SceneItem]
    public var edges: [SceneEdge]
}

/// A box, or a group when it has children. `rank` is its place along the flow, next to its siblings.
public struct SceneItem: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var label: String
    public var detail: String?
    public var icon: NodeIcon?
    public var tone: Tone
    public var rank: Int
    public var children: [SceneItem]
}

public struct SceneEdge: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var from: String
    public var to: String
    public var label: String?
    public var dashed: Bool
}

public struct SequenceVisual: Codable, Equatable, Sendable {
    public var participants: [Participant]
    public var messages: [Message]
}

public struct Participant: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var label: String
    public var tone: Tone
}

public struct Message: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var from: String
    public var to: String
    public var label: String
    public var reply: Bool
}

public enum LayersMode: String, Codable, Sendable {
    /// Slabs on top of each other, first one at the bottom.
    case stack
    /// Boxes inside boxes, first one outside.
    case wrap
}

public struct LayersVisual: Codable, Equatable, Sendable {
    public var mode: LayersMode
    public var layers: [Layer]
}

public struct Layer: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var label: String
    public var detail: String?
    public var tone: Tone
}

public struct TreeVisual: Codable, Equatable, Sendable {
    public var root: TreeNode
}

public struct TreeNode: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var label: String
    public var detail: String?
    public var tone: Tone
    public var children: [TreeNode]
}

public struct GridVisual: Codable, Equatable, Sendable {
    public var columns: Int
    public var columnLabels: [String]
    public var rowLabels: [String]
    /// Filled row by row.
    public var cells: [Cell]
}

public struct Cell: Equatable, Identifiable, Sendable {
    public var id: String
    public var label: String
    public var detail: String?
    public var span: Int
    public var tone: Tone
}

extension Cell: Codable {
    private enum Key: String, CodingKey { case id, label, detail, span, tone }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        id = try c.decode(String.self, forKey: .id)
        label = try c.decode(String.self, forKey: .label)
        detail = try c.decodeIfPresent(String.self, forKey: .detail)
        span = try c.decodeIfPresent(Int.self, forKey: .span) ?? 1
        tone = try c.decode(Tone.self, forKey: .tone)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        try c.encode(id, forKey: .id)
        try c.encode(label, forKey: .label)
        try c.encodeIfPresent(detail, forKey: .detail)
        try c.encode(span, forKey: .span)
        try c.encode(tone, forKey: .tone)
    }
}

public struct TimelineVisual: Codable, Equatable, Sendable {
    public var unit: String
    public var end: Double
    public var lanes: [Lane]
    public var markers: [Marker]
}

public struct Lane: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var label: String
    public var bars: [Bar]
}

public struct Bar: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var label: String
    public var start: Double
    public var end: Double
    public var tone: Tone
}

public struct Marker: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var label: String
    public var at: Double
}

public enum ChartForm: String, Codable, Sendable {
    case line, area, bar
}

public struct ChartVisual: Codable, Equatable, Sendable {
    public var form: ChartForm
    public var xLabel: String
    public var yLabel: String
    public var series: [Series]
    public var rules: [Rule]
}

public struct Series: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var label: String
    public var tone: Tone
    public var points: [Point]
}

/// Bar charts use `label` as the category.
public struct Point: Codable, Equatable, Sendable {
    public var x: Double
    public var label: String?
    public var y: Double
}

public struct Rule: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var label: String
    public var y: Double
}

public struct CodeWalkVisual: Codable, Equatable, Sendable {
    public var language: String
    public var code: String
    public var notes: [CodeNote]
}

public struct CodeNote: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var from: Int
    public var to: Int
    public var text: String
}

extension Visual: Codable {
    private enum Key: String, CodingKey { case title, alt, kind, steps }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        title = try c.decode(String.self, forKey: .title)
        alt = try c.decode(String.self, forKey: .alt)
        steps = try c.decode([VisualStep].self, forKey: .steps)
        let name = try c.decode(String.self, forKey: .kind)
        kind = switch name {
        case "scene": .scene(try SceneVisual(from: decoder))
        case "sequence": .sequence(try SequenceVisual(from: decoder))
        case "layers": .layers(try LayersVisual(from: decoder))
        case "tree": .tree(try TreeVisual(from: decoder))
        case "grid": .grid(try GridVisual(from: decoder))
        case "timeline": .timeline(try TimelineVisual(from: decoder))
        case "chart": .chart(try ChartVisual(from: decoder))
        case "codeWalk": .codeWalk(try CodeWalkVisual(from: decoder))
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .kind, in: c, debugDescription: "unknown visual kind '\(name)' in '\(title)'")
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        try c.encode(title, forKey: .title)
        try c.encode(alt, forKey: .alt)
        try c.encode(steps, forKey: .steps)
        try c.encode(kind.typeName, forKey: .kind)
        switch kind {
        case .scene(let v): try v.encode(to: encoder)
        case .sequence(let v): try v.encode(to: encoder)
        case .layers(let v): try v.encode(to: encoder)
        case .tree(let v): try v.encode(to: encoder)
        case .grid(let v): try v.encode(to: encoder)
        case .timeline(let v): try v.encode(to: encoder)
        case .chart(let v): try v.encode(to: encoder)
        case .codeWalk(let v): try v.encode(to: encoder)
        }
    }
}

extension VisualKind {
    public var typeName: String {
        switch self {
        case .scene: "scene"
        case .sequence: "sequence"
        case .layers: "layers"
        case .tree: "tree"
        case .grid: "grid"
        case .timeline: "timeline"
        case .chart: "chart"
        case .codeWalk: "codeWalk"
        }
    }
}
