import Foundation
import IOKit.ps
import LearningsCore
import LearningsEngine
import Observation
import Synchronization

enum AddResult: Equatable {
    case started(String), exists(String)
    /// And what to do about it.
    case invalid(String)
}

/// The research of every topic on this Mac.
@MainActor @Observable final class ResearchModel {
    /// By topic id. Topics that aren't being researched have none.
    private(set) var snapshots: [String: ResearchSnapshot] = [:]

    var settings: EngineSettings {
        didSet {
            guard settings != oldValue else { return }
            chosenProgram.withLock { $0 = settings.claude }
            onSettings(settings)
            Task { [settings, queue, researchers] in
                await queue.setLimit(settings.runsAtOnce)
                for researcher in researchers.values { await researcher.change(settings) }
            }
        }
    }

    /// Called when a topic's lessons changed on disk.
    @ObservationIgnored var onChange: (String) async -> Void = { _ in }
    /// Called with how many topics wait for the person, when that changes.
    @ObservationIgnored var onNeeded: (Int) -> Void = { _ in }
    @ObservationIgnored var onSettings: (EngineSettings) -> Void = { _ in }
    @ObservationIgnored private let topicsFolder: URL
    @ObservationIgnored private let queue: ClaudeQueue
    @ObservationIgnored private let chosenProgram: Chosen
    @ObservationIgnored private var researchers: [String: Researcher] = [:]
    @ObservationIgnored private var hasStarted = false
    @ObservationIgnored private var needed = 0
    @ObservationIgnored private var activity: (any NSObjectProtocol)?

    private final class Chosen: Sendable {
        private let url: Mutex<URL?>
        init(_ url: URL?) { self.url = Mutex(url) }
        func withLock<Result: Sendable>(_ body: (inout URL?) -> Result) -> Result { url.withLock { body(&$0) } }
    }

    /// Without `claude`, the one installed on this Mac is used.
    init(topicsFolder: URL, settings: EngineSettings = EngineSettings(), claude: (any ClaudeRunning)? = nil) {
        let chosen = Chosen(settings.claude)
        (self.topicsFolder, self.settings, chosenProgram) = (topicsFolder, settings, chosen)
        queue = ClaudeQueue(claude ?? InstalledClaude { ClaudeCLI.find(chosen: chosen.withLock { $0 }) }, atOnce: settings.runsAtOnce)
    }

    /// Goes on with everything that was not finished when the app was closed.
    func start() async {
        guard !hasStarted else { return }
        hasStarted = true
        let folders = (try? FileManager.default.contentsOfDirectory(at: topicsFolder, includingPropertiesForKeys: nil)) ?? []
        for folder in folders where FileManager.default.fileExists(atPath: folder.appending(path: "research/job.json").path) {
            await researcher(folder.lastPathComponent).resumeUnlessPaused()
        }
    }

    func add(title: String, focus: String, known: [LoadedTopic]) async -> AddResult {
        let title = String(title.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(120))
        guard title.contains(where: { $0.isLetter || $0.isNumber }) else { return .invalid("Type the name of a topic, such as Docker.") }
        let id = title.safeID()
        if snapshots[id] != nil || FileManager.default.fileExists(atPath: topicsFolder.appending(path: id).path) { return .exists(id) }
        if let same = known.first(where: { $0.topic.title.localizedCaseInsensitiveCompare(title) == .orderedSame }), same.folder.deletingLastPathComponent().path == topicsFolder.path { return .exists(same.id) }
        await researcher(id).start(title: title, focus: String(focus.trimmingCharacters(in: .whitespacesAndNewlines).prefix(300)))
        return .started(id)
    }

    // MARK: Changing the syllabus

    private var earlier: [String: [Syllabus]] = [:]
    /// The syllabus as the person last changed it. What the research still reports from before must not replace it.
    @ObservationIgnored private var edited: [String: Syllabus] = [:]

    func edit(_ topic: String, _ change: (inout Syllabus) -> Void) {
        guard let old = snapshots[topic]?.syllabus else { return }
        var new = old
        change(&new)
        guard new != old else { return }
        earlier[topic, default: []].append(old)
        keep(new, topic)
    }

    func canUndo(_ topic: String) -> Bool { earlier[topic]?.isEmpty == false }

    func undo(_ topic: String) {
        if let last = earlier[topic]?.popLast() { keep(last, topic) }
    }

    private func keep(_ syllabus: Syllabus, _ topic: String) {
        snapshots[topic]?.syllabus = syllabus
        edited[topic] = syllabus
        // Takes the newest when its turn comes, so the last one saved is always the last change.
        Task {
            if let newest = edited[topic] { await researchers[topic]?.edit(newest) }
        }
    }

    // MARK: Going on

    func approve(topic: String) async {
        guard let syllabus = snapshots[topic]?.syllabus else { return }
        earlier[topic] = nil
        await researchers[topic]?.approve(syllabus)
        edited[topic] = nil
    }

    func continueAfterPilot(topic: String) async { await researchers[topic]?.continueAfterPilot() }
    func pause(topic: String) async { await researchers[topic]?.pause() }
    func goOnUnmeasured(topic: String) async { await researchers[topic]?.goOnUnmeasured() }
    func resume(topic: String) async { await researchers[topic]?.resume() }
    func report(_ problem: String, lesson: LessonKey) async { await researchers[lesson.topic]?.report(problem, lesson: lesson.lesson) }
    func retry(_ lesson: LessonKey) async { await researchers[lesson.topic]?.retry(lesson: lesson.lesson) }

    /// Ends the runs that are going on, so that nothing is left running after the app is closed.
    func stop() async {
        for researcher in researchers.values { await researcher.stop() }
    }

    private func researcher(_ id: String) -> Researcher {
        if let known = researchers[id] { return known }
        let new = Researcher(topicFolder: topicsFolder.appending(path: id), claude: queue, settings: settings)
        researchers[id] = new
        Task { [weak self] in
            for await snapshot in new.snapshots { await self?.receive(snapshot, id) }
        }
        return new
    }

    private func receive(_ snapshot: ResearchSnapshot, _ id: String) async {
        let old = snapshots[id]
        var snapshot = snapshot
        if snapshot.job.phase == .review, let edited = edited[id] { snapshot.syllabus = edited }
        snapshots[id] = snapshot
        stayAwake(snapshots.values.contains { !$0.running.isEmpty })
        let nowNeeded = snapshots.values.count(where: \.isHeldUp)
        if nowNeeded != needed {
            needed = nowNeeded
            onNeeded(nowNeeded)
        }
        if snapshot.onDisk != old?.onDisk { await onChange(id) }
    }

    /// Research goes on while nobody uses the Mac, but never at the cost of the battery.
    private func stayAwake(_ isWorking: Bool) {
        let source = IOPSGetProvidingPowerSourceType(IOPSCopyPowerSourcesInfo().takeRetainedValue()).takeUnretainedValue() as String
        let wanted = isWorking && source == kIOPMACPowerKey
        if wanted, activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled], reason: "Researching a topic")
        } else if !wanted, let activity {
            ProcessInfo.processInfo.endActivity(activity)
            self.activity = nil
        }
    }
}

extension ResearchSnapshot {
    /// What the reader can see of it. Changes when a lesson file or the list of lessons changed.
    fileprivate var onDisk: [String] {
        guard let syllabus, ![.collecting, .arranging, .review].contains(job.phase) else { return [] }
        return syllabus.lessons.map { "\($0.id) \([.done, .needsAttention].contains(job.step($0.id)))" }
    }
}
