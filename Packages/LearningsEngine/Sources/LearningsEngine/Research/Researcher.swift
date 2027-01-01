import Foundation
import LearningsCore

public struct EngineSettings: Codable, Equatable, Sendable {
    public var limits = UsageLimits()
    public var models = Models()
    /// From 1 to 3.
    public var runsAtOnce = 2
    /// Where `claude` is, when it isn't in a usual place.
    public var claude: URL?
    public init() {}
}

/// The clock, so that tests don't have to wait for it.
public struct EngineTime: Sendable {
    public var now: @Sendable () -> Date
    public var sleep: @Sendable (Duration) async throws -> Void

    public init(now: @escaping @Sendable () -> Date, sleep: @escaping @Sendable (Duration) async throws -> Void) {
        (self.now, self.sleep) = (now, sleep)
    }

    /// Goes on counting while the Mac sleeps.
    public static let real = EngineTime(now: { .now }, sleep: { try await ContinuousClock().sleep(for: $0) })
}

public enum Waiting: Equatable, Sendable {
    case usage(until: Date, reason: String)
    case retry(at: Date, reason: String)
    /// Only the person can solve this. Says what to do.
    case needsYou(String)
    /// The CLI doesn't tell how much of the allowance is used, so nothing would stop at the limits.
    case unmeasured
}

/// Everything a screen needs to show about one topic's research.
public struct ResearchSnapshot: Equatable, Sendable {
    public var job: ResearchJob
    public var syllabus: Syllabus?
    public var running: [ResearchTask] = []
    public var usage: UsageWindows?
    public var estimate: TopicEstimate?
    public var waiting: Waiting?
}

