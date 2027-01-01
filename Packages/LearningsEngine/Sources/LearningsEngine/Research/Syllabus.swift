import Foundation
import LearningsCore

/// Everything a complete course must cover, where each thing comes from, and the lessons that will teach it.
public struct Syllabus: Codable, Equatable, Sendable {
    public var title: String
    public var summary: String
    public var sources: [SyllabusSource]
    public var items: [ChecklistItem]
    public var modules: [PlannedModule]
}

public enum SourceKind: String, Codable, CaseIterable, Sendable {
    case official, standard, exam, book, course, other
}

public struct SyllabusSource: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var url: URL
    public var kind: SourceKind
    public var version: String?
    /// Its table of contents, so nothing in it can be dropped without a reason.
    public var sections: [SourceSection]
}

public struct SourceSection: Codable, Equatable, Sendable {
    public var title: String
    public var items: [String]
    /// Why this section leads to nothing on the checklist.
    public var skipped: String?
}

public struct ChecklistItem: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var text: String
    public var level: LevelID
    public var sources: [String]
    /// True when the person took its only lesson out of the syllabus.
    public var leftOut: Bool?
}

public struct PlannedModule: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var level: LevelID
    public var lessons: [PlannedLesson]
}

public struct PlannedLesson: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var goal: String
    public var minutes: Int
    public var essential: Bool
    public var dependsOn: [String]
    /// The checklist items it teaches.
    public var items: [String]

    public init(id: String, title: String, goal: String, minutes: Int = 8, essential: Bool = false, dependsOn: [String] = [], items: [String] = []) {
        (self.id, self.title, self.goal, self.minutes) = (id, title, goal, minutes)
        (self.essential, self.dependsOn, self.items) = (essential, dependsOn, items)
    }
}

extension Syllabus {
    public var lessons: [PlannedLesson] { modules.flatMap(\.lessons) }
}
