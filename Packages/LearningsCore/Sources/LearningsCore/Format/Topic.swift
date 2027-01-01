import Foundation

public enum LessonFormat {
    public static let current = 1
}

public struct Topic: Codable, Equatable, Identifiable, Sendable {
    public var formatVersion: Int
    public var id: String
    public var title: String
    public var summary: String
    public var levels: [Level]

    /// Every lesson in reading order.
    public var lessons: [LessonRef] { levels.flatMap(\.modules).flatMap(\.lessons) }
}

public enum LevelID: String, Codable, CaseIterable, Sendable {
    case basics, core, advanced, expert

    public var title: String { rawValue.capitalized }
}

public struct Level: Codable, Equatable, Identifiable, Sendable {
    public var id: LevelID
    public var modules: [Module]
}

public struct Module: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var lessons: [LessonRef]
}

public struct LessonRef: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var minutes: Int
    public var essential: Bool
    public var dependsOn: [String]
}

// Written out because the compiler only makes these for use inside this module.

extension Topic {
    public init(id: String, title: String, summary: String, levels: [Level]) {
        self.init(formatVersion: LessonFormat.current, id: id, title: title, summary: summary, levels: levels)
    }
}

extension Level {
    public init(_ id: LevelID, modules: [Module]) {
        self.init(id: id, modules: modules)
    }
}

extension Module {
    public init(_ id: String, title: String, lessons: [LessonRef]) {
        self.init(id: id, title: title, lessons: lessons)
    }
}

extension LessonRef {
    public init(_ id: String, title: String, minutes: Int, essential: Bool, dependsOn: [String]) {
        self.init(id: id, title: title, minutes: minutes, essential: essential, dependsOn: dependsOn)
    }
}
