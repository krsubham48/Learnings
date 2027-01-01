import Foundation

/// Lets only some runs go on at the same time, however many topics are being researched.
public actor ClaudeQueue: ClaudeRunning {
    private let claude: any ClaudeRunning
    private var atOnce: Int
    private var running = 0
    private var waiting: [(id: UUID, go: CheckedContinuation<Bool, Never>)] = []

    public init(_ claude: any ClaudeRunning, atOnce: Int) {
        (self.claude, self.atOnce) = (claude, atOnce)
    }

    public func setLimit(_ limit: Int) {
        atOnce = limit
        startNext()
    }

    public func run(_ request: ClaudeRequest, onUsage: @escaping @Sendable (UsageWindows) -> Void) async throws -> ClaudeReply {
        guard await turn() else { throw ClaudeProblem.stopped }
        defer {
            running -= 1
            startNext()
        }
        return try await claude.run(request, onUsage: onUsage)
    }

    /// False when the task was cancelled while it waited.
    private func turn() async -> Bool {
        if running < atOnce, waiting.isEmpty {
            running += 1
            return true
        }
        let id = UUID()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { go in
                if Task.isCancelled { go.resume(returning: false) } else { waiting.append((id, go)) }
            }
        } onCancel: {
            Task { await self.leave(id) }
        }
    }

    private func leave(_ id: UUID) {
        guard let index = waiting.firstIndex(where: { $0.id == id }) else { return }
        waiting.remove(at: index).go.resume(returning: false)
    }

    private func startNext() {
        while running < atOnce, !waiting.isEmpty {
            running += 1
            waiting.removeFirst().go.resume(returning: true)
        }
    }
}
