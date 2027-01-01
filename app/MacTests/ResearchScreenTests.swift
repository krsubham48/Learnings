import Foundation
import LearningsCore
@testable import LearningsEngine
import LearningsUI
import SampleTopic
import SwiftUI
import Testing

/// A small course that looks like a real one.
enum Course {
    static let syllabus: Syllabus = {
        func lesson(_ id: String, _ title: String, _ goal: String, _ minutes: Int = 8, essential: Bool = false, items: [String] = []) -> PlannedLesson {
            PlannedLesson(id: id, title: title, goal: goal, minutes: minutes, essential: essential, items: items.isEmpty ? ["i-\(id)"] : items)
        }
        let modules = [
            PlannedModule(id: "what", title: "What containers are", level: .basics, lessons: [
                lesson("problem", "The problem containers solve", "Say why software that works on one computer fails on another, and what a container changes", essential: true),
                lesson("process", "A container is a Linux process with walls", "Explain what separates a container from the rest of the system", 9, essential: true),
            ]),
            PlannedModule(id: "start", title: "How containers start, stop and fail", level: .core, lessons: [
                lesson("stops", "Why a container stops", "Find out from its state, exit code and logs why a container ended", 7, essential: true),
                lesson("signals", "Stop signals and the duties of process 1", "Make an app shut down cleanly instead of being killed after ten seconds"),
                lesson("limits", "Limit memory, CPU and other resources", "Keep one container from taking the whole computer"),
            ]),
            PlannedModule(id: "harden", title: "Harden containers and hosts", level: .advanced, lessons: [lesson("escapes", "Container escapes and stronger isolation", "Judge when a container's walls are not enough", 10)]),
            PlannedModule(id: "made", title: "How a container is made", level: .expert, lessons: [lesson("by-hand", "Control groups and a container built by hand", "Build a container with nothing but Linux commands", 10)]),
        ]
        let sources = [
            SyllabusSource(id: "docs", title: "Docker documentation", url: URL(string: "https://docs.docker.com/")!, kind: .official, version: "Engine 29.10", sections: [
                SourceSection(title: "Engine", items: ["i-problem"]), SourceSection(title: "Docker Offload", items: [], skipped: "A paid cloud service, a separate product."),
            ]),
            SyllabusSource(id: "oci", title: "OCI Runtime Specification", url: URL(string: "https://github.com/opencontainers/runtime-spec")!, kind: .standard, sections: [SourceSection(title: "Lifecycle", items: ["i-stops"])]),
        ]
        let items = modules.flatMap { module in module.lessons.map { ChecklistItem(id: "i-\($0.id)", text: $0.goal, level: module.level, sources: ["docs", "oci"]) } }
        return Syllabus(title: "Docker", summary: "S", sources: sources, items: items, modules: modules)
    }()

    static let usage = UsageWindows(fiveHour: UsageWindow(used: 0.44, resetsAt: .now.addingTimeInterval(5400)), weekly: UsageWindow(used: 0.61, resetsAt: .now.addingTimeInterval(200_000)), at: .now)

    static func snapshot(_ phase: Phase, running: [ResearchTask] = [], waiting: Waiting? = nil, steps: [String: LessonWork] = [:], change: (inout ResearchJob) -> Void = { _ in }) -> ResearchSnapshot {
        var job = ResearchJob(topic: "docker", title: "Docker", focus: "")
        job.phase = phase
        job.lessons = steps
        change(&job)
        let hasSyllabus = ![.collecting, .arranging].contains(phase)
        return ResearchSnapshot(
            job: job, syllabus: hasSyllabus ? syllabus : nil, running: running, usage: usage,
            estimate: phase == .pilotReview ? TopicEstimate(lessons: 6, weeklyShare: 1.4...2.1, fiveHourWindows: 9.2...11.4, hours: 21) : nil, waiting: waiting)
    }

    static func done(_ ids: String...) -> [String: LessonWork] { Dictionary(uniqueKeysWithValues: ids.map { ($0, LessonWork(step: .done, taught: ["i-\($0)"])) }) }
}

@MainActor @Suite struct ResearchScreenTests {
    let desk = Desk()

