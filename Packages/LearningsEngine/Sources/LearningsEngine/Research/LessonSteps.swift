import Foundation
import LearningsCore
import SampleTopic

/// A lesson on its way to the reader.
public struct LessonOutcome: Codable, Equatable, Sendable {
    public var lesson: Lesson
    /// Checklist items it teaches: says the writer at first, and then the fact check.
    public var covers: [String]
    /// What the fact check misses, by checklist item.
    public var missing: [String: String] = [:]
    /// Pictures it wanted that no building block can show.
    public var wishes: [String]
    /// What the fact check looked at.
    public var claims: [Claim]
    /// What is still wrong after every repair.
    public var faults: [String]
}

extension Steps {
    var media: URL { store.folder.deletingLastPathComponent().appending(path: "media") }

    private static let changesOnly = """
        Fix them. Send back only the parts of the lesson that change, each of them complete: for one wrong block in `how`, the whole `how` with that block fixed. \
        What you leave out stays as it is. Keep the ids, and change nothing that is right.
        """

    // MARK: Sources

    /// Gathers the facts for some lessons of a module and adds them to what is known.
    func sources(module: PlannedModule, lessons ids: [String], in syllabus: Syllabus, known: SourceNotes?, requests: [String: String]) async throws -> SourceNotes {
        let lessons = module.lessons.filter { ids.contains($0.id) }, texts = Dictionary(syllabus.items.map { ($0.id, $0.text) }, uniquingKeysWith: { first, _ in first })
        let wanted = lessons.map { lesson in
            let items = lesson.items.compactMap { texts[$0] }.map { "- \($0)" }.joined(separator: "\n")
            let request = requests[lesson.id].map { "\nFind out above all about this problem with the last version: \($0)" } ?? ""
            return "## `\(lesson.id)`: \(lesson.title)\nThe reader can afterwards: \(lesson.goal)\n\(items)\(request)"
        }
        let task = try Prompt.load("sources", [
            "today": today, "topic": syllabus.title, "module": module.title, "lessons": wanted.joined(separator: "\n\n"),
            "sources": syllabus.sources.map { "- \($0.title) (\($0.kind.rawValue)\($0.version.map { ", " + $0 } ?? "")): \($0.url.absoluteString)" }.joined(separator: "\n"),
            "known": known == nil ? "" : "\nOther lessons of this module were researched before. Write down only what the lessons above need.",
        ])
        let enough = Dictionary(uniqueKeysWithValues: lessons.map { ($0.id, max(6, $0.items.count * 2)) })
        func thin(_ notes: SourceNotes) -> [ValidationIssue] {
            lessons.compactMap { lesson in
                let count = notes.facts.count { $0.lesson == lesson.id }
                return count < enough[lesson.id]! ? ValidationIssue(path: "lesson \(lesson.id)", message: "has only \(count) facts with a source you opened; a lesson can't be written from that") : nil
            }
        }
        // Notes that stay thin are still used. The gap check finds what a lesson could not teach.
        var (found, _) = try await repairing(nil as SourceNotes?, issues: thin) { previous, faults in
            let how = "Search again for what is missing. Send only new sources and facts; what is there is kept."
            let prompt = try previous.map { try Self.repair(task, previous: $0, faults, how: how) } ?? task
            let answer: SourceNotes = try await ask("sources", about: module.id, models.sources, .sources, prompt, usesWeb: true, costLimit: 5)
            return Self.join(previous, cleaned(answer, for: ids, sources: previous?.sources ?? []))
        }
        for idea in found.images {
            guard let image = try await images.save(idea.commonsFile, to: media) else { continue }
            found.saved = (found.saved ?? []) + [SavedImage(lesson: idea.lesson, file: image.file, why: idea.why, credit: image.credit, licence: image.licence)]
        }
        return Self.join(known, found)
    }

    /// Without facts that have no page behind them or belong to another lesson.
    private func cleaned(_ notes: SourceNotes, for lessons: [String], sources: [NoteSource]) -> SourceNotes {
        var notes = notes
        notes.sources = notes.sources.filter { $0.url.isWeb && $0.id.isSafeID }
        for index in notes.sources.indices { notes.sources[index].checked = today }
        let known = Set((notes.sources + sources).map(\.id))
        notes.facts.removeAll { !known.contains($0.source) || !lessons.contains($0.lesson) }
        notes.images.removeAll { !lessons.contains($0.lesson) }
        notes.videos.removeAll { !lessons.contains($0.lesson) || !$0.url.isWeb }
        notes.saved = nil
        return notes
    }

