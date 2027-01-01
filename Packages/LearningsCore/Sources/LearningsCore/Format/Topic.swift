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
