import Foundation
import LearningsCore
import Synchronization
import Testing
@testable import LearningsEngine

/// Time that only moves when a test says so.
final class FakeTime: Sendable {
    private let state = Mutex<(now: Date, sleepers: [(id: UUID, until: Date, wake: CheckedContinuation<Void, any Error>)])>((UsageTests.now, []))

    var now: Date { state.withLock(\.now) }
    /// How long each sleeper still has to go.
    var sleepers: [TimeInterval] { state.withLock { state in state.sleepers.map { $0.until.timeIntervalSince(state.now) } } }

    var engineTime: EngineTime {
        EngineTime(now: { self.now }) { duration in
            guard duration > .zero else { return }
            let id = UUID()
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { wake in
                    self.state.withLock { $0.sleepers.append((id, $0.now.addingTimeInterval(duration / .seconds(1)), wake)) }
                    if Task.isCancelled { self.cancel(id) }
                }
            } onCancel: { self.cancel(id) }
        }
    }

    private func cancel(_ id: UUID) {
        let sleeper = state.withLock { state in state.sleepers.firstIndex { $0.id == id }.map { state.sleepers.remove(at: $0) } }
        sleeper?.wake.resume(throwing: CancellationError())
    }

    func advance(by seconds: TimeInterval) {
        let due = state.withLock { state in
            state.now += seconds
            let due = state.sleepers.filter { $0.until <= state.now }
            state.sleepers.removeAll { $0.until <= state.now }
            return due
        }
        due.forEach { $0.wake.resume() }
    }
}

/// Plays a whole course: answers each step with something valid, unless a test wants something else.
final class ScriptedClaude: ClaudeRunning {
    struct State {
        var asked: [ClaudeRequest] = []
        var running = 0
        var mostAtOnce = 0
        /// Nil when the CLI no longer tells.
        var usage: UsageWindows? = UsageTests.usage(0.1, 0.2)
        var held: Set<String> = []
        /// Gets the request and how often this step was asked for this subject before.
        var special: @Sendable (ClaudeRequest, Int) -> FakeClaude.Reply? = { _, _ in nil }
    }

    let state = Mutex(State())

    init(_ special: @escaping @Sendable (ClaudeRequest, Int) -> FakeClaude.Reply? = { _, _ in nil }) { state.withLock { $0.special = special } }

    /// What was asked, like "write l-boil", without the usage probes.
    var log: [String] { state.withLock { $0.asked.filter { $0.step != "usage" }.map { "\($0.step) \($0.subject)" } } }
    func setUsage(_ fiveHour: Double, _ weekly: Double) { state.withLock { $0.usage = UsageTests.usage(fiveHour, weekly) } }
    func hideUsage() { state.withLock { $0.usage = nil } }
    func hold(_ steps: String...) { state.withLock { $0.held = Set(steps) } }

    func run(_ request: ClaudeRequest, onUsage: @escaping @Sendable (UsageWindows) -> Void) async throws -> ClaudeReply {
        let (usage, special) = state.withLock { state in
            let before = state.asked.count { $0.step == request.step && $0.subject == request.subject }
            state.asked.append(request)
            state.running += 1
            state.mostAtOnce = max(state.mostAtOnce, state.running)
            return (state.usage, state.special(request, before))
        }
        defer { state.withLock { $0.running -= 1 } }
        if let usage { onUsage(usage) }
        repeat {
            do { try await Task.sleep(for: .milliseconds(3)) } catch { throw ClaudeProblem.stopped }
        } while state.withLock { $0.held.contains(request.step) }
        switch try special ?? .json(Self.answer(request)) {
        case .json(let text): return ClaudeReply(answer: Data(text.utf8), cost: 0.5, seconds: 60, usage: usage)
        case .problem(let problem): throw problem
        }
    }