    /// Adds notes to older ones. An id that already stands for another page gets a new name.
    static func join(_ old: SourceNotes?, _ new: SourceNotes) -> SourceNotes {
        guard var result = old else { return new }
        var names: [String: String] = [:]
        for var source in new.sources {
            let taken = Set((result.sources + new.sources).map(\.id))
            if let same = result.sources.first(where: { $0.url.page == source.url.page }) {
                names[source.id] = same.id
                continue
            }
            if result.sources.contains(where: { $0.id == source.id }) {
                names[source.id] = source.id.safeID(taken: taken)
                source.id = names[source.id]!
            }
            result.sources.append(source)
        }
        result.facts += new.facts.map { fact in
            var fact = fact
            fact.source = names[fact.source] ?? fact.source
            return fact
        }.filter { !result.facts.contains($0) }
        result.images += new.images
        result.videos += new.videos
        result.notFound += new.notFound
        if let saved = new.saved { result.saved = (result.saved ?? []) + saved }
        return result
    }

    // MARK: Writing

    /// Writes a lesson, or changes `previous` to solve the problem in `request`.
    func write(_ planned: PlannedLesson, in syllabus: Syllabus, notes: SourceNotes, previous: Lesson?, request: String?) async throws -> LessonOutcome {
        let task = try writingTask(planned, syllabus, notes)
        let start = previous.map { LessonOutcome(lesson: $0, covers: planned.items, wishes: [], claims: [], faults: []) }
        let reported = previous == nil ? [] : [ValidationIssue(path: "the lesson", message: request ?? "make it better where you can")]
        let (outcome, faults) = try await repairing(start, reported: reported, issues: { issues($0.lesson, planned, notes) }) { last, faults in
            let isFirst = last == nil
            let prompt = try last.map { try Self.repair(task, previous: ["lesson": $0.lesson], faults, how: Self.changesOnly) } ?? task
            let data = try await askForData("write", about: planned.id, models.writing, isFirst ? .lesson : .lessonChanges, prompt, usesWeb: false, costLimit: 3)
            return try read(data, last, planned, notes, old: previous)
        }
        return finished(outcome, faults)
    }

    private func writingTask(_ planned: PlannedLesson, _ syllabus: Syllabus, _ notes: SourceNotes) throws -> String {
        let all = syllabus.lessons, index = all.firstIndex { $0.id == planned.id } ?? 0
        return try Prompt.load("write", [
            "topic": syllabus.title, "style": Prompt.load("style"), "example": example ?? Self.handWritten, "title": planned.title, "goal": planned.goal, "minutes": String(planned.minutes),
            "level": syllabus.modules.first { $0.lessons.contains { $0.id == planned.id } }?.level.rawValue ?? "core",
            "items": Self.items(of: planned, syllabus),
            "before": index == 0 ? "none. This is the first lesson." : all[..<index].map(\.title).joined(separator: " · "),
            "after": index + 1 < all.count ? all[index + 1].title : "none. This is the last one.",
            "notes": Self.text(notes, for: planned.id),
        ])
    }

