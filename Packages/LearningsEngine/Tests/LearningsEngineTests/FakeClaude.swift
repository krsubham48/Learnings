import Foundation
import Synchronization
@testable import LearningsEngine

/// Answers from a list, in order, and remembers what it was asked.
final class FakeClaude: ClaudeRunning {
    enum Reply: Sendable { case json(String), problem(ClaudeProblem) }
    private let state: Mutex<(replies: [Reply], asked: [ClaudeRequest])>

    init(_ replies: [Reply]) { state = Mutex((replies, [])) }

    var asked: [ClaudeRequest] { state.withLock(\.asked) }

    func run(_ request: ClaudeRequest, onUsage: @escaping @Sendable (UsageWindows) -> Void) async throws -> ClaudeReply {
        let reply: Reply = state.withLock { state in
            state.asked.append(request)
            return state.replies.isEmpty ? .problem(.busy("no more answers")) : state.replies.removeFirst()
        }
        let usage = UsageTests.usage(0.1, 0.2)
        onUsage(usage)
        switch reply {
        case .json(let text): return ClaudeReply(answer: Data(text.utf8), cost: 0.5, seconds: 1, usage: usage)
        case .problem(let problem): throw problem
        }
    }
}

func json(_ value: some Encodable) -> String { String(decoding: try! JSONEncoder().encode(value), as: UTF8.self) }

func steps(_ claude: FakeClaude, in folder: URL = temporaryFolder()) -> Steps {
    Steps(claude: claude, models: Models(), store: JobStore(folder: folder), today: "2027-01-01")
}