    static func answer(_ request: ClaudeRequest) throws -> String {
        switch request.step {
        case "usage": return #"{"ok":true}"#
        case "collect": return json(SyllabusTests.collected())
        case "arrange": return SyllabusTests.arranged()
        case "sources":
            let lessons = request.prompt.matches(of: /## `([a-z0-9-]+)`/).map { String($0.1) }
            let urls = try LessonStepTests.original().links.map(\.url.absoluteString)
            let sources = urls.enumerated().map { ["id": "u\($0)", "title": "T", "url": $1, "kind": "official"] }
            return LessonStepTests.found(lessons.flatMap { LessonStepTests.facts($0, 8, source: "u0") }, sources: sources)
        case "write":
            return request.prompt.contains("A program found these faults") ? LessonStepTests.changes(["why": LessonStepTests.paragraph("Rewritten.")]) : try LessonStepTests.answer()
        default:
            let items = request.prompt.matches(of: /- `([a-z0-9-]+)`: Can/).map { ["item": String($0.1), "taught": true] as [String: Any] }
            return String(decoding: try JSONSerialization.data(withJSONObject: ["claims": LessonStepTests.claims, "items": items]), as: UTF8.self)
        }
    }
}

/// One research under test, in its own folder.
final class Lab {
    let folder: URL
    let claude: ScriptedClaude
    let time: FakeTime
    let researcher: Researcher
    private var snapshots: AsyncStream<ResearchSnapshot>.Iterator
    private(set) var latest: ResearchSnapshot?

    init(_ claude: ScriptedClaude = ScriptedClaude(), folder: URL = temporaryFolder().appending(path: "tea"), time: FakeTime = FakeTime(), runsAtOnce: Int = 2) {
        (self.claude, self.folder, self.time) = (claude, folder, time)
        var settings = EngineSettings()
        settings.runsAtOnce = runsAtOnce
        researcher = Researcher(topicFolder: folder, claude: claude, settings: settings, time: time.engineTime)
        snapshots = researcher.snapshots.makeAsyncIterator()
    }

    var store: JobStore { JobStore(folder: folder.appending(path: "research")) }
    var topic: LoadedTopic? { TopicLibrary(roots: []).load(folder: folder) }
    func isReady(_ lesson: String) -> Bool { if case .ready = topic?.lessons[lesson] { true } else { false } }

    /// Waits for a state. Gives up when nothing has happened for ten seconds, so a busy computer may take its time.
    @discardableResult func wait(at place: SourceLocation = #_sourceLocation, _ condition: (ResearchSnapshot) -> Bool) async -> ResearchSnapshot? {
        func giveUpLater() -> Task<Void, any Error> {
            Task { [researcher] in
                try await Task.sleep(for: .seconds(10))
                await researcher.stop()
            }
        }
        var limit = giveUpLater()
        defer { limit.cancel() }
        while let next = await snapshots.next() {
            limit.cancel()
            limit = giveUpLater()
            latest = next
            if condition(next) { return next }
        }
        Issue.record("This never happened. Last: \(latest?.job.phase.rawValue ?? "-"), waiting \(String(describing: latest?.waiting)), asked \(claude.log)", sourceLocation: place)
        return nil
    }

    /// Lets every wait for another try pass, until something else happens.
    func waitOutTrouble(at place: SourceLocation = #_sourceLocation, until condition: (ResearchSnapshot) -> Bool) async -> [Double] {
        var waits: [Double] = []
        while let next = await wait(at: place, { condition($0) || ($0.waiting != nil && $0.running.isEmpty) }), !condition(next) {
            guard case .retry(let at, _) = next.waiting else { Issue.record("\(String(describing: next.waiting))", sourceLocation: place); break }
            let seconds = at.timeIntervalSince(time.now)
            // The same wait can be reported more than once.
            guard seconds > 0 else { continue }
            waits.append(seconds / 60)
            time.advance(by: seconds + 1)
        }
        return waits
    }

    func toReview() async throws -> Syllabus {
        await researcher.start(title: "Tea", focus: "")
        return try #require(await wait { $0.job.phase == .review }?.syllabus)
    }

    func toPilotReview() async throws {
        try await researcher.approve(toReview())
        await wait { $0.job.phase == .pilotReview }
    }

    func toFinish() async throws {
        try await toPilotReview()
        await researcher.continueAfterPilot()
        await wait { $0.job.phase == .finished }
    }
}
