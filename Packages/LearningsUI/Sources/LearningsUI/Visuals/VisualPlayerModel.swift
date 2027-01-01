import Foundation
import LearningsCore
import Observation

/// Plays a visual step by step, with or without narration.
@MainActor @Observable public final class VisualPlayerModel {
    public let visual: Visual
    public private(set) var index = 0
    public private(set) var isPlaying = false
    /// Called when playing starts, so the page can stop the other visuals.
    var onPlay: (() -> Void)?

    public var narrationOn: Bool {
        didSet {
            UserDefaults.standard.set(narrationOn, forKey: Self.narrationKey)
            if !narrationOn, isPlaying { narrator.stop() }
        }
    }

    private static let narrationKey = "narrationOn"
    private let narrator: any Narrating
    private let sleep: @Sendable (Duration) async throws -> Void
    private var playing: Task<Void, Never>?

    public init(
        visual: Visual, narrator: any Narrating,
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.visual = visual
        self.narrator = narrator
        self.sleep = sleep
        narrationOn = UserDefaults.standard.bool(forKey: Self.narrationKey)
    }

    public var state: VisualState { visual.state(at: index) }
    private var last: Int { max(visual.steps.count - 1, 0) }

    public func play() {
        guard visual.steps.count > 1, !isPlaying else { return }
        if index == last { index = 0 }
        isPlaying = true
        onPlay?()
        playing = Task { await run() }
    }

    /// Pausing also silences, so `stop` is the same thing by the name a closing page uses.
    public func pause() {
        guard isPlaying else { return }
        isPlaying = false
        playing?.cancel()
        playing = nil
        narrator.stop()
    }

    public func stop() { pause() }
    public func toggle() { isPlaying ? pause() : play() }
    public func next() { seek(to: index + 1) }
    public func previous() { seek(to: index - 1) }

    public func seek(to step: Int) {
        pause()
        index = min(max(step, 0), last)
    }

    /// Long enough to read the caption at an easy pace.
    public static func duration(of step: VisualStep) -> Duration {
        let words = step.caption.split(whereSeparator: \.isWhitespace).count
        return .milliseconds(max(2500, Int((Double(words) / 2.7 * 1000 + 800).rounded())))
    }

    private func run() async {
        while !Task.isCancelled {
            let step = visual.steps[index]
            if narrationOn {
                await narrator.speak(step.narration ?? step.caption)
                guard !Task.isCancelled else { return }
                try? await sleep(.milliseconds(400))
            } else {
                try? await sleep(Self.duration(of: step))
            }
            guard !Task.isCancelled else { return }
            if index == last {
                isPlaying = false
                return
            }
            index += 1
        }
    }
}