    /// A lesson the way Claude sends one, without the parts we fill in.
    private static var handWritten: String {
        get throws {
            let file = SampleTopic.root.appending(path: "sample/lessons/images-and-layers.json")
            var lesson = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any] ?? [:]
            for key in ["id", "formatVersion"] { lesson[key] = nil }
            lesson["sources"] = (lesson["sources"] as? [[String: Any]])?.map { source in source.filter { $0.key != "checked" } }
            return String(decoding: try JSONSerialization.data(withJSONObject: lesson, options: [.sortedKeys, .withoutEscapingSlashes]), as: UTF8.self)
        }
    }

    private static func items(of lesson: PlannedLesson, _ syllabus: Syllabus) -> String {
        let texts = Dictionary(syllabus.items.map { ($0.id, $0.text) }, uniquingKeysWith: { first, _ in first })
        return lesson.items.map { "- `\($0)`: \(texts[$0] ?? $0)" }.joined(separator: "\n")
    }

    private static func text(_ notes: SourceNotes, for lesson: String) -> String {
        let facts = notes.facts.filter { $0.lesson == lesson }, used = Set(facts.map(\.source))
        func list(_ title: String, _ lines: [String]) -> String? { lines.isEmpty ? nil : "## \(title)\n\n" + lines.joined(separator: "\n") }
        return [
            list("Facts", facts.map { "- [\($0.source)] \($0.text)" + ($0.quote.map { " In its own words: “\($0)”" } ?? "") }),
            list("Sources", notes.sources.filter { used.contains($0.id) }.map { "- `\($0.id)`: \($0.title)\($0.version.map { ", " + $0 } ?? ""), \($0.url.absoluteString)" }),
            list("Saved pictures", (notes.saved ?? []).filter { $0.lesson == lesson }.map { "- `\($0.file)`: \($0.why)" }),
            list("Videos", notes.videos.filter { $0.lesson == lesson }.map { "- \($0.title), \($0.url.absoluteString)\($0.startMinute.map { ", from minute \($0)" } ?? ""): \($0.why)" }),
        ].compactMap(\.self).joined(separator: "\n\n")
    }

    // MARK: Checking

    /// Someone who did not write the lesson goes through its claims with the sources open.
    func check(_ outcome: LessonOutcome, lesson planned: PlannedLesson, in syllabus: Syllabus, notes: SourceNotes, request: String?) async throws -> LessonOutcome {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let task = try Prompt.load("factcheck", [
            "today": today, "topic": syllabus.title, "lesson": String(decoding: encoder.encode(outcome.lesson), as: UTF8.self), "notes": Self.text(notes, for: planned.id),
            "items": Self.items(of: planned, syllabus), "request": request.map { "\n# A problem with the last version\n\nMake sure this is solved now: \($0)" } ?? "",
        ])
        let (checked, faults) = try await repairing(nil as LessonOutcome?, issues: { issues($0.lesson, planned, notes, claims: $0.claims) }) { last, faults in
            if let last {
                let prompt = try Self.repair("Repair a lesson.\n\n" + Prompt.load("style"), previous: ["lesson": last.lesson], faults, how: Self.changesOnly)
                return try read(try await askForData("check", about: planned.id, models.writing, .lessonChanges, prompt, usesWeb: false, costLimit: 3), last, planned, notes, old: outcome.lesson)
            }
            let data = try await askForData("check", about: planned.id, models.writing, .factcheck, task, usesWeb: true, costLimit: 5)
            guard let answer = try? JSONDecoder().decode(CheckAnswer.self, from: data) else { throw ClaudeProblem.noValidAnswer }
            var result = try read(data, outcome, planned, notes, old: outcome.lesson)
            result.claims = answer.claims
            let judged = Dictionary(answer.items.map { ($0.item, $0) }, uniquingKeysWith: { first, _ in first })
            result.covers = planned.items.filter { judged[$0]?.taught == true }
            result.missing = planned.items.filter { judged[$0]?.taught != true }.reduce(into: [:]) { $0[$1] = judged[$1]?.missing ?? "The fact check did not say." }
            return result
        }
        var result = finished(checked, faults)
        // What three tries could not repair is shown with a note, but never with a link nobody checked.
        if !faults.isEmpty {
            let known = pages(notes, result.claims)
            result.lesson.removeLinks { known.contains($0.page) }
        }
        return result
    }

    // MARK: Both

    private func read(_ data: Data, _ last: LessonOutcome?, _ planned: PlannedLesson, _ notes: SourceNotes, old: Lesson?) throws -> LessonOutcome {
        guard var answer = try? LessonAnswer(reading: data, base: last?.lesson, id: planned.id, notes: notes, today: today) else { throw ClaudeProblem.noValidAnswer }
        if let old { answer.lesson.keepIDs(of: old) }
        return LessonOutcome(
            lesson: answer.lesson, covers: answer.covers.map { covers in planned.items.filter(covers.contains) } ?? last?.covers ?? [], missing: last?.missing ?? [:],
            wishes: answer.wishes ?? last?.wishes ?? [], claims: last?.claims ?? [], faults: [])
    }

    private func finished(_ outcome: LessonOutcome, _ faults: [ValidationIssue]) -> LessonOutcome {
        var outcome = outcome
        outcome.faults = faults.map { "\($0.path): \($0.message)" }
        return outcome
    }

    /// The pages a lesson may link to: those in the notes, and those the fact check read.
    private func pages(_ notes: SourceNotes, _ claims: [Claim]) -> Set<String> {
        Set((notes.sources.map(\.url) + notes.videos.map(\.url) + claims.compactMap { $0.source.flatMap(URL.init(string:)) }).map(\.page))
    }

    func issues(_ lesson: Lesson, _ planned: PlannedLesson, _ notes: SourceNotes, claims: [Claim] = []) -> [ValidationIssue] {
        let ref = LessonRef(planned.id, title: planned.title, minutes: planned.minutes, essential: planned.essential, dependsOn: planned.dependsOn)
        let known = pages(notes, claims)
        return LessonCheck.issues(in: lesson, ref: ref, mediaFolder: media) + lesson.links.filter { !known.contains($0.url.page) }.map {
            ValidationIssue(path: $0.path, message: "links to \($0.url.absoluteString), which is not in the notes. If it is only an example, write it as `code`")
        }
    }
}

