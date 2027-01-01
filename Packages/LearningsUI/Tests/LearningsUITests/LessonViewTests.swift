@testable import LearningsCore
import SwiftUI
import Testing
@testable import LearningsUI

@MainActor @Suite struct LessonViewTests {
    let narrator = FakeNarrator()

    func page(_ id: String = "gallery-visuals") -> LessonPageModel {
        let ref = Gallery.topic.topic.lessons.first { $0.id == id }!
        return LessonPageModel(lesson: Gallery.lesson(id), ref: ref, narrator: narrator)
    }

    @Test func everyVisualHasAPlayer() {
        #expect(page().players.count == 8)
    }

    @Test func keysDriveTheActiveVisual() {
        let page = page()
        page.activeVisual = "v-tree"
        #expect(page.handle(.right))
        #expect(page.players["v-tree"]!.index == 1 && page.players["v-scene"]!.index == 0)
        #expect(page.handle(.left))
        #expect(page.players["v-tree"]!.index == 0)
        #expect(page.handle(.space))
        #expect(page.players["v-tree"]!.isPlaying)
        page.stopAll()
    }

    @Test func keysAreIgnoredWhileTyping() {
        let page = page()
        page.activeVisual = "v-tree"
        page.isTyping = true
        for key in [PageKey.space, .left, .right] { #expect(!page.handle(key)) }
        #expect(page.players["v-tree"]!.index == 0 && !page.players["v-tree"]!.isPlaying)
    }

    @Test func keysDoNothingWithoutAVisual() {
        #expect(!page().handle(.space))
    }

    @Test func activeVisualIsTheTopmostInView() {
        let page = page()
        page.visual("v-tree", isInView: true)
        page.visual("v-scene", isInView: true)
        #expect(page.activeVisual == "v-scene")
        page.visual("v-scene", isInView: false)
        #expect(page.activeVisual == "v-tree")
    }

    @Test func aTouchedVisualStaysActiveWhileInView() {
        let page = page()
        page.visual("v-scene", isInView: true)
        page.visual("v-tree", isInView: true)
        page.touch("v-tree")
        #expect(page.activeVisual == "v-tree")
        page.visual("v-tree", isInView: false)
        #expect(page.activeVisual == "v-scene")
    }

    @Test func onlyOneVisualPlaysAtATime() {
        let page = page()
        page.players["v-scene"]!.play()
        page.players["v-tree"]!.play()
        #expect(!page.players["v-scene"]!.isPlaying && page.players["v-tree"]!.isPlaying)
        page.stopAll()
    }

    @Test func stopAllStopsEverything() async {
        let page = page()
        narrator.holds = true
        page.players["v-scene"]!.narrationOn = true
        page.players["v-scene"]!.play()
        await waitUntil { !narrator.spoken.isEmpty }
        page.stopAll()
        #expect(page.players.values.allSatisfy { !$0.isPlaying } && narrator.stopCount == 1)
        page.players["v-scene"]!.narrationOn = false
    }

    @Test(arguments: ["images-and-layers", "gallery-blocks", "gallery-visuals"]) func fullLessonRenders(id: String) throws {
        let view = LessonView(
            model: page(id), breadcrumb: "Docker (sample) › Basics › Gallery", mediaFolder: Gallery.topic.mediaFolder,
            onRead: {}, onQuizFinished: { _, _ in })
        for width in [361, 680] as [CGFloat] {
            for shot in try snapshot(view, "lesson-\(id)", width: width).values {
                #expect(shot.size.width <= width && shot.size.height > 1000)
            }
        }
    }

    @Test(arguments: [0.9, 1.5] as [CGFloat]) func lessonFitsAtEveryTextSize(scale: CGFloat) throws {
        let view = LessonView(
            model: page("images-and-layers"), breadcrumb: "Docker (sample) › Basics › Images and containers", mediaFolder: nil,
            onRead: {}, onQuizFinished: { _, _ in })
        #expect(try snapshot(view, "lesson-size", width: 680, scale: scale)[.light]!.size.width <= 680)
    }
}
