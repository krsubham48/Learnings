@testable import LearningsCore
import SwiftUI
import Testing
@testable import LearningsUI

@MainActor final class FakeNarrator: Narrating {
    var spoken: [String] = []
    var stopCount = 0
    /// When set, speaking lasts until `stop` is called.
    var holds = false
    private var waiting: CheckedContinuation<Void, Never>?

    func speak(_ text: String) async {
        spoken.append(text)
        if holds { await withCheckedContinuation { waiting = $0 } }
    }

    func stop() {
        stopCount += 1
        waiting?.resume()
        waiting = nil
    }
}

@MainActor func waitUntil(_ condition: () -> Bool) async {
    for _ in 0..<10_000 where !condition() { await Task.yield() }
}

let instantly: @Sendable (Duration) async throws -> Void = { _ in }
let forever: @Sendable (Duration) async throws -> Void = { _ in try await Task.sleep(for: .seconds(3600)) }

@MainActor @Suite struct VisualPlayerTests {
    static let scene = Gallery.visuals.first { $0.kind.typeName == "scene" }!
    let narrator = FakeNarrator()

    func player(_ sleep: @escaping @Sendable (Duration) async throws -> Void, narrationOn: Bool = false) -> VisualPlayerModel {
        let model = VisualPlayerModel(visual: Self.scene, narrator: narrator, sleep: sleep)
        model.narrationOn = narrationOn
        // Switching narration off for the test also counts as a stop.
        narrator.stopCount = 0
        return model
    }

    @Test func playsToTheEndAndStops() async {
        let model = player(instantly)
        model.play()
        #expect(model.isPlaying)
        await waitUntil { !model.isPlaying }
        #expect(model.index == 3 && !model.isPlaying)
        #expect(narrator.spoken.isEmpty)
    }

    @Test func playAtTheEndRestarts() async {
        let model = player(forever)
        model.seek(to: 3)
        model.play()
        #expect(model.index == 0 && model.isPlaying)
        model.stop()
    }

    @Test func steppingByHandPauses() async {
        let model = player(forever)
        for step in [model.next, model.previous, { model.seek(to: 2) }] {
            model.play()
            await Task.yield()
            step()
            #expect(!model.isPlaying)
        }
        #expect(model.index == 2)
    }

    @Test func pausedPlayerDoesNotCreepForward() async {
        let model = player(instantly)
        model.play()
        model.pause()
        for _ in 0..<50 { await Task.yield() }
        #expect(model.index == 0 && !model.isPlaying)
    }

    @Test func narrationReadsEachStep() async {
        let model = player(instantly, narrationOn: true)
        model.play()
        await waitUntil { !model.isPlaying }
        #expect(narrator.spoken == Self.scene.steps.map(\.caption))
    }

    @Test func stopSilencesNarration() async {
        narrator.holds = true
        let model = player(instantly, narrationOn: true)
        model.play()
        await waitUntil { !narrator.spoken.isEmpty }
        model.stop()
        for _ in 0..<50 { await Task.yield() }
        #expect(narrator.stopCount == 1)
        #expect(model.index == 0 && !model.isPlaying && narrator.spoken.count == 1)
    }

    @Test func stoppingAnIdlePlayerLeavesOthersTalking() {
        // Whatever the last lesson, or a test running at the same time, left behind.
        let before = NarrationSetting()
        let wasOn = before.isOn
        before.isOn = true
        defer { before.isOn = wasOn }
        player(instantly).stop()
        #expect(narrator.stopCount == 0)
    }

    @Test func seekIsClamped() {
        let model = player(instantly)
        model.seek(to: 99)
        #expect(model.index == 3)
        model.seek(to: -5)
        #expect(model.index == 0)
        model.previous()
        #expect(model.index == 0)
    }

    @Test func shortCaptionsStayLongEnough() {
        func step(_ words: Int) -> VisualStep {
            decode(VisualStep.self, #"{"caption":"\#(Array(repeating: "word", count: words).joined(separator: " "))"}"#)
        }
        #expect(VisualPlayerModel.duration(of: step(1)) == .seconds(2.5))
        #expect(VisualPlayerModel.duration(of: step(27)) == .milliseconds(10_800))
    }

    @Test func aVisualWithoutStepsIsSafe() {
        let model = VisualPlayerModel(
            visual: Visual(title: "T", alt: "A", kind: Self.scene.kind, steps: []), narrator: narrator, sleep: instantly)
        model.play()
        model.next()
        #expect(model.index == 0 && !model.isPlaying)
    }

    @Test(arguments: [361, 680] as [CGFloat]) func sceneRendersAtEveryStep(width: CGFloat) throws {
        let model = player(instantly)
        var sizes: Set<String> = []
        for index in Self.scene.steps.indices {
            model.seek(to: index)
            let shot = try snapshot(VisualPlayerView(model: model), "player-scene-\(index)", width: width)[.light]!
            #expect(shot.size.width == width)
            sizes.insert("\(shot.size.height)")
        }
        #expect(sizes.count == 1, "the page must not jump between steps")
    }
}
