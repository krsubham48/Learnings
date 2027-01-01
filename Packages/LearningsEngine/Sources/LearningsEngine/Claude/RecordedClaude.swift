import Foundation

/// Plays back answers from files, so the app can be tried and tested without using the allowance.
/// The file for a step is `<step>-<subject>.json` or, without one, `<step>.json`.
public struct RecordedClaude: ClaudeRunning {
    private let folder: URL
    private let delay: Duration

    public init(folder: URL, delay: Duration = .milliseconds(150)) {
        (self.folder, self.delay) = (folder, delay)
    }

    public func run(_ request: ClaudeRequest, onUsage: @escaping @Sendable (UsageWindows) -> Void) async throws -> ClaudeReply {
        let usage = UsageWindows(
            fiveHour: UsageWindow(used: 0.31, resetsAt: .now.addingTimeInterval(7200)), weekly: UsageWindow(used: 0.42, resetsAt: .now.addingTimeInterval(259_200)), at: .now)
        onUsage(usage)
        do { try await Task.sleep(for: delay) } catch { throw ClaudeProblem.stopped }
        let files = ["\(request.step)-\(request.subject).json", "\(request.step).json"].map { folder.appending(path: $0) }
        guard let answer = files.lazy.compactMap({ try? Data(contentsOf: $0) }).first else { throw ClaudeProblem.busy("There is no recorded answer for \(request.step).") }
        return ClaudeReply(answer: answer, cost: 0.1, seconds: 1, usage: usage)
    }
}
