import Foundation

public struct LessonKey: Hashable, Codable, Sendable {
    public var topic: String
    public var lesson: String

    public init(topic: String, lesson: String) {
        self.topic = topic
        self.lesson = lesson
    }
}

/// One thing that happened. Events are only ever added, so two devices can be merged by pooling them.
public struct ProgressEvent: Codable, Equatable, Identifiable, Sendable {
    public enum Action: Codable, Equatable, Sendable {
        case opened
        case read
        case quizFinished(correct: Int, total: Int)
        case markedDone
        case markedNotDone
    }

    public var id: UUID
    public var at: Date
    public var device: String
    public var lesson: LessonKey
    public var action: Action

    public init(id: UUID = UUID(), at: Date = .now, device: String, lesson: LessonKey, action: Action) {
        self.id = id
        self.at = at
        self.device = device
        self.lesson = lesson
        self.action = action
    }
}

public enum LessonStatus: Equatable, Sendable {
    case notStarted, started, done
}

public struct ProgressSummary: Sendable {
    public static let passingScore = 0.8

    public private(set) var lastOpened: LessonKey?
    private var lessons: [LessonKey: Record] = [:]

    private struct Record {
        var isRead = false
        var bestScore: Double?
        var mark: Mark = .none
    }

    private enum Mark { case none, done, notDone }

    public init(events: [ProgressEvent]) {
        var seen: Set<UUID> = []
        let ordered = events.sorted { ($0.at, $0.id.uuidString) < ($1.at, $1.id.uuidString) }
        for event in ordered where seen.insert(event.id).inserted {
            var record = lessons[event.lesson] ?? Record()
            switch event.action {
            case .opened:
                lastOpened = event.lesson
            case .read:
                record.isRead = true
            case .quizFinished(let correct, let total):
                guard total > 0 else { break }
                let score = Double(correct) / Double(total)
                record.bestScore = max(record.bestScore ?? 0, score)
                // Passing again is a clear sign that "not done" no longer holds.
                if record.mark == .notDone, score >= Self.passingScore { record.mark = .none }
            case .markedDone:
                record.mark = .done
            case .markedNotDone:
                record.mark = .notDone
            }
            lessons[event.lesson] = record
        }
    }

    public func status(of lesson: LessonKey) -> LessonStatus {
        guard let record = lessons[lesson] else { return .notStarted }
        switch record.mark {
        case .done: return .done
        case .notDone: return .started
        case .none: return record.isRead && (record.bestScore ?? 0) >= Self.passingScore ? .done : .started
        }
    }

    public func bestScore(of lesson: LessonKey) -> Double? { lessons[lesson]?.bestScore }
}

/// Keeps events in a text file, one per line. Lines are added and never rewritten.
public actor ProgressStore {
    private let file: URL

    public init(file: URL) {
        self.file = file
    }

    /// Skips a line that can't be read, such as one cut short when the app was killed.
    public func load() throws -> [ProgressEvent] {
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        let decoder = JSONDecoder()
        return try Data(contentsOf: file).split(separator: UInt8(ascii: "\n")).compactMap {
            try? decoder.decode(ProgressEvent.self, from: $0)
        }
    }

    public func append(_ event: ProgressEvent) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: file.path) { try Data().write(to: file) }
        let handle = try FileHandle(forUpdating: file)
        defer { try? handle.close() }

        var line = try JSONEncoder().encode(event) + Data("\n".utf8)
        let end = try handle.seekToEnd()
        if end > 0 {
            try handle.seek(toOffset: end - 1)
            if try handle.read(upToCount: 1) != Data("\n".utf8) { line = Data("\n".utf8) + line }
            try handle.seekToEnd()
        }
        try handle.write(contentsOf: line)
        try handle.synchronize()
    }
}
