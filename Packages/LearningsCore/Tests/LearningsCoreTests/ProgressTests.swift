import Foundation
import Testing
@testable import LearningsCore

@Suite struct ProgressTests {
    static let lesson = LessonKey(topic: "docker", lesson: "layers")

    /// Events one second apart, in the order given.
    static func events(_ actions: ProgressEvent.Action...) -> [ProgressEvent] {
        actions.enumerated().map {
            ProgressEvent(id: UUID(), at: Date(timeIntervalSince1970: Double($0)), device: "mac", lesson: lesson, action: $1)
        }
    }

    static func status(_ actions: ProgressEvent.Action...) -> LessonStatus {
        ProgressSummary(events: actions.enumerated().map {
            ProgressEvent(id: UUID(), at: Date(timeIntervalSince1970: Double($0)), device: "mac", lesson: lesson, action: $1)
        }).status(of: lesson)
    }

    @Test func doneNeedsReadingAndEightyPercent() {
        #expect(Self.status() == .notStarted)
        #expect(Self.status(.opened) == .started)
        #expect(Self.status(.opened, .read, .quizFinished(correct: 4, total: 5)) == .done)
        #expect(Self.status(.opened, .read, .quizFinished(correct: 3, total: 4)) == .started)
        #expect(Self.status(.opened, .quizFinished(correct: 5, total: 5)) == .started)
        #expect(Self.status(.opened, .quizFinished(correct: 0, total: 0), .read) == .started)
    }

    @Test func bestAttemptCounts() {
        let summary = ProgressSummary(events: Self.events(
            .read, .quizFinished(correct: 2, total: 5), .quizFinished(correct: 5, total: 5), .quizFinished(correct: 1, total: 5)))
        #expect(summary.bestScore(of: Self.lesson) == 1)
        #expect(summary.status(of: Self.lesson) == .done)
    }

    @Test func manualMarksWork() {
        #expect(Self.status(.opened, .markedDone) == .done)
        #expect(Self.status(.opened, .markedDone, .markedNotDone) == .started)
        #expect(Self.status(.read, .quizFinished(correct: 5, total: 5), .markedNotDone) == .started)
    }

    @Test func reopeningKeepsAManualMark() {
        #expect(Self.status(.markedDone, .opened, .read) == .done)
        #expect(Self.status(.read, .quizFinished(correct: 5, total: 5), .markedNotDone, .opened, .read) == .started)
    }

    @Test func passingAfterNotDoneCountsAgain() {
        #expect(Self.status(.read, .markedNotDone, .quizFinished(correct: 5, total: 5)) == .done)
        #expect(Self.status(.read, .markedNotDone, .quizFinished(correct: 2, total: 5)) == .started)
    }

    @Test func orderAndDuplicatesDontMatter() {
        let events = Self.events(.opened, .read, .markedDone, .markedNotDone, .quizFinished(correct: 5, total: 5), .markedNotDone, .opened)
        let expected = ProgressSummary(events: events).status(of: Self.lesson)
        #expect(expected == .started)
        for seed in UInt64(0)..<30 {
            var generator = SplitMix64(state: seed)
            let mixed = (events + events).shuffled(using: &generator)
            #expect(ProgressSummary(events: mixed).status(of: Self.lesson) == expected)
        }
    }

    @Test func lastOpenedIsTheNewest() {
        let other = LessonKey(topic: "docker", lesson: "volumes")
        let events = [
            ProgressEvent(at: Date(timeIntervalSince1970: 9), device: "mac", lesson: other, action: .opened),
            ProgressEvent(at: Date(timeIntervalSince1970: 1), device: "mac", lesson: Self.lesson, action: .opened),
        ]
        #expect(ProgressSummary(events: events).lastOpened == other)
        #expect(ProgressSummary(events: []).lastOpened == nil)
    }

    // MARK: Saving

    let file = FileManager.default.temporaryDirectory.appending(path: "learnings-\(UUID().uuidString)/progress.jsonl")

    @Test func missingFileMeansNoProgress() async throws {
        #expect(try await ProgressStore(file: file).load() == [])
    }

    @Test func savedEventsComeBack() async throws {
        let events = Self.events(.opened, .read, .quizFinished(correct: 4, total: 5), .markedDone, .markedNotDone)
        let store = ProgressStore(file: file)
        for event in events { try await store.append(event) }
        #expect(try await ProgressStore(file: file).load() == events)
    }

    @Test func halfWrittenLastLineIsSkipped() async throws {
        let events = Self.events(.opened, .read, .markedDone, .opened)
        let store = ProgressStore(file: file)
        for event in events.prefix(3) { try await store.append(event) }
        let data = try Data(contentsOf: file)
        try data.dropLast(20).write(to: file)

        let reopened = ProgressStore(file: file)
        #expect(try await reopened.load() == Array(events.prefix(2)))
        try await reopened.append(events[3])
        #expect(try await ProgressStore(file: file).load() == [events[0], events[1], events[3]])
    }

    @Test func savingToAnImpossiblePlaceThrows() async throws {
        let store = ProgressStore(file: URL(filePath: "/dev/null/progress.jsonl"))
        await #expect(throws: (any Error).self) { try await store.append(Self.events(.opened)[0]) }
    }
}
