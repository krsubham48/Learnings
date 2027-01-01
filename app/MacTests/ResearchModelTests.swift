import AppKit
import Foundation
import LearningsCore
import LearningsEngine
import SampleTopic
import Testing

private final class Here {}

/// The app's two models on an empty folder, with recorded answers instead of Claude.
@MainActor final class Desk {
    let folder: URL
    let app: AppModel
    let research: ResearchModel

    init(folder: URL = .temporaryDirectory.appending(path: "desk-\(UUID().uuidString)"), claude: (any ClaudeRunning)? = nil, delay: Duration = .milliseconds(2)) {
        self.folder = folder
        app = AppModel(roots: [SampleTopic.root], supportFolder: folder)
        research = ResearchModel(topicsFolder: app.topicsFolder, claude: claude ?? RecordedClaude(folder: Self.recorded, delay: delay))
        research.onChange = { [app] in await app.reload(topic: $0) }
    }

    static var recorded: URL { Bundle(for: Here.self).url(forResource: "Recorded", withExtension: nil)! }

    func wait(_ what: String = "", at place: SourceLocation = #_sourceLocation, until condition: () -> Bool) async {
        for _ in 0..<800 {
            if condition() { return }
            try? await Task.sleep(for: .milliseconds(5))
        }
        Issue.record("This never happened: \(what) \(research.snapshots.mapValues { "\($0.job.phase) \(String(describing: $0.waiting))" })", sourceLocation: place)
    }

    func phase(_ id: String = "tea") -> Phase? { research.snapshots[id]?.job.phase }

    /// Adds "Tea" and goes as far as asked.
    func tea(to end: Phase) async {
        _ = await research.add(title: "Tea", focus: "", known: app.topics)
        await wait("review") { phase() == .review }
        if end == .review { return }
        await research.approve(topic: "tea")
        await wait("pilot") { phase() == .pilotReview }
        if end == .pilotReview { return }
        await research.continueAfterPilot(topic: "tea")
        await wait("end") { phase() == .finished }
    }
}

@MainActor @Suite struct ResearchModelTests {
    @Test(arguments: [
        ("C++", AddResult.started("c-plus-plus")), ("C#", .started("c-sharp")), ("../x", .started("x")), ("Network  Security ", .started("network-security")),
        ("🐳", .invalid("Type the name of a topic, such as Docker.")), ("   ", .invalid("Type the name of a topic, such as Docker.")),
    ]) func oddTopicNames(name: String, result: AddResult) async {
        let desk = Desk()
        #expect(await desk.research.add(title: name, focus: "", known: []) == result)
        if case .started(let id) = result {
            await desk.wait { desk.phase(id) == .review }
            #expect(FileManager.default.fileExists(atPath: desk.app.topicsFolder.appending(path: "\(id)/research/job.json").path))
        }
    }

    @Test func aVeryLongNameIsShortened() async {
        guard case .started(let id) = await Desk().research.add(title: String(repeating: "very long ", count: 30), focus: "", known: []) else { Issue.record("not started"); return }
        #expect(id.isSafeID)
    }

    @Test func theSameTopicIsOpenedNotResearchedAgain() async {
        let desk = Desk()
        await desk.tea(to: .review)
        #expect(await desk.research.add(title: "  TEA ", focus: "", known: desk.app.topics) == .exists("tea"))
        #expect(desk.research.snapshots.count == 1)
    }

    /// The sample about Docker must not stand in the way of the real topic.
    @Test func aSampleWithTheSameNameDoesNotCount() async {
        let desk = Desk()
        await desk.app.start()
        let name = desk.app.topics[0].topic.title
        guard case .started = await desk.research.add(title: name, focus: "", known: desk.app.topics) else { Issue.record("blocked by the sample"); return }
    }

    @Test func lessonsAppearWithoutLosingYourPlace() async throws {
        let desk = Desk()
        await desk.app.start()
        let page = try #require(desk.app.page)
        await desk.tea(to: .finished)
        await desk.wait { desk.app.topics.contains { topic in topic.id == "tea" && topic.topic.lessons.allSatisfy { if case .ready = topic.lessons[$0.id] { true } else { false } } } }
        #expect(desk.app.page === page && !desk.app.hasNewVersion, "the open lesson is the same object, so its place and answers are too")
    }

