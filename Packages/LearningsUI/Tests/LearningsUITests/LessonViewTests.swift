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
        #expect(page.activeVisual == "v-tree", "part of it can still be seen")
        page.visualLeft("v-tree")
        #expect(page.activeVisual == "v-scene")
    }

    @Test func clickingAPartlyVisibleVisualGivesItTheKeys() {
        let page = page()
        page.visual("v-scene", isInView: true)
        page.touch("v-sequence")
        #expect(page.activeVisual == "v-sequence")
    }

    @Test func aRemovedVisualLosesTheKeys() {
        let page = page()
        page.visual("v-scene", isInView: true)
        page.visualLeft("v-scene")
        #expect(page.activeVisual == nil && !page.handle(.space))
    }

    @Test func narrationIsOneSettingForThePage() {
        let page = page()
        let scene = page.players["v-scene"]!, tree = page.players["v-tree"]!
        let before = scene.narrationOn
        defer { scene.narrationOn = before }
        scene.narrationOn = true
        #expect(tree.narrationOn)
        #expect(self.page().players["v-grid"]!.narrationOn, "the next lesson remembers it")
        tree.narrationOn = false
        #expect(!scene.narrationOn)
    }

    @Test func finishingTheQuizCountsAsReading() {
        let page = page()
        var calls: [String] = []
        page.onRead = { calls.append("read") }
        page.onQuizFinished = { calls.append("\($0)/\($1)") }
        page.quizFinished(correct: 4, total: 4)
        page.reachedQuiz()
        #expect(calls == ["read", "4/4"], "read comes first, and only once")
    }

    /// The moving dots of a scene are only worth playing when somebody can see them.
    @Test func motionWaitsUntilTheVisualIsSeen() {
        let page = page("images-and-layers")
        let hosting = NSHostingView(rootView: ScrollView {
            LessonView(model: page, breadcrumb: "", mediaFolder: nil).padding(20)
        })
        hosting.frame = CGRect(x: 0, y: 0, width: 760, height: 700)
        let window = NSWindow(contentRect: hosting.frame, styleMask: .titled, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        defer { window.close() }
        func settle() {
            for _ in 0..<15 {
                hosting.layoutSubtreeIfNeeded()
                RunLoop.current.run(until: .now + 0.02)
            }
        }
        settle()
        let player = page.players["v-cow"]!
        #expect(player.motion == nil)

        func scrollViews(_ view: NSView) -> [NSScrollView] { [view as? NSScrollView].compactMap(\.self) + view.subviews.flatMap(scrollViews) }
        let scroll = scrollViews(hosting).max { ($0.documentView?.frame.height ?? 0) < ($1.documentView?.frame.height ?? 0) }!
        for y in stride(from: 0, to: scroll.documentView!.frame.height, by: 150) where player.motion == nil {
            scroll.contentView.scroll(to: CGPoint(x: 0, y: y))
            scroll.reflectScrolledClipView(scroll.contentView)
            settle()
        }
        let first = player.motion
        #expect(first != nil)
        player.play()
        #expect(player.motion != nil && player.motion != first, "Play shows the first step's movement again")
        player.stop()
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
            model: page(id), breadcrumb: "Docker (sample) › Basics › Gallery", mediaFolder: Gallery.topic.mediaFolder)
        for width in [361, 680] as [CGFloat] {
            for shot in try snapshot(view, "lesson-\(id)", width: width).values {
                #expect(shot.size.width <= width && shot.size.height > 1000)
            }
        }
    }

    @Test(arguments: [0.9, 1.5] as [CGFloat]) func lessonFitsAtEveryTextSize(scale: CGFloat) throws {
        let view = LessonView(
            model: page("images-and-layers"), breadcrumb: "Docker (sample) › Basics › Images and containers", mediaFolder: nil)
        #expect(try snapshot(view, "lesson-size", width: 680, scale: scale)[.light]!.size.width <= 680)
    }

    /// A researched lesson has 30 sources or more. The list must not make the page long.
    @Test func sourcesAreFoldedAway() throws {
        func height(sources count: Int) throws -> CGFloat {
            var lesson = Gallery.lesson("gallery-blocks")
            lesson.sources = (0..<count).map { Source(id: "s\($0)", title: "Docker Docs: page \($0)", url: URL(string: "https://docs.docker.com/\($0)")!, checked: "2027-01-01") }
            let ref = Gallery.topic.topic.lessons.first { $0.id == "gallery-blocks" }!
            let model = LessonPageModel(lesson: lesson, ref: ref, narrator: narrator)
            return try snapshot(LessonView(model: model, breadcrumb: "", mediaFolder: Gallery.topic.mediaFolder), "sources", width: 680)[.light]!.size.height
        }
        #expect(try height(sources: 34) == height(sources: 2))
    }
}
