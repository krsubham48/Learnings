import Foundation
import Synchronization

/// One question for Claude, and the shape its answer must have.
public struct ClaudeRequest: Sendable {
    /// What this is for, such as "write" and the lesson's id. Only used in our own log.
    public var step: String
    public var subject: String
    public var model: String
    public var system: String
    public var prompt: String
    /// JSON Schema for the answer.
    public var schema: String
    public var usesWeb: Bool
    /// Stops a run that goes out of control. In dollars at list price, although a subscription isn't billed per run.
    public var costLimit: Double
}

public struct ClaudeReply: Sendable {
    /// JSON that matches the schema.
    public var answer: Data
    public var cost: Double
    public var seconds: Double
    public var usage: UsageWindows?
}

public protocol ClaudeRunning: Sendable {
    /// Throws a `ClaudeProblem`. Cancelling the task stops Claude.
    func run(_ request: ClaudeRequest, onUsage: @escaping @Sendable (UsageWindows) -> Void) async throws -> ClaudeReply
}

/// Runs the installed `claude` in the background, with web access at most and nothing of this Mac.
public struct ClaudeCLI: ClaudeRunning {
    private let executable: URL
    private let workFolder: URL
    private let privateWords: [String]
    private let silenceLimit: Duration

    public init(executable: URL, workFolder: URL, privateWords: [String], silenceLimit: Duration = .seconds(1200)) {
        self.executable = executable
        self.workFolder = workFolder
        self.privateWords = privateWords
        self.silenceLimit = silenceLimit
    }

    public func run(_ request: ClaudeRequest, onUsage: @escaping @Sendable (UsageWindows) -> Void) async throws -> ClaudeReply {
        guard FileManager.default.isExecutableFile(atPath: executable.path) else { throw ClaudeProblem.notInstalled }
        let folder = workFolder.appending(path: "run-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: folder) }
        if request.usesWeb { try PrivacyGuard.install(in: folder, words: privateWords) }

        let program = LineProcess(
            executable: executable, arguments: try arguments(for: request, folder: folder), environment: Self.environment, folder: folder, silenceLimit: silenceLimit)
        let reading = Reading(ClaudeStream(model: request.model))
        let start = ContinuousClock.now
        let end: LineProcess.End
        do {
            end = try await program.run(input: Data(request.prompt.utf8)) { line in
                let (goesOn, usage) = reading.stream.withLock { stream in
                    let before = stream.usage
                    return (stream.read(line), stream.usage == before ? nil : stream.usage)
                }
                if let usage { onUsage(usage) }
                return goesOn
            }
        } catch {
            throw ClaudeProblem.notInstalled
        }
        if Task.isCancelled { throw ClaudeProblem.stopped }

        let (answer, cost, usage) = try reading.stream.withLock { stream throws(ClaudeProblem) in
            let (answer, cost) = try stream.finish(end)
            return (answer, cost, stream.usage)
        }
        let text = String(decoding: answer, as: UTF8.self).lowercased()
        if privateWords.contains(where: { text.contains($0) }) { throw ClaudeProblem.noValidAnswer }
        return ClaudeReply(answer: answer, cost: cost, seconds: (ContinuousClock.now - start) / .seconds(1), usage: usage)
    }

    private final class Reading: Sendable {
        let stream: Mutex<ClaudeStream>
        init(_ stream: sending ClaudeStream) { self.stream = Mutex(stream) }
    }

    private func arguments(for request: ClaudeRequest, folder: URL) throws -> [String] {
        var arguments = [
            "-p", "--output-format", "stream-json", "--verbose", "--restricted", "--strict-mcp-config", "--setting-sources=", "--disable-slash-commands",
            "--permission-mode", "dontAsk", "--no-session-persistence", "--model", request.model, "--system-prompt", request.system,
            "--json-schema", request.schema, "--max-budget-usd", String(request.costLimit),
        ]
        if request.usesWeb {
            let tools = "WebSearch,WebFetch"
            arguments += ["--tools", tools, "--allowedTools", tools, "--settings", try PrivacyGuard.settings(in: folder)]
        } else {
            arguments.append("--tools=")
        }
        return arguments
    }

    /// Nothing from this app's own environment is passed on.
    private static let environment = [
        "HOME": NSHomeDirectory(), "USER": NSUserName(), "PATH": "/usr/bin:/bin",
        // Leaves folder names and system details out of what Claude sees.
        "CLAUDE_CODE_DISABLE_ENVIRONMENT_INFO": "1",
    ]

    // MARK: Finding it, and whose it is

    /// A Mac app doesn't know the terminal's search path, so this looks in the usual places.
    public static func find(
        chosen: URL?, home: URL = .homeDirectory, others: [String] = ["/opt/homebrew/bin/claude", "/usr/local/bin/claude"]
    ) -> URL? {
        ([chosen, home.appending(path: ".local/bin/claude"), home.appending(path: ".claude/local/claude")].compactMap(\.self) + others.map { URL(filePath: $0) })
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    struct Account: Decodable, Equatable, Sendable {
        var loggedIn: Bool
        var email: String?
    }

    /// Who is signed in, or nil when the CLI doesn't say.
    static func account(executable: URL) async -> Account? {
        let program = LineProcess(
            executable: executable, arguments: ["auth", "status"], environment: environment, folder: FileManager.default.temporaryDirectory, silenceLimit: .seconds(20))
        let output = Output()
        _ = try? await program.run(input: Data()) { line in
            output.data.withLock { $0.append(line) }
            return true
        }
        return try? JSONDecoder().decode(Account.self, from: output.data.withLock(\.self))
    }

    /// Words that must never reach the web. Kept in memory, and in a file only the user can read while a run needs it.
    static func privateWords(of account: Account?, userName: String = NSUserName()) -> [String] {
        let email = account?.email?.lowercased()
        // Shorter ones would block ordinary words.
        return [email, email?.split(separator: "@").first.map(String.init), userName.lowercased()].compactMap(\.self).filter { $0.count >= 5 }
    }

    private final class Output: Sendable {
        let data = Mutex(Data())
    }
}

/// Claude as it is on this Mac right now. Looked up before every run, because someone may install it or sign in while the app is open.
public struct InstalledClaude: ClaudeRunning {
    private let workFolder: URL
    private let find: @Sendable () -> URL?

    public init(workFolder: URL = .temporaryDirectory, find: @escaping @Sendable () -> URL?) {
        (self.workFolder, self.find) = (workFolder, find)
    }

    public func run(_ request: ClaudeRequest, onUsage: @escaping @Sendable (UsageWindows) -> Void) async throws -> ClaudeReply {
        guard let program = find() else { throw ClaudeProblem.notInstalled }
        // Without knowing the account, its email could not be kept out of searches.
        guard let account = await ClaudeCLI.account(executable: program) else {
            throw Task.isCancelled ? ClaudeProblem.stopped : .unreadable(version: "unknown", detail: "`claude auth status` does not say who is signed in.")
        }
        guard account.loggedIn else { throw ClaudeProblem.signedOut }
        return try await ClaudeCLI(executable: program, workFolder: workFolder, privateWords: ClaudeCLI.privateWords(of: account)).run(request, onUsage: onUsage)
    }
}