    @Test func aLessonOpensAsSoonAsItIsWritten() async {
        let desk = Desk()
        await desk.tea(to: .pilotReview)
        await desk.wait { desk.app.topics.contains { $0.id == "tea" } }
        desk.app.selection = LessonKey(topic: "tea", lesson: "l-trade")
        #expect(desk.app.page == nil)
        await desk.research.continueAfterPilot(topic: "tea")
        await desk.wait { desk.app.page != nil }
    }

    @Test func aRewriteIsOfferedNotForced() async throws {
        let desk = Desk()
        await desk.tea(to: .finished)
        let key = LessonKey(topic: "tea", lesson: "l-boil")
        await desk.wait { if case .ready = desk.app.state(of: key) { true } else { false } }
        desk.app.selection = key
        let page = try #require(desk.app.page)
        var lesson = page.lesson
        lesson.point = "Another point."
        try JSONEncoder().encode(lesson).write(to: desk.app.topicsFolder.appending(path: "tea/lessons/l-boil.json"))
        await desk.app.reload(topic: "tea")
        #expect(desk.app.page === page && desk.app.hasNewVersion)
        desk.app.showNewVersion()
        #expect(desk.app.page?.lesson.point == "Another point." && !desk.app.hasNewVersion)
    }

    @Test func unfinishedResearchGoesOnAtLaunchUnlessPaused() async {
        let first = Desk(delay: .seconds(60))
        _ = await first.research.add(title: "Tea", focus: "", known: [])
        await first.wait { first.research.snapshots["tea"]?.running == [.collect] || first.phase() == .collecting }
        await first.research.stop()
        let second = Desk(folder: first.folder)
        await second.research.start()
        await second.wait("goes on") { second.phase() == .review }
        await second.research.approve(topic: "tea")
        await second.research.pause(topic: "tea")
        await second.wait { second.research.snapshots["tea"]?.job.isPaused == true && second.research.snapshots["tea"]?.running.isEmpty == true }
        let third = Desk(folder: first.folder)
        await third.research.start()
        await third.wait { third.phase() != nil }
        try? await Task.sleep(for: .milliseconds(60))
        #expect(third.research.snapshots["tea"]?.job.isPaused == true && third.research.snapshots["tea"]?.running == [])
    }

    @Test func missingClaudeSaysWhatToDo() async {
        let desk = Desk(claude: InstalledClaude { nil })
        _ = await desk.research.add(title: "Tea", focus: "", known: [])
        await desk.wait { if case .needsYou(let text) = desk.research.snapshots["tea"]?.waiting { text.contains("Install it") } else { false } }
    }

    /// The window can be closed and opened again while research goes on. That must not start anything a second time.
    @Test func openingTheWindowAgainStartsNothing() async throws {
        let first = Desk()
        _ = await first.research.add(title: "Tea", focus: "", known: [])
        await first.wait { first.phase() == .review }
        await first.research.stop()
        let second = Desk(folder: first.folder, claude: RecordedClaude(folder: first.folder))
        await second.research.start()
        await second.research.approve(topic: "tea")
        func wait() -> Waiting? { second.research.snapshots["tea"]?.waiting }
        await second.wait("trouble") { if case .retry = wait() { true } else { false } }
        let before = wait()
        await second.research.start()
        try await Task.sleep(for: .milliseconds(80))
        #expect(wait() == before, "a wait that is going on is not cut short")
    }

    /// Without this, closing the only window quits the app and ends the research.
    @Test func closingTheWindowDoesNotQuit() {
        let delegate: any NSApplicationDelegate = AppDelegate()
        #expect(delegate.applicationShouldTerminateAfterLastWindowClosed?(.shared) == false)
    }

    /// Shown on the Dock icon, because the window may be closed for days.
    @Test func theAppSaysWhenThePersonIsNeeded() async {
        let desk = Desk(delay: .milliseconds(20))
        var counts: [Int] = []
        desk.research.onNeeded = { counts.append($0) }
        await desk.tea(to: .finished)
        #expect(counts == [1, 0, 1, 0], "the syllabus, then the first lesson")
    }
}
