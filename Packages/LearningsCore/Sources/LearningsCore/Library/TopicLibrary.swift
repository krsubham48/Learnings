import Foundation

public enum LessonState: Equatable, Sendable {
    case ready(Lesson)
    /// Listed in the topic but not written yet.
    case missing
    /// The file is there but can't be used, and why.
    case broken(String)
}

public struct LoadedTopic: Identifiable, Sendable {
    public var topic: Topic
    public var folder: URL
    public var lessons: [String: LessonState]
    /// Set when the topic file itself can't be read.
    public var problem: String?
    /// Lessons that open but break a rule of the format, so parts of them may be missing.
    public var attention: [String: [ValidationIssue]] = [:]

    public var id: String { topic.id }
    public var mediaFolder: URL { folder.appending(path: "media") }
}

/// Finds topic folders: `<root>/<topic id>/topic.json`, `lessons/<lesson id>.json` and `media/`.
public struct TopicLibrary: Sendable {
    /// When two roots hold the same topic, the later one is used.
    public var roots: [URL]

    public init(roots: [URL]) {
        self.roots = roots
    }

    public func load() -> [LoadedTopic] {
        var topics: [String: LoadedTopic] = [:]
        for root in roots {
            let folders = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
            for folder in folders {
                guard let topic = load(folder: folder) else { continue }
                topics[topic.id] = topic
            }
        }
        return topics.values.sorted { $0.topic.title.localizedStandardCompare($1.topic.title) == .orderedAscending }
    }

    /// One topic, or nil when the folder holds none.
    public func load(folder: URL) -> LoadedTopic? {
        guard let data = try? Data(contentsOf: folder.appending(path: "topic.json")) else { return nil }
        do {
            let topic = try read(Topic.self, from: data, named: "topic")
            let lessons = topic.lessons.map { ($0.id, loadLesson($0.id, in: folder)) }
            var loaded = LoadedTopic(topic: topic, folder: folder, lessons: Dictionary(lessons) { first, _ in first })
            for ref in topic.lessons {
                guard case .ready(let lesson) = loaded.lessons[ref.id] else { continue }
                let issues = LessonValidator.issues(in: lesson, ref: ref, mediaFolder: loaded.mediaFolder)
                if !issues.isEmpty { loaded.attention[ref.id] = issues }
            }
            return loaded
        } catch {
            let name = folder.lastPathComponent
            let empty = Topic(formatVersion: LessonFormat.current, id: name, title: name, summary: "", levels: [])
            return LoadedTopic(topic: empty, folder: folder, lessons: [:], problem: plainDescription(of: error))
        }
    }

    private func loadLesson(_ id: String, in folder: URL) -> LessonState {
        guard id.isSafeID else { return .broken("Its id can only have \(String.safeIDRule).") }
        guard let data = try? Data(contentsOf: folder.appending(path: "lessons/\(id).json")) else { return .missing }
        do {
            return .ready(try read(Lesson.self, from: data, named: "lesson"))
        } catch {
            return .broken(plainDescription(of: error))
        }
    }

    /// Looks at the version first: a newer file may not decode at all, and the reason matters.
    private func read<T: Decodable>(_ type: T.Type, from data: Data, named name: String) throws -> T {
        let decoder = JSONDecoder()
        if try decoder.decode(FormatVersion.self, from: data).formatVersion > LessonFormat.current {
            throw NewerFormat(name: name)
        }
        return try decoder.decode(type, from: data)
    }
}

private struct FormatVersion: Decodable {
    var formatVersion: Int
}

struct NewerFormat: LocalizedError {
    var name: String
    var errorDescription: String? { "This \(name) needs a newer version of Learnings." }
}
