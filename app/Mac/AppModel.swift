import Foundation
import LearningsCore
import LearningsUI
import Observation

/// What the window shows.
enum Place: Hashable, Sendable {
    case lesson(LessonKey)
    /// How far a topic's research is, by the topic's id.
    case research(String)
    case coverage(String)
}

/// What the app knows: the topics on this Mac, which lesson is open and what has been learned.
@MainActor @Observable final class AppModel {
    private(set) var topics: [LoadedTopic] = []
    private(set) var page: LessonPageModel?
    /// The open lesson was rewritten while it was being read.
    private(set) var hasNewVersion = false
    /// Set when progress could not be saved, and why.
    private(set) var saveProblem: String?
    private var events: [ProgressEvent] = []
    private var summary = ProgressSummary(events: [])
    /// Not on disk yet, oldest first.
    private var unsaved: [ProgressEvent] = []
    private var loadProblem: String?

    var place: Place? {
        didSet { if place != oldValue { openSelection() } }
    }

    /// The open lesson.
    var selection: LessonKey? {
        get { if case .lesson(let key) = place { key } else { nil } }
        set { place = newValue.map(Place.lesson) }
    }

    @ObservationIgnored let topicsFolder: URL

    @ObservationIgnored private let library: TopicLibrary
    @ObservationIgnored private let store: ProgressStore
    @ObservationIgnored private let narrator = SystemNarrator()
    @ObservationIgnored private var saving: Task<Void, Never>?

    @ObservationIgnored private var hasStarted = false

    init(roots: [URL], supportFolder: URL) {
        topicsFolder = supportFolder.appending(path: "Topics")
        library = TopicLibrary(roots: roots + [topicsFolder])
        store = ProgressStore(file: supportFolder.appending(path: "progress.jsonl"))
    }

    /// Loads everything and opens the lesson that was open last.
    func start() async {
        guard !hasStarted else { return }
        hasStarted = true
        topics = await Task.detached { [library] in library.load() }.value
        do {
            events = try await store.load()
        } catch {
            loadProblem = "Your progress could not be read: \(error.localizedDescription)"
            saveProblem = loadProblem
        }
        summary = ProgressSummary(events: events)
        let lessons = allLessons
        // Someone may have chosen something while the topics were loading.
        if place == nil { selection = summary.lastOpened.flatMap { lessons.contains($0) ? $0 : nil } ?? lessons.first }
    }

    /// Reads one topic again after the research changed it. An open lesson stays as it is, with its place, visuals and answers.
    func reload(topic id: String) async {
        let folder = topicsFolder.appending(path: id)
        guard let loaded = await Task.detached(operation: { [library] in library.load(folder: folder) }).value else { return }
        let index = topics.firstIndex { $0.id == loaded.id }
        if let index { topics[index] = loaded } else { topics.append(loaded) }
        topics.sort { $0.topic.title.localizedStandardCompare($1.topic.title) == .orderedAscending }
        guard let selection, selection.topic == loaded.id else { return }
        if let page {
            if case .ready(let lesson) = state(of: selection), lesson != page.lesson { hasNewVersion = true }
        } else {
            openSelection()
        }
    }

    func showNewVersion() { openSelection() }

    // MARK: Lessons

    private var allLessons: [LessonKey] {
        topics.flatMap { topic in topic.topic.lessons.map { LessonKey(topic: topic.id, lesson: $0.id) } }
    }

    func topic(of key: LessonKey) -> LoadedTopic? { topics.first { $0.id == key.topic } }

    func ref(of key: LessonKey) -> LessonRef? { topic(of: key)?.topic.lessons.first { $0.id == key.lesson } }

    func state(of key: LessonKey) -> LessonState { topic(of: key)?.lessons[key.lesson] ?? .missing }

    /// What is wrong with a lesson that opens but breaks a rule, in words for the person reading it.
    func attention(for key: LessonKey) -> [String] {
        (topic(of: key)?.attention[key.lesson] ?? []).map { "\($0.path): \($0.message)" }
    }

    func nextLesson(after key: LessonKey) -> LessonKey? { neighbour(of: key, by: 1) }

    func previousLesson(before key: LessonKey) -> LessonKey? { neighbour(of: key, by: -1) }

    private func neighbour(of key: LessonKey, by offset: Int) -> LessonKey? {
        let lessons = topic(of: key)?.topic.lessons ?? []
        guard let index = lessons.firstIndex(where: { $0.id == key.lesson }), lessons.indices.contains(index + offset) else { return nil }
        return LessonKey(topic: key.topic, lesson: lessons[index + offset].id)
    }

    func unmetPrerequisites(of key: LessonKey) -> [LessonRef] {
        (ref(of: key)?.dependsOn ?? [])
            .map { LessonKey(topic: key.topic, lesson: $0) }
            .filter { status(of: $0) != .done }
            .compactMap(ref)
    }

    private func openSelection() {
        page?.stopAll()
        page = nil
        hasNewVersion = false
        guard let selection, let ref = ref(of: selection), case .ready(let lesson) = state(of: selection) else { return }
        let page = LessonPageModel(lesson: lesson, ref: ref, narrator: narrator)
        page.onRead = { [weak self] in self?.record(.read) }
        page.onQuizFinished = { [weak self] in self?.record(.quizFinished(correct: $0, total: $1)) }
        self.page = page
        record(.opened)
    }

    // MARK: Progress

    func status(of key: LessonKey) -> LessonStatus { summary.status(of: key) }

    func fractionDone(of topic: LoadedTopic) -> Double {
        let lessons = topic.topic.lessons
        guard !lessons.isEmpty else { return 0 }
        return Double(lessons.count { status(of: LessonKey(topic: topic.id, lesson: $0.id)) == .done }) / Double(lessons.count)
    }

    /// Notes something about the open lesson and saves it.
    func record(_ action: ProgressEvent.Action) {
        guard let selection else { return }
        let event = ProgressEvent(device: Self.device, lesson: selection, action: action)
        events.append(event)
        summary = ProgressSummary(events: events)
        unsaved.append(event)
        saving = Task { [saving] in
            await saving?.value
            await saveAll()
        }
    }

    /// Events that could not be saved earlier go first, so nothing is lost when saving works again.
    private func saveAll() async {
        do {
            while let event = unsaved.first {
                try await store.append(event)
                unsaved.removeFirst()
            }
            saveProblem = loadProblem
        } catch {
            saveProblem = "Your progress is not being saved: \(error.localizedDescription)"
        }
    }

    /// Waits until everything recorded so far is on disk.
    func saved() async { await saving?.value }

    /// A made-up name for this Mac, so its events can be told apart from the phone's later.
    private static let device: String = {
        if let known = UserDefaults.standard.string(forKey: "device") { return known }
        let new = "mac-" + UUID().uuidString.prefix(8).lowercased()
        UserDefaults.standard.set(new, forKey: "device")
        return new
    }()
}
