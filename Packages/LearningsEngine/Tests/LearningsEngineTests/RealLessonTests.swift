import Foundation
import LearningsCore
import SampleTopic
import Testing
@testable import LearningsEngine

/// Writes one real lesson, to judge the prompts. Uses a good part of the allowance, so it runs only by name:
/// `REAL_LESSON=<folder with syllabus.json> REAL_LESSON_ITEM=<checklist id> swift test --filter RealLessonTests`
@Suite(.enabled(if: ProcessInfo.processInfo.environment["REAL_LESSON"] != nil)) struct RealLessonTests {
    @Test func oneLessonFromScratch() async throws {
        let environment = ProcessInfo.processInfo.environment
        let folder = URL(filePath: try #require(environment["REAL_LESSON"])), store = JobStore(folder: folder.appending(path: "research"))
        let syllabus = try #require(try JobStore(folder: folder).load(Syllabus.self, "syllabus"))
        let module = try #require(syllabus.modules.first { $0.lessons.contains { $0.items.contains(environment["REAL_LESSON_ITEM"] ?? "") } })
        let lesson = try #require(module.lessons.first { $0.items.contains(environment["REAL_LESSON_ITEM"] ?? "") })
        let claude = InstalledClaude { ClaudeCLI.find(chosen: nil) }
        var steps = Steps(claude: claude, models: Models(), store: store, today: Date.now.formatted(.iso8601.year().month().day()))
        // The hand-written lesson is about the same subject, so here it must not be the example.
        steps.example = String(decoding: try JSONSerialization.data(withJSONObject: SchemaTests.asAnswer("gallery-blocks")["lesson"]!, options: [.sortedKeys, .withoutEscapingSlashes]), as: UTF8.self)
        print("LESSON", lesson.title, lesson.items)
        // What an earlier try has already paid for is used again.
        if try store.load(SourceNotes.self, "notes") == nil {
            try store.save(await steps.sources(module: module, lessons: [lesson.id], in: syllabus, known: nil, requests: [:]), as: "notes")
        }
        let notes = try #require(try store.load(SourceNotes.self, "notes"))
        if try store.load(LessonOutcome.self, "draft") == nil {
            try store.save(await steps.write(lesson, in: syllabus, notes: notes, previous: nil, request: nil), as: "draft")
        }
        let draft = try #require(try store.load(LessonOutcome.self, "draft"))
        let result = try await steps.check(draft, lesson: lesson, in: syllabus, notes: notes, request: nil)
        try store.save(result, as: "result")
        var small = syllabus
        small.modules = [PlannedModule(id: module.id, title: module.title, level: module.level, lessons: [lesson])]
        let topic = folder.appending(path: "Topics/trial")
        try JobStore(folder: topic).save(small.topic(id: "trial"), as: "topic")
        try JobStore(folder: topic.appending(path: "lessons")).save(result.lesson, as: lesson.id)
        for run in store.runs() { print("RUN", run.step, run.cost, Int(run.seconds), run.usage?.fiveHour?.used ?? -1, run.usage?.weekly?.used ?? -1) }
        print("FACTS", notes.facts.count, "CLAIMS", result.claims.count, "FAULTS", draft.faults, result.faults, "COVERS", result.covers, "MISSING", result.missing, "WISHES", result.wishes)
    }
}
