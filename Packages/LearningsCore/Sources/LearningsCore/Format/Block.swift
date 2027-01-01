import Foundation

public struct Block: Equatable, Identifiable, Sendable {
    public var id: String
    public var content: BlockContent

    public init(id: String, content: BlockContent) {
        self.id = id
        self.content = content
    }
}

public enum BlockContent: Equatable, Sendable {
    case heading(String)
    case paragraph(String)
    case callout(CalloutKind, String)
    case code(CodeBlock)
    case terminal([TerminalEntry])
    case table(TableBlock)
    case steps([String])
    case term(term: String, definition: String)
    case image(ImageBlock)
    case video(VideoLink)
    case visual(Visual)
}

public enum CalloutKind: String, Codable, CaseIterable, Sendable {
    case keyIdea, pitfall, inPractice, analogy
}

public struct CodeBlock: Codable, Equatable, Sendable {
    public var language: String
    public var code: String
    /// Line numbers to light up, counted from 1.
    public var highlight: [Int]
    public var caption: String?
}

public struct TerminalEntry: Codable, Equatable, Sendable {
    public var command: String
    public var output: String?

    public init(command: String, output: String? = nil) {
        self.command = command
        self.output = output
    }
}

public struct TableBlock: Codable, Equatable, Sendable {
    public var header: [String]
    public var rows: [[String]]
}

public struct ImageBlock: Codable, Equatable, Sendable {
    public var file: String
    public var alt: String
    public var credit: String
    public var licence: String
    public var caption: String?
}

public struct VideoLink: Codable, Equatable, Sendable {
    public var url: URL
    public var title: String
    public var why: String
    public var startMinute: Int?
}

extension Block: Codable {
    private enum Key: String, CodingKey {
        case id, type, kind, text, entries, items, term, definition, visual
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        id = try c.decode(String.self, forKey: .id)
        let type = try c.decode(String.self, forKey: .type)
        content = switch type {
        case "heading": .heading(try c.decode(String.self, forKey: .text))
        case "paragraph": .paragraph(try c.decode(String.self, forKey: .text))
        case "callout": .callout(try c.decode(CalloutKind.self, forKey: .kind), try c.decode(String.self, forKey: .text))
        case "code": .code(try CodeBlock(from: decoder))
        case "terminal": .terminal(try c.decode([TerminalEntry].self, forKey: .entries))
        case "table": .table(try TableBlock(from: decoder))
        case "steps": .steps(try c.decode([String].self, forKey: .items))
        case "term": .term(term: try c.decode(String.self, forKey: .term), definition: try c.decode(String.self, forKey: .definition))
        case "image": .image(try ImageBlock(from: decoder))
        case "video": .video(try VideoLink(from: decoder))
        case "visual": .visual(try c.decode(Visual.self, forKey: .visual))
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .type, in: c, debugDescription: "unknown block type '\(type)' in block '\(id)'")
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        try c.encode(id, forKey: .id)
        try c.encode(content.typeName, forKey: .type)
        switch content {
        case .heading(let text), .paragraph(let text):
            try c.encode(text, forKey: .text)
        case .callout(let kind, let text):
            try c.encode(kind, forKey: .kind)
            try c.encode(text, forKey: .text)
        case .code(let code): try code.encode(to: encoder)
        case .terminal(let entries): try c.encode(entries, forKey: .entries)
        case .table(let table): try table.encode(to: encoder)
        case .steps(let items): try c.encode(items, forKey: .items)
        case .term(let term, let definition):
            try c.encode(term, forKey: .term)
            try c.encode(definition, forKey: .definition)
        case .image(let image): try image.encode(to: encoder)
        case .video(let video): try video.encode(to: encoder)
        case .visual(let visual): try c.encode(visual, forKey: .visual)
        }
    }
}

extension BlockContent {
    public var typeName: String {
        switch self {
        case .heading: "heading"
        case .paragraph: "paragraph"
        case .callout: "callout"
        case .code: "code"
        case .terminal: "terminal"
        case .table: "table"
        case .steps: "steps"
        case .term: "term"
        case .image: "image"
        case .video: "video"
        case .visual: "visual"
        }
    }
}

// MARK: Safety

/// Lessons are written by an AI from web pages, so nothing in them may open a file or another app.
extension URL {
    public var isWeb: Bool { scheme?.lowercased() == "https" && host()?.isEmpty == false }
}

extension ImageBlock {
    var isInMedia: Bool { !file.isEmpty && !file.contains("/") && !file.hasPrefix(".") }

    /// Where the picture is, or nil when its name points outside the media folder.
    public func location(in mediaFolder: URL) -> URL? {
        isInMedia ? mediaFolder.appending(path: file) : nil
    }
}
