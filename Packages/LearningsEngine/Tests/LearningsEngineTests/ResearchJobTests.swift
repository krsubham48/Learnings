import Foundation
import LearningsCore
import Testing
@testable import LearningsEngine

/// Two modules. "a1" is not essential, so the pilot is "a2".
func smallSyllabus() -> Syllabus {
    func lesson(_ id: String, essential: Bool = false) -> PlannedLesson {
        PlannedLesson(id: id, title: id.uppercased(), goal: "Know \(id)", essential: essential, items: ["item-\(id)"])
    }
    return Syllabus(
        title: "Tea", summary: "All about tea.", sources: [],
        items: ["a1", "a2", "b1", "b2"].map { ChecklistItem(id: "item-\($0)", text: $0, level: .basics, sources: []) },
        modules: [
            PlannedModule(id: "a", title: "A", level: .basics, lessons: [lesson("a1"), lesson("a2", essential: true)]),
            PlannedModule(id: "b", title: "B", level: .core, lessons: [lesson("b1", essential: true), lesson("b2")]),
        ])
}

@Suite struct PlannerTests {
    let syllabus = smallSyllabus()

    func job(_ phase: Phase, researched: Set<String> = ["a1", "a2", "b1", "b2"], _ steps: [String: LessonStep] = [:]) -> ResearchJob {
        var job = ResearchJob(topic: "tea", title: "Tea", focus: "")
        job.phase = phase
        job.researched = researched
        for (id, step) in steps { job.lessons[id] = LessonWork(step: step) }
        return job
    }

    func next(_ job: ResearchJob, running: Set<ResearchTask> = [], slots: Int = 10) -> [ResearchTask] {
        Planner.next(job, syllabus, running: running, slots: slots)
    }

    static let allDone: [String: LessonStep] = ["a1": .done, "a2": .done, "b1": .done, "b2": .needsAttention]

    @Test func syllabusComesFirst() {
        #expect(Planner.next(job(.collecting), nil, running: [], slots: 2) == [.collect])
        #expect(Planner.next(job(.arranging), nil, running: [], slots: 2) == [.arrange])
    }

    @Test func pilotIsTheFirstEssentialLessonAndNothingElse() {
        #expect(syllabus.pilot?.id == "a2")
        #expect(next(job(.pilot, researched: [])) == [.sources("a")])
        #expect(next(job(.pilot)) == [.write("a2")])
        #expect(next(job(.pilot, ["a2": .drafted])) == [.check("a2")])
        #expect(next(job(.pilot, ["a2": .done])) == [])
    }

    @Test func aTopicWithoutEssentialLessonsStillHasAPilot() {
        var plain = syllabus
        for m in plain.modules.indices { for l in plain.modules[m].lessons.indices { plain.modules[m].lessons[l].essential = false } }
        #expect(plain.pilot?.id == "a1")
    }

    @Test func waitsForThePersonAfterSyllabusAndAfterPilot() {
        #expect(next(job(.review)) == [])
        #expect(next(job(.pilotReview, ["a2": .done])) == [])
    }

    @Test func draftsAreCheckedBeforeNewOnesAreWritten() {
        #expect(next(job(.writing, ["a2": .done, "b2": .drafted]), slots: 1) == [.check("b2")])
    }

    @Test func aModulesSourcesComeBeforeItsLessons() {
        #expect(next(job(.writing, researched: ["a1", "a2"])) == [.write("a2"), .sources("b"), .write("a1")])
        #expect(next(job(.writing, researched: ["a1", "a2"]), running: [.sources("b")]) == [.write("a2"), .write("a1")])
    }

    /// A lesson added by the gap check has no facts yet, although its module was researched before.
    @Test func aLessonWithoutFactsSendsItsModuleBack() {
        #expect(next(job(.writing, researched: ["a1", "a2", "b1"], ["a1": .done, "a2": .done, "b1": .done])) == [.sources("b")])
    }

    @Test func essentialLessonsFirstThenLevelOrder() {
        #expect(next(job(.writing)) == [.write("a2"), .write("b1"), .write("a1"), .write("b2")])
    }

    @Test func neverTheSameTaskTwiceAndNeverTooMany() {
        #expect(next(job(.writing), running: [.write("a2")], slots: 3) == [.write("b1"), .write("a1")])
        #expect(next(job(.writing), running: [.write("a2"), .write("b1")], slots: 2) == [])
        #expect(next(job(.writing), running: [.write("a2"), .write("b1")], slots: 1) == [], "fewer slots than runs must not crash")
    }