    nonisolated static let states: [(String, ResearchSnapshot)] = [
        ("collecting", Course.snapshot(.collecting, running: [.collect])),
        ("review", Course.snapshot(.review)),
        ("pilot", Course.snapshot(.pilot, running: [.write("problem")]) { $0.researched = ["problem"] }),
        ("pilot-review", Course.snapshot(.pilotReview, steps: Course.done("problem"))),
        ("writing", Course.snapshot(.writing, running: [.sources("harden"), .check("stops")], steps: Course.done("problem", "process").merging([
            "signals": LessonWork(step: .needsAttention, note: "how[2]: links to https://example.com/, which is not in the notes")]) { $1 })),
        ("allowance", Course.snapshot(.writing, waiting: .usage(until: .now.addingTimeInterval(5400), reason: "80% of the 5-hour allowance is used."), steps: Course.done("problem"))),
        ("signed-out", Course.snapshot(.writing, waiting: .needsYou("Claude is signed out. Open Terminal, run `claude`, sign in, and then try again."), steps: Course.done("problem"))),
        ("unmeasured", Course.snapshot(.writing, waiting: .unmeasured, steps: Course.done("problem"))),
        ("offline", Course.snapshot(.writing, waiting: .retry(at: .now.addingTimeInterval(3600), reason: "Claude can't be reached."), steps: Course.done("problem"))),
        ("paused", Course.snapshot(.writing, steps: Course.done("problem")) { $0.isPaused = true }),
        ("finished", Course.snapshot(.finished, steps: Course.done("problem", "process", "stops", "signals", "limits", "escapes", "by-hand"))),
    ]

