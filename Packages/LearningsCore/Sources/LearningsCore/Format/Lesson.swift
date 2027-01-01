import Foundation

public struct Lesson: Codable, Equatable, Identifiable, Sendable {
    public var formatVersion: Int
    public var id: String
    /// The whole lesson in one sentence.
    public var point: String
    public var outcomes: [String]
    public var why: [Block]
    public var how: [Block]
    public var example: [Block]
    public var pitfalls: [Block]
    public var deeper: [Block]
    public var quiz: [Question]
    public var cards: [ReviewCard]
    public var sources: [Source]
}

public struct Source: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var url: URL
    /// The day the source was read, as "2027-01-01".
    public var checked: String
    public var version: String?
}

public struct ReviewCard: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var front: String
    public var back: String
}

extension Lesson {
    /// The reading sections in order, by their name in the file.
    public var sections: [(name: String, blocks: [Block])] {
        [("why", why), ("how", how), ("example", example), ("pitfalls", pitfalls), ("deeper", deeper)]
    }

    public var readingBlocks: [Block] { sections.flatMap(\.blocks) }

    public var visuals: [Visual] {
        readingBlocks.compactMap { if case .visual(let visual) = $0.content { visual } else { nil } }
    }
}
