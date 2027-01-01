import Foundation
import LearningsCore

public enum Phase: String, Codable, CaseIterable, Sendable {
    case collecting, arranging
    /// The person checks the syllabus.
    case review
    /// One lesson, to judge quality and cost before the rest.
    case pilot, pilotReview
    /// All other lessons, then what the gap check found missing.
    case writing
    case finished
}

public enum LessonStep: String, Codable, Sendable {
    case waiting, drafted, done, needsAttention
}

public struct LessonWork: Codable, Equatable, Sendable {
    public var step: LessonStep
    /// What is wrong, when it needs attention.
    public var note: String?
    /// A problem to solve in the next version: reported by the person or found by the gap check.
    public var request: String?
    /// The person reported it.
    public var isReported: Bool?
    /// Checklist items the lesson really teaches, and what is missing for the others, as the fact check judged.
    public var taught: [String]?
    public var missing: [String: String]?

    public init(step: LessonStep, note: String? = nil, request: String? = nil, isReported: Bool? = nil, taught: [String]? = nil, missing: [String: String]? = nil) {
        (self.step, self.note, self.request, self.isReported, self.taught, self.missing) = (step, note, request, isReported, taught, missing)
    }
}

/// How far the research of one topic is. Saved after every step, so quitting loses only the runs in progress.
public struct ResearchJob: Codable, Equatable, Identifiable, Sendable {
    public static let currentFormat = 1
    public var formatVersion = currentFormat
    public var topic: String
    public var title: String
    public var focus: String
    public var phase = Phase.collecting
    public var isPaused = false
    /// Lessons whose facts are in their module's notes.
    public var researched: Set<String> = []
    public var lessons: [String: LessonWork] = [:]
    public var gapRounds = 0
    /// The person lets it go on although the CLI doesn't tell how much of the allowance is used.
    public var isUnmeasured: Bool?

    public var id: String { topic }

    public init(topic: String, title: String, focus: String) {
        (self.topic, self.title, self.focus) = (topic, title, focus)
    }

    public func step(_ lesson: String) -> LessonStep { lessons[lesson]?.step ?? .waiting }
}

public enum ResearchTask: Hashable, Sendable {
    case collect, arrange
    /// Facts for a module's lessons that have none yet.
    case sources(String)
    case write(String), check(String)
}

extension Syllabus {
    /// Lessons in the order they are written: what someone needs most comes first.
    public var writingOrder: [PlannedLesson] { lessons.filter(\.essential) + lessons.filter { !$0.essential } }
    public var pilot: PlannedLesson? { writingOrder.first }
}

public enum Planner {
    /// What to start now, most important first. `slots` is how many runs may go on at once. `doubtful` tasks failed lately, so the others go first.
    public static func next(_ job: ResearchJob, _ syllabus: Syllabus?, running: Set<ResearchTask>, slots: Int, doubtful: Set<ResearchTask> = []) -> [ResearchTask] {
        guard !job.isPaused else { return [] }
        let free = wanted(job, syllabus, running).filter { !running.contains($0) }
        return Array((free.filter { !doubtful.contains($0) } + free.filter(doubtful.contains)).prefix(max(0, slots - running.count)))
    }

    private static func wanted(_ job: ResearchJob, _ syllabus: Syllabus?, _ running: Set<ResearchTask>) -> [ResearchTask] {
        switch job.phase {
        case .collecting: return [.collect]
        case .arranging: return [.arrange]
        case .review: return []
        case .pilot, .pilotReview, .writing, .finished: break
        }
        guard let syllabus else { return [] }
        let ordered = syllabus.writingOrder
        let moduleOf = Dictionary(syllabus.modules.flatMap { module in module.lessons.map { ($0.id, module.id) } }, uniquingKeysWith: { first, _ in first })

        func task(for lesson: PlannedLesson) -> ResearchTask? {
            switch job.step(lesson.id) {
            case .waiting: job.researched.contains(lesson.id) ? .write(lesson.id) : moduleOf[lesson.id].map(ResearchTask.sources)
            case .drafted: .check(lesson.id)
            case .done, .needsAttention: nil
            }
        }
        let asked = ordered.filter { job.lessons[$0.id]?.request != nil }
        let drafted = ordered.filter { job.step($0.id) == .drafted }
        let rest = switch job.phase {
        case .pilot: Array(ordered.prefix(1))
        case .writing: ordered
        default: [PlannedLesson]()
        }
        var seen: Set<ResearchTask> = []
        return (asked + drafted + rest).compactMap(task).filter { seen.insert($0).inserted }
    }
}

/// The files of one topic's research, in `<topic>/research`.
public struct JobStore: Sendable {
    public var folder: URL

    public init(folder: URL) {
        self.folder = folder
    }

    public func save(_ value: some Encodable, as name: String) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try encoder.encode(value).write(to: file(name), options: .atomic)
    }

    /// Nil when it was never saved. Throws when it is there but can't be read.
    public func load<T: Decodable>(_ type: T.Type, _ name: String) throws -> T? {
        let data: Data
        do { data = try Data(contentsOf: file(name)) } catch CocoaError.fileReadNoSuchFile { return nil }
        return try Self.decoder.decode(type, from: data)
    }

    public func loadJob() throws -> ResearchJob? { 
        if let version = try load(Version.self, "job")?.formatVersion, version > ResearchJob.currentFormat { throw NewerJob() }
        return try load(ResearchJob.self, "job")
    }

    private struct Version: Decodable { var formatVersion: Int }

    struct NewerJob: LocalizedError {
        var errorDescription: String? { "This research needs a newer version of Learnings." }
    }

    public func append(_ run: RunRecord) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        // The new line comes first, so a line cut short by a crash can't spoil this one.
        let line = try Data("\n".utf8) + encoder.encode(run)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: log.path) { try Data().write(to: log) }
        let handle = try FileHandle(forWritingTo: log)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: line)
    }

    public func runs() -> [RunRecord] {
        ((try? Data(contentsOf: log)) ?? Data()).split(separator: UInt8(ascii: "\n")).compactMap { try? Self.decoder.decode(RunRecord.self, from: $0) }
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    private var log: URL { folder.appending(path: "runs.jsonl") }

    private func file(_ name: String) -> URL { folder.appending(path: name + ".json") }
}
