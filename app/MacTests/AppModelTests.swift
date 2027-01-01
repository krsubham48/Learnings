import Foundation
import LearningsCore
import SampleTopic
import Testing

@MainActor @Suite struct AppModelTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: "learnings-\(UUID().uuidString)")
    static let blocks = LessonKey(topic: "sample", lesson: "gallery-blocks")
    static let visuals = LessonKey(topic: "sample", lesson: "gallery-visuals")

    func model(_ folder: URL? = nil) async -> AppModel {
        let model = AppModel(roots: [SampleTopic.root], supportFolder: folder ?? self.folder)
        await model.start()
        return model
    }

    @Test func firstStartOpensTheFirstLesson() async {
        let model = await model()
        let first = model.topics.first!.topic.lessons.first!
        #expect(model.selection == LessonKey(topic: "sample", lesson: first.id))
        #expect(model.page?.ref.id == first.id)
    }

    @Test func opensWhereYouLeftOff() async {
        let first = await model()
        first.selection = Self.visuals
        await first.saved()
        let second = await model()
        #expect(second.selection == Self.visuals && second.page?.lesson.id == "gallery-visuals")
    }

    @Test func progressIsKept() async {
        let first = await model()
        first.selection = Self.visuals
        #expect(first.status(of: Self.visuals) == .started)
        first.record(.markedDone)
        #expect(first.status(of: Self.visuals) == .done)
        await first.saved()
        #expect(await model().status(of: Self.visuals) == .done)
    }

    @Test func leavingALessonStopsItsVisuals() async throws {
        let model = await model()
        model.selection = Self.visuals
        let player = try #require(model.page?.players["v-scene"])
        player.play()
        #expect(player.isPlaying)
        model.selection = Self.blocks
        #expect(!player.isPlaying)
    }

    @Test func stepsThroughLessonsInOrder() async {
        let model = await model()
        let keys = model.topics[0].topic.lessons.map { LessonKey(topic: "sample", lesson: $0.id) }
        #expect(model.nextLesson(after: keys[0]) == keys[1])
        #expect(model.nextLesson(after: keys.last!) == nil)
        #expect(model.previousLesson(before: keys[1]) == keys[0])
        #expect(model.previousLesson(before: keys[0]) == nil)
    }

    @Test func prerequisitesDisappearOnceDone() async {
        let model = await model()
        #expect(model.unmetPrerequisites(of: Self.visuals).map(\.id) == ["gallery-blocks"])
        model.selection = Self.blocks
        model.record(.markedDone)
        #expect(model.unmetPrerequisites(of: Self.visuals).isEmpty)
    }

    @Test func percentDoneCountsLessons() async {
        let model = await model()
        let topic = model.topics[0]
        #expect(model.fractionDone(of: topic) == 0)
        model.selection = Self.blocks
        model.record(.markedDone)
        #expect(model.fractionDone(of: topic) == 1 / Double(topic.topic.lessons.count))
    }

    @Test func aFailedSaveIsReported() async {
        let model = await model(URL(filePath: "/dev/null/nowhere"))
        model.record(.markedDone)
        await model.saved()
        #expect(model.saveProblem != nil)
    }

    @Test func aLessonThatIsGoneFallsBackToTheFirst() async throws {
        let store = ProgressStore(file: folder.appending(path: "progress.jsonl"))
        try await store.append(ProgressEvent(device: "mac", lesson: LessonKey(topic: "old", lesson: "gone"), action: .opened))
        #expect(await model().page != nil)
    }
}