extension Lesson {
    /// Every address in the lesson and where it is.
    var links: [(path: String, url: URL)] {
        var found = sources.enumerated().map { (path: "sources[\($0)]", url: $1.url) }
        for section in sections {
            for (index, block) in section.blocks.enumerated() {
                if case .video(let video) = block.content { found.append(("\(section.name)[\(index)]", video.url)) }
            }
        }
        // Text can hold links anywhere, also in a caption or a question.
        func search(_ value: Any, _ path: String) {
            switch value {
            case let text as String: found += LessonText.links(in: text).map { (path, $0) }
            case let list as [Any]: for (index, item) in list.enumerated() { search(item, "\(path)[\(index)]") }
            case let object as [String: Any]:
                for (key, item) in object.sorted(by: { $0.key < $1.key }) where !Self.plainText.contains(key) { search(Self.asShown(item, key), path.isEmpty ? key : "\(path).\(key)") }
            default: break
            }
        }
        if let data = try? JSONEncoder().encode(self), let object = try? JSONSerialization.jsonObject(with: data) { search(object, "") }
        return found
    }

    /// Shown letter by letter, so an address in it is never a link.
    private static let plainText: Set = ["code", "command", "output", "url"]

    /// The reader shows an accepted answer as `code`.
    private static func asShown(_ value: Any, _ key: String) -> Any {
        key == "accepted" ? (value as? [String] ?? []).map { "`\($0)`" } : value
    }

    /// Takes out every link to a page that isn't known, and sources and videos behind such links.
    mutating func removeLinks(unless isKnown: (URL) -> Bool) {
        sources.removeAll { !isKnown($0.url) }
        func cleaned(_ value: Any, _ key: String) -> Any {
            switch value {
            case let text as String where key == "accepted": LessonText.links(in: "`\(text)`").allSatisfy(isKnown) ? text : text.replacing("`", with: "")
            case let text as String: Self.plainText.contains(key) ? text : LessonText.removingLinks(from: text, unless: isKnown)
            case let list as [Any]: list.filter { item in
                guard let block = item as? [String: Any], block["type"] as? String == "video", let url = (block["url"] as? String).flatMap(URL.init(string:)) else { return true }
                return isKnown(url)
            }.map { cleaned($0, key) }
            case let object as [String: Any]: Dictionary(uniqueKeysWithValues: object.map { ($0, cleaned($1, $0)) })
            default: value
            }
        }
        guard let data = try? JSONEncoder().encode(self), let object = try? JSONSerialization.jsonObject(with: data),
              let clean = try? JSONSerialization.data(withJSONObject: cleaned(object, "")), let lesson = try? JSONDecoder().decode(Lesson.self, from: clean) else { return }
        self = lesson
    }

    /// Answers and review dates are stored by id. A question or card that stayed the same keeps its id, and a different one never takes over an old id.
    mutating func keepIDs(of old: Lesson) {
        func settle<Item>(_ items: inout [Item], _ before: [Item], _ id: WritableKeyPath<Item, String>, taken: Set<String>) where Item: Equatable {
            var taken = taken
            for index in items.indices {
                let same = before.first { earlier in
                    var earlier = earlier
                    earlier[keyPath: id] = items[index][keyPath: id]
                    return earlier == items[index]
                }
                if let same {
                    items[index][keyPath: id] = same[keyPath: id]
                } else if before.contains(where: { $0[keyPath: id] == items[index][keyPath: id] }) {
                    items[index][keyPath: id] = items[index][keyPath: id].safeID(taken: taken)
                }
                taken.insert(items[index][keyPath: id])
            }
        }
        let taken = Set([self, old].flatMap { lesson in lesson.readingBlocks.map(\.id) + lesson.quiz.map(\.id) + lesson.cards.map(\.id) + lesson.sources.map(\.id) })
        settle(&quiz, old.quiz, \.id, taken: taken)
        settle(&cards, old.cards, \.id, taken: taken)
    }
}