    @Test func gapsOnlyWhenEveryLessonIsDoneOrNeedsAttention() {
        #expect(next(job(.writing, Self.allDone)) == [.gaps])
        #expect(next(job(.writing, Self.allDone), running: [.check("b1")]) == [])
        #expect(next(job(.writing, Self.allDone.merging(["b1": .drafted]) { $1 })) == [.check("b1")])
    }

    @Test func atMostTwoGapRounds() {
        var job = job(.writing, Self.allDone)
        job.gapRounds = 1
        #expect(next(job) == [.gaps])
        job.gapRounds = 2
        #expect(next(job) == [])
    }

    @Test(arguments: [Phase.pilotReview, .writing, .finished]) func aReportedProblemJumpsTheQueue(phase: Phase) {
        var job = job(phase, ["a1": .done, "a2": .done, "b1": .drafted])
        job.lessons["a1"] = LessonWork(step: .waiting, request: "The command is wrong.")
        #expect(next(job, slots: 1) == [.write("a1")])
        job.researched.remove("a1")
        #expect(next(job, slots: 1) == [.sources("a")])
        job.lessons = ["a1": LessonWork(step: .drafted, request: "The command is wrong.")]
        #expect(next(job, slots: 1) == [.check("a1")])
    }

    @Test func pausedMeansNothing() {
        for phase in Phase.allCases {
            var job = job(phase)
            job.isPaused = true
            job.lessons["a1"] = LessonWork(step: .waiting, request: "x")
            #expect(next(job) == [])
        }
    }
}

@Suite struct JobStoreTests {
    @Test func everythingSurvivesQuitting() throws {
        let store = JobStore(folder: temporaryFolder().appending(path: "tea/research"))
        #expect(try store.load(ResearchJob.self, "job") == nil)
        var job = ResearchJob(topic: "tea", title: "Tea", focus: "green tea")
        job.lessons["a"] = LessonWork(step: .needsAttention, note: "N", request: "R")
        job.researched = ["a"]
        try store.save(job, as: "job")
        try store.save(smallSyllabus(), as: "syllabus")
        #expect(try store.load(ResearchJob.self, "job") == job)
        #expect(try store.load(Syllabus.self, "syllabus") == smallSyllabus())
    }

    /// Saving while someone reads: every read sees a whole file.
    @Test func aHalfWrittenFileIsNeverSeen() async throws {
        let store = JobStore(folder: temporaryFolder())
        try store.save(String(repeating: "0", count: 300_000), as: "text")
        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask { for n in 1...60 { try store.save(String(repeating: "\(n % 10)", count: 300_000), as: "text") } }
            group.addTask { for _ in 1...200 { let text = try store.load(String.self, "text"); #expect(text?.count == 300_000) } }
            try await group.waitForAll()
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: store.folder.path) == ["text.json"])
    }

    @Test func aDamagedJobFileIsReportedNotDeleted() throws {
        let store = JobStore(folder: temporaryFolder())
        let file = store.folder.appending(path: "job.json")
        try Data(#"{"topic":"#.utf8).write(to: file)
        #expect(throws: (any Error).self) { try store.load(ResearchJob.self, "job") }
        #expect(try String(contentsOf: file, encoding: .utf8) == #"{"topic":"#)
    }

    @Test func aJobFromANewerVersionIsNotTouched() throws {
        let store = JobStore(folder: temporaryFolder())
        try Data(#"{"formatVersion":99,"topic":"tea"}"#.utf8).write(to: store.folder.appending(path: "job.json"))
        let error = #expect(throws: (any Error).self) { try store.loadJob() }
        #expect(error?.localizedDescription.contains("newer version") == true)
    }

    @Test func runsAreAddedOneByOneAndABrokenLineIsSkipped() throws {
        let store = JobStore(folder: temporaryFolder().appending(path: "new"))
        #expect(store.runs() == [])
        let one = UsageTests.record("write", cost: 1, before: UsageTests.usage(0.1, 0.2)), two = UsageTests.record("check", cost: 2)
        try store.append(one)
        // The Mac lost power while this was written.
        let file = try FileHandle(forWritingTo: store.folder.appending(path: "runs.jsonl"))
        try file.seekToEnd()
        try file.write(contentsOf: Data("\n{\"at\":\"20".utf8))
        try file.close()
        try store.append(two)
        #expect(store.runs() == [one, two])
    }
}
