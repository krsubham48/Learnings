import Foundation
import LearningsCore

/// What was found for one module. Lessons may only use what is in here.
public struct SourceNotes: Codable, Equatable, Sendable {
    public var sources: [NoteSource]
    public var facts: [Fact]
    public var images: [ImageIdea]
    public var videos: [VideoIdea]
    public var notFound: [String]
    /// Pictures whose licence allows saving them. Added by us after the search.
    public var saved: [SavedImage]?
}

public struct NoteSource: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var url: URL
    public var kind: SourceKind
    public var version: String?
    /// The day it was read. Set by us.
    public var checked: String?
}

public struct Fact: Codable, Equatable, Sendable {
    public var lesson: String
    public var text: String
    public var source: String
    public var quote: String?
}

public struct ImageIdea: Codable, Equatable, Sendable {
    public var lesson: String
    public var commonsFile: String
    public var why: String
}

public struct SavedImage: Codable, Equatable, Sendable {
    public var lesson: String
    public var file: String
    public var why: String
    public var credit: String
    public var licence: String
}

public struct VideoIdea: Codable, Equatable, Sendable {
    public var lesson: String
    public var url: URL
    public var title: String
    public var why: String
    public var startMinute: Int?
}

public enum Verdict: String, Codable, CaseIterable, Sendable {
    case supported, corrected, removed
}

/// One statement in a lesson and what its sources say about it.
public struct Claim: Codable, Equatable, Sendable {
    public var text: String
    public var verdict: Verdict
    public var source: String?
    public var note: String?
}

struct GapAnswer: Codable, Equatable, Sendable {
    var items: [GapFinding]
}

public struct GapFinding: Codable, Equatable, Sendable {
    public var item: String
    public var covered: Bool
    public var missing: String?
    /// The lesson to extend, or a new one and the module it belongs to.
    public var lesson: String?
    public var newLesson: PlannedLesson?
    public var module: String?
}

struct CollectAnswer: Decodable {
    var title: String
    var summary: String
    var sources: [SyllabusSource]
    var items: [ChecklistItem]
}

struct ArrangeAnswer: Decodable {
    var modules: [PlannedModule]
}

/// The corrected lesson is read on its own, because parts of it are filled in by us first.
struct CheckAnswer: Decodable {
    var claims: [Claim]
}

/// A lesson from Claude, completed with what it isn't asked for because it would only be guessing.
struct LessonAnswer: Equatable, Sendable {
    var lesson: Lesson
    /// Checklist items it says it teaches.
    var covers: [String]
    /// Pictures it wanted that no building block can show.
    var wishes: [String]

    /// Throws a `DecodingError` that says what is wrong.
    init(reading data: Data, id: String, notes: SourceNotes, today: String) throws {
        guard var answer = try JSONSerialization.jsonObject(with: data) as? [String: Any], var lesson = answer["lesson"] as? [String: Any] else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "there is no lesson in the answer"))
        }
        lesson["id"] = id
        lesson["formatVersion"] = LessonFormat.current
        let checked = Dictionary(notes.sources.map { ($0.url.absoluteString, $0.checked) }, uniquingKeysWith: { first, _ in first })
        lesson["sources"] = (lesson["sources"] as? [[String: Any]] ?? []).map { source in
            source.merging(["checked": (source["url"] as? String).flatMap { checked[$0] ?? nil } ?? today]) { $1 }
        }
        let saved = Dictionary((notes.saved ?? []).map { ($0.file, $0) }, uniquingKeysWith: { first, _ in first })
        for (section, value) in lesson {
            guard let blocks = value as? [[String: Any]] else { continue }
            lesson[section] = blocks.map { block in
                guard block["type"] as? String == "image" else { return block }
                let image = (block["file"] as? String).flatMap { saved[$0] }
                return block.merging(["credit": image?.credit ?? "", "licence": image?.licence ?? ""]) { $1 }
            }
        }
        answer["lesson"] = nil
        self.lesson = try JSONDecoder().decode(Lesson.self, from: JSONSerialization.data(withJSONObject: lesson))
        covers = answer["covers"] as? [String] ?? []
        wishes = answer["wishes"] as? [String] ?? []
    }
}