    @Test(arguments: states.indices) func everyState(index: Int) throws {
        let (name, snapshot) = Self.states[index]
        let page = ResearchPage(topic: "docker", snapshot: snapshot, app: desk.app, research: desk.research)
        for shot in try LearningsMacTests.snapshot(page.padding(24), "research-\(name)", width: 728).values { #expect(shot.size.width <= 728 && shot.size.height > 100) }
        #expect(try staysInside(page, width: 680))
    }

    @Test func otherScreens() throws {
        var rows = Coverage.rows(Course.syllabus, Course.snapshot(.writing, steps: Course.done("problem", "process", "stops").merging(["signals": LessonWork(step: .done, taught: [], missing: ["i-signals": "It never says how to test it."])]) { $1 }).job)
        rows[4].status = .leftOut
        rows[5].sources = []
        _ = try snapshot(CoveragePage(topic: "docker", title: "Docker", rows: rows) { _ in }.padding(24), "coverage", width: 728)
        _ = try snapshot(AddTopicView { _, _ in nil } cancel: {}, "add-topic", width: 440)
        _ = try snapshot(ReportView { _ in }, "report", width: 380)
        _ = try snapshot(SettingsView(research: desk.research), "settings", width: 480)
        _ = try snapshot(ReviewBar(topic: "docker", syllabus: Course.syllabus, research: desk.research), "review-bar", width: 900)
    }

    @Test func coverageOpensTheLesson() {
        let hits = Hits()
        let rows = Coverage.rows(Course.syllabus, Course.snapshot(.writing).job)
        clickEverywhere(CoveragePage(topic: "docker", title: "Docker", rows: rows) { hits.ids.insert($0) })
        #expect(hits.ids == Set(Course.syllabus.lessons.map(\.id)))
    }

    @Test func coverageFilters() throws {
        let job = Course.snapshot(.finished, steps: Course.done("problem", "process")).job
        let all = try snapshot(CoveragePage(topic: "docker", title: "Docker", rows: Coverage.rows(Course.syllabus, job)) { _ in }, "coverage-all", width: 680)
        let open = try snapshot(CoveragePage(topic: "docker", title: "Docker", rows: Coverage.rows(Course.syllabus, job), filter: .leftOut) { _ in }, "coverage-left-out", width: 680)
        #expect(all[.light]!.size.height > open[.light]!.size.height + 200)
    }

    // MARK: Words

    @Test func estimateInPlainWords() {
        let limits = UsageLimits()
        #expect(TopicEstimate(lessons: 9, weeklyShare: 1.4...2.1, fiveHourWindows: 9.2...11.4, hours: 21).sentences(limits: limits) == [
            "About 2 to 3 weeks, if 70% of each week's Claude allowance may be used.", "It fills the 5-hour allowance about 9 to 12 times.", "About 21 hours of work in the background, without the waiting."])
        #expect(TopicEstimate(lessons: 9, weeklyShare: 0.1...0.3, fiveHourWindows: 0.2...0.5, hours: 2).sentences(limits: limits) == [
            "10% to 30% of one week's Claude allowance.", "About 2 hours of work in the background, without the waiting."])
        #expect(TopicEstimate(lessons: 9, weeklyShare: nil, fiveHourWindows: nil, hours: 2).sentences(limits: limits)[0].contains("could not be measured"))
    }

    @Test func oneOfSomethingReadsRight() {
        #expect(TopicEstimate(lessons: 3, weeklyShare: nil, fiveHourWindows: nil, hours: 0.4).sentences(limits: UsageLimits()).last == "About 1 hour of work in the background, without the waiting.")
        var small = Course.syllabus
        for lesson in small.lessons.dropFirst() { small.setEssential(false, lesson: lesson.id) }
        #expect(small.inShort == "7 lessons, 60 minutes. The essential one takes 8 minutes. Together they teach 7 things, taken from 2 sources.")
        small.setEssential(false, lesson: "problem")
        #expect(small.inShort == "7 lessons, 60 minutes. Together they teach 7 things, taken from 2 sources.")
        #expect(Course.syllabus.inShort.contains("The 3 essential ones take 24 minutes."))
    }

    /// A topic keeps its place in the sidebar when its first lesson arrives.
    @Test func topicsKeepTheirPlace() async {
        await desk.app.start()
        await desk.tea(to: .review)
        func order() -> [String] { SidebarView(model: desk.app, research: desk.research).entries.map(\.id) }
        let before = order()
        #expect(before == ["sample", "tea"])
        await desk.research.approve(topic: "tea")
        await desk.wait { desk.app.topics.count == 2 }
        #expect(order() == before)
    }

    @Test func headlines() {
        #expect(Self.states.map(\.1.headline) == [
            "Finding the best sources", "Check the syllabus", "Writing the first lesson", "Judge the first lesson", "Writing lessons, 3 of 7", "Waiting for your allowance", "Needs your help", "Needs your help", "Waiting for Claude", "Paused", "All 7 lessons are ready"])
        #expect(Self.states.map(\.1.isYourTurn) == [false, true, false, true, false, false, true, true, false, false, false])
    }

    // MARK: Changing the syllabus

    @Test func editingAndUndoing() async throws {
        await desk.tea(to: .review)
        let before = try #require(desk.research.snapshots["tea"]?.syllabus)
        desk.research.edit("tea") { $0.remove(lesson: "l-trade") }
        desk.research.edit("tea") { $0.setEssential(true, lesson: "l-steep") }
        #expect(desk.research.snapshots["tea"]?.syllabus?.lessons.count == 3)
        desk.research.undo("tea")
        #expect(desk.research.snapshots["tea"]?.syllabus?.lessons.count == 3 && desk.research.canUndo("tea"))
        desk.research.undo("tea")
        #expect(desk.research.snapshots["tea"]?.syllabus == before && !desk.research.canUndo("tea"))
        desk.research.edit("tea") { $0.remove(lesson: "l-trade") }
        await desk.research.approve(topic: "tea")
        await desk.wait { desk.app.topics.contains { $0.id == "tea" && $0.topic.lessons.count == 3 } }
    }

    /// A late message from the research must not bring back what the person just changed.
    @Test func quickChangesAreNotOverwritten() async throws {
        await desk.tea(to: .review)
        var wrong = 0
        for turn in 0..<200 {
            desk.research.edit("tea") { $0.setEssential(turn.isMultiple(of: 2), lesson: "l-steep") }
            for _ in 0..<turn % 7 {
                await Task.yield()
                if desk.research.snapshots["tea"]?.syllabus?.lessons[1].essential != turn.isMultiple(of: 2) { wrong += 1 }
            }
        }
        #expect(wrong == 0)
        // What is kept on disk is the last change.
        let store = JobStore(folder: desk.app.topicsFolder.appending(path: "tea/research"))
        await desk.wait("saved") { (try? store.load(Syllabus.self, "syllabus")) == desk.research.snapshots["tea"]?.syllabus }
    }

    // MARK: Reports and settings

    @Test func aReportQueuesTheLesson() async {
        await desk.tea(to: .finished)
        await desk.research.report("Wrong command", lesson: LessonKey(topic: "tea", lesson: "l-boil"))
        await desk.wait { desk.research.snapshots["tea"]?.job.lessons["l-boil"]?.request == "Wrong command" }
    }

    @Test func settingsAreKept() throws {
        let name = "learnings-test-\(UUID().uuidString)", defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        #expect(EngineSettings.load(from: defaults) == EngineSettings())
        var settings = EngineSettings()
        settings.models.writing = "sonnet"
        settings.limits.weekly = 0.5
        settings.runsAtOnce = 3
        settings.claude = URL(filePath: "/opt/claude")
        settings.save(to: defaults)
        #expect(EngineSettings.load(from: defaults) == settings)
        defaults.set(Data("{".utf8), forKey: "engineSettings")
        #expect(EngineSettings.load(from: defaults) == EngineSettings())
    }
}