/// Researches one topic, from the name to the last lesson. Everything it knows is on disk, so it can stop at any moment.
public actor Researcher {
    public nonisolated let snapshots: AsyncStream<ResearchSnapshot>
    private let publish: AsyncStream<ResearchSnapshot>.Continuation
    private let topicFolder: URL
    private let store: JobStore
    private let claude: any ClaudeRunning
    private let time: EngineTime
    private var settings: EngineSettings

    private var job: ResearchJob?
    private var syllabus: Syllabus?
    private var estimate: TopicEstimate?
    private var usage: UsageWindows?
    private var waiting: Waiting?
    private var running: [ResearchTask: Task<Void, Never>] = [:]
    private var probe: Task<Void, Never>?
    private var alarm: Task<Void, Never>?
    /// Times in a row that something went wrong. Decides how long to wait.
    private var setbacks = 0
    /// How many of them happened while doing real work, and how many were answers we don't understand.
    private var failedWork = 0, strangeAnswers = 0
    /// After trouble, a tiny question shows whether Claude can be reached before more is asked.
    private var isShaken = false
    /// Tasks that failed since the last success, and how often each one failed while others worked.
    private var doubtful: Set<ResearchTask> = []
    private var strikes: [ResearchTask: Int] = [:]
    private var isStopped = false

    public init(topicFolder: URL, claude: any ClaudeRunning, settings: EngineSettings, time: EngineTime = .real) {
        (self.topicFolder, self.claude, self.settings, self.time) = (topicFolder, claude, settings, time)
        store = JobStore(folder: topicFolder.appending(path: "research"))
        (snapshots, publish) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(1))
    }

    // MARK: What the person can do

    public func start(title: String, focus: String) {
        guard job == nil else { return }
        load()
        guard job == nil, waiting == nil else { return advance() }
        save { $0 = ResearchJob(topic: topicFolder.lastPathComponent, title: title, focus: focus) }
        advance()
    }

    /// Reads what is on disk, without starting anything.
    public func load() {
        guard job == nil else { return }
        do {
            job = try store.loadJob()
            syllabus = try store.load(Syllabus.self, "syllabus")
            estimate = try store.load(TopicEstimate.self, "estimate")
        } catch {
            waiting = .needsYou("The saved research can't be read: \(plainDescription(of: error))")
        }
        show()
    }

    /// Starts, goes on after a pause, or tries again after a problem.
    public func resume() {
        load()
        guard job != nil else { return }
        (waiting, setbacks, failedWork, strangeAnswers) = (nil, 0, 0, 0)
        alarm?.cancel()
        save { $0.isPaused = false }
        advance()
    }

    /// For the start of the app.
    public func resumeUnlessPaused() {
        load()
        if job?.isPaused == false { resume() }
    }

    /// Runs that are going on may finish, because their cost is already paid.
    public func pause() {
        save { $0.isPaused = true }
        show()
    }

    /// Keeps a change to the syllabus while the person is still checking it.
    public func edit(_ edited: Syllabus) {
        guard job?.phase == .review else { return }
        syllabus = edited
        keep { try store.save(edited, as: "syllabus") }
        show()
    }

    public func approve(_ edited: Syllabus) {
        guard job?.phase == .review else { return }
        syllabus = edited
        keep {
            try store.save(edited, as: "syllabus")
            try publishTopic()
        }
        save { $0.phase = .pilot }
        advance()
    }

    public func continueAfterPilot() {
        guard job?.phase == .pilotReview else { return }
        save { $0.phase = .writing }
        advance()
    }

    /// Looks the lesson's facts up again and corrects it. The present version stays until the new one is checked.
    public func report(_ problem: String, lesson: String) {
        save { job in
            let old = job.lessons[lesson]
            job.lessons[lesson] = LessonWork(step: .waiting, request: problem, isReported: true, taught: old?.taught, missing: old?.missing)
            job.researched.remove(lesson)
        }
        advance()
    }

    /// Gives a lesson that failed a new chance, from its facts on. What was wrong with it is not forgotten.
    public func retry(lesson: String) {
        guard job?.step(lesson) == .needsAttention else { return }
        save { job in
            job.lessons[lesson]?.step = .waiting
            job.lessons[lesson]?.note = nil
            job.researched.remove(lesson)
            // These phases only wait for the person, so the work goes back to the one before.
            switch job.phase {
            case .pilotReview: job.phase = .pilot
            case .finished: job.phase = .writing
            default: break
            }
        }
        advance()
    }

    /// The person accepts that nothing can stop at the limits.
    public func goOnUnmeasured() {
        save { $0.isUnmeasured = true }
        if waiting == .unmeasured { waiting = nil }
        advance()
    }

    public func change(_ settings: EngineSettings) {
        self.settings = settings
        if case .usage = waiting { waiting = nil }
        advance()
    }

    /// For quitting. What is going on is lost, what is finished stays. Returns when nothing runs any more.
    public func stop() async {
        isStopped = true
        alarm?.cancel()
        probe?.cancel()
        running.values.forEach { $0.cancel() }
        for task in running.values { await task.value }
        await probe?.value
        publish.finish()
    }

    // MARK: What comes next

    private func advance() {
        defer { show() }
        guard !isStopped, let job, waiting == nil, probe == nil else { return }
        let next = Planner.next(job, syllabus, running: Set(running.keys), slots: settings.runsAtOnce, doubtful: doubtful)
        if next.isEmpty { return running.isEmpty && !job.isPaused ? finishPhase() : () }

        // Nothing new starts on old numbers or after trouble. What is running may bring news. Otherwise a tiny question does.
        if isShaken || (!isMeasured && job.isUnmeasured != true) { return running.isEmpty ? readUsage() : () }
        if case .wait(let until, let reason) = UsageGuard.decide(usage, limits: settings.limits, now: time.now()) {
            return wait(.usage(until: until, reason: reason), until: until.addingTimeInterval(60))
        }
        for task in next { start(task) }
    }

    private func start(_ task: ResearchTask) {
        running[task] = Task {
            var problem: (any Error)?
            do { try await perform(task) } catch { problem = error }
            finished(task, problem)
        }
    }

    private func finished(_ task: ResearchTask, _ problem: (any Error)?) {
        running[task] = nil
        if let problem { handle(problem, in: task) } else { worked(task) }
        advance()
    }

    private func worked(_ task: ResearchTask) {
        (setbacks, failedWork, strangeAnswers, isShaken) = (0, 0, 0, false)
        strikes[task] = nil
        // Claude works, so whatever failed before this has a problem of its own.
        for other in doubtful where other != task { strikes[other, default: 0] += 1 }
        doubtful = []
    }

    /// The CLI told not long ago how much of the allowance is used.
    private var isMeasured: Bool { usage.map { time.now().timeIntervalSince($0.at) <= 600 } ?? false }

    /// A tiny run, because only an answer from Claude says how much of the allowance is used.
    private func readUsage(then done: (@Sendable () async -> Void)? = nil) {
        probe = Task {
            do {
                if let usage = try await steps().readUsage() { took(usage) }
                isShaken = false
                if !isMeasured, job?.isUnmeasured != true { waiting = .unmeasured }
            } catch { handle(error, in: nil) }
            probe = nil
            await done?()
            advance()
        }
    }

    private func finishPhase() {
        guard let job, var course = syllabus else { return }
        switch job.phase {
        case .pilot: readUsage { [weak self] in await self?.finishPilot() }
        case .writing:
            var next = job
            if next.closeGaps(in: &course) {
                syllabus = course
                keep {
                    try store.save(course, as: "syllabus")
                    try publishTopic()
                }
                save { $0 = next }
                advance()
            } else {
                save { $0.phase = .finished }
            }
        case .collecting, .arranging, .review, .pilotReview, .finished: break
        }
    }

    private func finishPilot() {
        guard let syllabus, let pilot = syllabus.pilot, let module = syllabus.modules.first(where: { $0.lessons.contains(pilot) }) else { return }
        let runs = store.runs().filter { [pilot.id, module.id].contains($0.subject) || $0.step == Steps.usageStep }
        estimate = TopicEstimate.make(pilot: runs, lessonsLeft: syllabus.lessons.count - 1, modulesLeft: syllabus.modules.count - 1, runsAtOnce: settings.runsAtOnce)
        keep { if let estimate { try store.save(estimate, as: "estimate") } }
        save { $0.phase = .pilotReview }
    }

    // MARK: Trouble

    private func handle(_ problem: any Error, in task: ResearchTask?) {
        switch problem {
        case is CancellationError, ClaudeProblem.stopped: break
        case ClaudeProblem.limitReached(let until):
            let until = until ?? time.now().addingTimeInterval(3600)
            wait(.usage(until: until, reason: "Your Claude allowance is used up."), until: until.addingTimeInterval(60))
        case ClaudeProblem.busy(let reason): setback(reason, in: task)
        case ClaudeProblem.unreadable(let version, let detail):
            setback("This version of Claude Code (\(version)) answers in a way Learnings doesn't understand. \(detail)", in: task, isStrange: true)
        case ClaudeProblem.extraTools(let version, let tools):
            waiting = .needsYou("This version of Claude Code (\(version)) gives Claude tools that Learnings didn't ask for (\(tools.joined(separator: ", "))), so it was stopped.")
        case ClaudeProblem.signedOut:
            waiting = .needsYou("Claude is signed out. Open Terminal, run `claude`, sign in, and then try again.")
        case ClaudeProblem.notInstalled:
            waiting = .needsYou("Claude Code wasn't found on this Mac. Install it, or choose where it is in Settings.")
        case ClaudeProblem.unknownModel(let model):
            waiting = .needsYou("Claude doesn't know the model “\(model)”. Choose another one in Settings.")
        case ClaudeProblem.noValidAnswer, ClaudeProblem.tooExpensive:
            fail(task, problem as? ClaudeProblem == .tooExpensive ? "It needed far more work than expected and was stopped." : "Claude gave no usable answer, three times.")
        case let problem as StepProblem:
            let faults = problem.issues.prefix(5).map { "• \($0.path): \($0.message)" }.joined(separator: "\n")
            waiting = .needsYou("The syllabus still has \(problem.issues.count) faults after three tries. Trying again goes on from here.\n\(faults)")
        default:
            waiting = .needsYou("The research couldn't be saved: \(problem.localizedDescription)")
        }
    }

    /// Waits and tries again by itself, at first soon and later once an hour, so a night without internet needs nobody.
    /// A task that fails while others work is put aside. When no work succeeds, no lesson is to blame, and the person is asked.
    private func setback(_ reason: String, in task: ResearchTask?, isStrange: Bool = false) {
        if let task {
            doubtful.insert(task)
            if strikes[task, default: 0] >= 2 {
                strikes[task] = nil
                doubtful.remove(task)
                return fail(task, "Claude stopped in the middle of it, three times. \(reason)")
            }
        }
        isShaken = true
        // Two runs that fail together are one setback.
        guard waiting == nil else { return }
        if task != nil { failedWork += 1 }
        if isStrange { strangeAnswers += 1 }
        guard failedWork <= 6, strangeAnswers <= 3 else {
            return waiting = .needsYou(isStrange ? reason : "Claude answers, but its work failed \(failedWork) times in a row. \(reason)")
        }
        let minutes = [1.0, 5, 15]
        let at = time.now().addingTimeInterval((setbacks < minutes.count ? minutes[setbacks] : 60) * 60)
        setbacks += 1
        wait(.retry(at: at, reason: reason), until: at)
    }

    /// One lesson, or the lessons of one module, can't be made. The others go on.
    private func fail(_ task: ResearchTask?, _ reason: String) {
        func mark(_ lessons: [String], _ note: String) {
            save { job in
                for id in lessons {
                    job.lessons[id, default: LessonWork(step: .waiting)].step = .needsAttention
                    job.lessons[id]?.note = note
                }
            }
        }
        switch task {
        case .write(let id), .check(let id): mark([id], reason)
        case .sources(let id):
            mark(syllabus?.modules.first { $0.id == id }?.lessons.map(\.id).filter { job?.step($0) == .waiting && job?.researched.contains($0) == false } ?? [], "No facts could be gathered for it. \(reason)")
        case .collect, .arrange: waiting = .needsYou("The syllabus couldn't be made. \(reason)")
        case nil: break
        }
    }

    private func wait(_ reason: Waiting, until date: Date) {
        waiting = reason
        alarm?.cancel()
        alarm = Task {
            guard (try? await time.sleep(.seconds(max(0, date.timeIntervalSince(time.now()))))) != nil, waiting == reason else { return }
            waiting = nil
            advance()
        }
    }

    // MARK: The work

    private func steps() -> Steps {
        let today = time.now().formatted(.iso8601.year().month().day())
        return Steps(claude: claude, models: settings.models, store: store, today: today, now: time.now) { [weak self] usage in
            Task { await self?.took(usage) }
        }
    }

    private func took(_ new: UsageWindows) {
        // A report without numbers says nothing, and must not erase the last ones.
        guard new.fiveHour != nil || new.weekly != nil else { return }
        usage = UsageWindows(fiveHour: new.fiveHour ?? usage?.fiveHour, weekly: new.weekly ?? usage?.weekly, at: time.now())
        if job?.isUnmeasured != nil { save { $0.isUnmeasured = nil } }
        show()
    }

    private func perform(_ task: ResearchTask) async throws {
        guard let job else { return }
        let steps = steps()
        switch task {
        case .collect:
            _ = try await steps.collect(topic: job.title, focus: job.focus)
            save { $0.phase = .arranging }
        case .arrange:
            let collected = try await steps.collect(topic: job.title, focus: job.focus)
            let result = try await steps.arrange(collected, focus: job.focus)
            try store.save(result, as: "syllabus")
            syllabus = result
            save { $0.phase = .review }
        case .sources(let id):
            guard let syllabus, let module = syllabus.modules.first(where: { $0.id == id }) else { return }
            let lessons = module.lessons.map(\.id).filter { !job.researched.contains($0) && job.step($0) == .waiting }
            let known = try store.load(SourceNotes.self, "notes-\(id)")
            let notes = try await steps.sources(module: module, lessons: lessons, in: syllabus, known: known, requests: job.lessons.compactMapValues(\.request))
            try store.save(notes, as: "notes-\(id)")
            save { $0.researched.formUnion(lessons) }
        case .write(let id):
            guard let (syllabus, lesson, notes) = try material(id) else { return }
            let draft = try await steps.write(lesson, in: syllabus, notes: notes, previous: current(id), request: job.lessons[id]?.request)
            try store.save(draft, as: "draft-\(id)")
            save { $0.lessons[id, default: LessonWork(step: .waiting)].step = .drafted }
        case .check(let id):
            guard let (syllabus, lesson, notes) = try material(id) else { return }
            guard let draft = try store.load(LessonOutcome.self, "draft-\(id)") else { return save { $0.lessons[id]?.step = .waiting } }
            let result = try await steps.check(draft, lesson: lesson, in: syllabus, notes: notes, request: job.lessons[id]?.request)
            let claims = try store.load(LessonOutcome.self, "result-\(id)")?.claims ?? []
            try accept(result, lesson: id, hasGoodVersion: current(id).map { steps.issues($0, lesson, notes, claims: claims).isEmpty } ?? false)
        }
    }

    private func material(_ id: String) throws -> (Syllabus, PlannedLesson, SourceNotes)? {
        guard let syllabus, let module = syllabus.modules.first(where: { $0.lessons.contains { $0.id == id } }), let lesson = module.lessons.first(where: { $0.id == id }) else { return nil }
        return (syllabus, lesson, try store.load(SourceNotes.self, "notes-\(module.id)") ?? SourceNotes(sources: [], facts: [], images: [], videos: [], notFound: []))
    }

    /// The version people read now, when the reader finds nothing wrong with it.
    private func current(_ id: String) -> Lesson? {
        guard let loaded = TopicLibrary(roots: []).load(folder: topicFolder), loaded.attention[id] == nil, case .ready(let lesson) = loaded.lessons[id] else { return nil }
        return lesson
    }

    private func accept(_ result: LessonOutcome, lesson id: String, hasGoodVersion: Bool) throws {
        let old = job?.lessons[id], isGood = result.faults.isEmpty
        let faults = result.faults.prefix(5).joined(separator: "\n")
        if !isGood, hasGoodVersion {
            // A rewrite never makes a good lesson worse. A gap it could not close shows on Coverage.
            return save { job in
                guard old?.isReported == true else { return job.lessons[id] = LessonWork(step: .done, taught: old?.taught, missing: result.missing.merging(old?.missing ?? [:]) { $1 }) }
                job.lessons[id]?.step = .needsAttention
                job.lessons[id]?.note = "The new version still had faults, so the old version stays.\n\(faults)"
            }
        }
        try store.save(result, as: "result-\(id)")
        try JobStore(folder: topicFolder.appending(path: "lessons")).save(result.lesson, as: id)
        save { job in
            job.lessons[id] = isGood
                ? LessonWork(step: .done, taught: result.covers, missing: result.missing)
                : LessonWork(step: .needsAttention, note: faults, request: old?.request, isReported: old?.isReported, taught: result.covers, missing: result.missing)
        }
    }

    // MARK: Disk

    private func publishTopic() throws {
        guard let syllabus else { return }
        try JobStore(folder: topicFolder).save(syllabus.topic(id: topicFolder.lastPathComponent), as: "topic")
    }

    private func save(_ change: (inout ResearchJob) -> Void) {
        var changed = job ?? ResearchJob(topic: topicFolder.lastPathComponent, title: "", focus: "")
        change(&changed)
        job = changed
        keep { try store.save(changed, as: "job") }
    }

    /// Work that can't be saved would be paid for twice, so the research stops there.
    private func keep(_ write: () throws -> Void) {
        do { try write() } catch { waiting = .needsYou("The research couldn't be saved: \(error.localizedDescription)") }
    }

    private func show() {
        guard !isStopped, let job = job ?? (waiting == nil ? nil : ResearchJob(topic: topicFolder.lastPathComponent, title: topicFolder.lastPathComponent, focus: "")) else { return }
        publish.yield(ResearchSnapshot(
            job: job, syllabus: syllabus, running: running.keys.sorted { "\($0)" < "\($1)" }, usage: usage, estimate: estimate, waiting: waiting))
    }
}
