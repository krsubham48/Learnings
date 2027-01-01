import Foundation
import Synchronization
import Testing
@testable import LearningsEngine

@Suite struct ClaudeCLITests {
    @Test func answerCostAndUsageAreRead() async throws {
        let seen = Mutex<[UsageWindows]>([])
        let reply = try await replay("plain").run(request()) { usage in seen.withLock { $0.append(usage) } }
        let answer = try #require(JSONSerialization.jsonObject(with: reply.answer) as? [String: Any])
        #expect((answer["answer"] as? String)?.contains("read-only") == true)
        #expect(reply.cost == 0.0003155)
        #expect(reply.usage?.fiveHour == UsageWindow(used: 0.29, resetsAt: Date(timeIntervalSince1970: 1_798_810_800)))
        #expect(reply.usage?.weekly == UsageWindow(used: 0.52, resetsAt: Date(timeIntervalSince1970: 1_798_837_200)))
        #expect(seen.withLock(\.count) == 1)
    }

    @Test func webAnswerIsRead() async throws {
        let reply = try await replay("web").run(request(web: true)) { _ in }
        #expect(String(decoding: reply.answer, as: UTF8.self).contains("containerd"))
    }

    @Test(arguments: [
        ("signed-out", ClaudeProblem.signedOut), ("unknown-model", .unknownModel("no-such-model")), ("cost-limit", .tooExpensive),
        ("no-valid-answer", .noValidAnswer), ("limit-reached", .limitReached(until: Date(timeIntervalSince1970: 1_798_810_800))),
    ]) func failuresHavePlainCauses(name: String, problem: ClaudeProblem) async {
        await #expect(throws: problem) { try await replay(name, code: 1).run(request(model: "no-such-model")) { _ in } }
    }

    @Test(arguments: ["overloaded", "stopped-early"]) func worthTryingAgain(name: String) async {
        let problem = await #expect(throws: ClaudeProblem.self) { try await replay(name, code: 1).run(request()) { _ in } }
        guard case .busy(let reason) = problem else { Issue.record("\(String(describing: problem))"); return }
        #expect(!reason.isEmpty)
    }

    @Test(arguments: ["cat > /dev/null; head -1 '%@'; echo 'Something new'", "echo \"error: unknown option '--restricted'\" >&2; exit 1"])
    func garbageMeansTheCLIChanged(body: String) async {
        let fixture = fixture("plain.jsonl").path
        let claude = ClaudeCLI(executable: script(body.replacing("%@", with: fixture)), workFolder: temporaryFolder(), privateWords: [])
        let problem = await #expect(throws: ClaudeProblem.self) { try await claude.run(request()) { _ in } }
        guard case .unreadable(_, let detail) = problem else { Issue.record("\(String(describing: problem))"); return }
        #expect(detail.contains("Something new") || detail.contains("--restricted"))
    }

    /// On a busy Mac the reason for a failure can arrive after the program has ended.
    @Test func aLateErrorIsStillRead() async {
        let claude = ClaudeCLI(
            executable: script("(sleep 0.3; echo \"error: unknown option '--restricted'\" >&2) > /dev/null & exit 1"), workFolder: temporaryFolder(), privateWords: [])
        let problem = await #expect(throws: ClaudeProblem.self) { try await claude.run(request()) { _ in } }
        guard case .unreadable(_, let detail) = problem else { Issue.record("\(String(describing: problem))"); return }
        #expect(detail.contains("--restricted"))
    }

    /// If an update ever gives Claude more than we asked for, the run ends before it can use it.
    @Test func extraToolsEndTheRun() async {
        let line = #"{"type":"system","subtype":"init","tools":["WebSearch","Bash"],"claude_code_version":"9.9.9"}"#
        let claude = ClaudeCLI(executable: script("echo '\(line)'; exec sleep 30"), workFolder: temporaryFolder(), privateWords: [])
        let start = ContinuousClock.now
        let problem = await #expect(throws: ClaudeProblem.self) { try await claude.run(request(web: true)) { _ in } }
        #expect(problem == .extraTools(version: "9.9.9", ["Bash"]) && ContinuousClock.now - start < .seconds(5))
    }

    /// A Claude that was stopped or crashed is not a changed Claude.
    @Test(arguments: [#"printf '{"type":"assistant","mess'"#, "echo 'warning -- this option is slow' >&2"])
    func dyingInTheMiddleIsWorthAnotherTry(end: String) async {
        let line = #"{"type":"system","subtype":"init","tools":["StructuredOutput"],"claude_code_version":"2.1.358"}"#
        let claude = ClaudeCLI(executable: script("cat > /dev/null; echo '\(line)'; \(end); exit 1"), workFolder: temporaryFolder(), privateWords: [])
        let problem = await #expect(throws: ClaudeProblem.self) { try await claude.run(request()) { _ in } }
        guard case .busy = problem else { Issue.record("\(String(describing: problem))"); return }
    }

    @Test func aReportWithoutNumbersKeepsTheLastOnes() {
        var stream = ClaudeStream(model: "opus")
        _ = stream.read(Data(#"{"type":"rate_limit_event","rate_limit_info":{"status":"allowed","unifiedWindows":{"five_hour":{"utilization":0.79,"resetsAt":1893456000}}}}"#.utf8))
        _ = stream.read(Data(#"{"type":"rate_limit_event","rate_limit_info":{"status":"allowed_warning","resetsAt":1893456000}}"#.utf8))
        #expect(stream.usage?.fiveHour?.used == 0.79)
    }

    @Test func cancellingStopsTheProcess() async throws {
        let folder = temporaryFolder()
        let claude = ClaudeCLI(executable: script("echo $$ > '\(folder.path)/pid'; exec sleep 60"), workFolder: temporaryFolder(), privateWords: [])
        let task = Task { try await claude.run(request()) { _ in } }
        let pidFile = folder.appending(path: "pid")
        while (try? String(contentsOf: pidFile, encoding: .utf8))?.hasSuffix("\n") != true { try await Task.sleep(for: .milliseconds(20)) }
        let pid = try #require(pid_t(String(contentsOf: pidFile, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)))
        let start = ContinuousClock.now
        task.cancel()
        await #expect(throws: ClaudeProblem.stopped) { try await task.value }
        #expect(ContinuousClock.now - start < .seconds(2))
        #expect(kill(pid, 0) != 0, "the process must be gone")
    }

    @Test func silenceEndsTheRun() async {
        let claude = ClaudeCLI(executable: script("exec sleep 60"), workFolder: temporaryFolder(), privateWords: [], silenceLimit: .milliseconds(300))
        let problem = await #expect(throws: ClaudeProblem.self) { try await claude.run(request()) { _ in } }
        guard case .busy = problem else { Issue.record("\(String(describing: problem))"); return }
    }

    @Test func largeTextInAndOutDoesNotBlock() async throws {
        let out = temporaryFolder().appending(path: "big.jsonl")
        let big = String(repeating: "x", count: 2_000_000)
        try Data(#"{"type":"result","subtype":"success","is_error":false,"structured_output":{"text":"\#(big)"},"total_cost_usd":0.1}"#.utf8).write(to: out)
        // The program answers before it has read everything, as a real one may.
        let claude = ClaudeCLI(executable: script("cat '\(out.path)'; echo; wc -c > '\(out.path).count'"), workFolder: temporaryFolder(), privateWords: [])
        let reply = try await claude.run(request(prompt: big)) { _ in }
        #expect(reply.answer.count > 2_000_000)
        let count = try String(contentsOf: URL(filePath: out.path + ".count"), encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        #expect(count == "2000000")
    }

    @Test func missingProgramIsNotInstalled() async {
        let claude = ClaudeCLI(executable: URL(filePath: "/nowhere/claude"), workFolder: temporaryFolder(), privateWords: [])
        await #expect(throws: ClaudeProblem.notInstalled) { try await claude.run(request()) { _ in } }
    }

    // MARK: What Claude is allowed to do

    func launch(web: Bool) async throws -> (arguments: [String], environment: Set<String>) {
        let folder = temporaryFolder().path
        let body = "for a in \"$@\"; do printf '%s\\0' \"$a\"; done > '\(folder)/args'; env > '\(folder)/env'; cat > /dev/null; cat '\(fixture("plain.jsonl").path)'"
        _ = try await ClaudeCLI(executable: script(body), workFolder: temporaryFolder(), privateWords: ["someone"]).run(request(web: web)) { _ in }
        let arguments = try Data(contentsOf: URL(filePath: folder + "/args")).split(separator: 0, omittingEmptySubsequences: false).map { String(decoding: $0, as: UTF8.self) }
        let environment = try String(contentsOf: URL(filePath: folder + "/env"), encoding: .utf8).split(separator: "\n").compactMap { $0.split(separator: "=").first.map(String.init) }
        return (arguments, Set(environment).subtracting(["PWD", "SHLVL", "_"]))
    }

    @Test(arguments: [false, true]) func argumentsNeverAllowMoreThanTheWeb(web: Bool) async throws {
        let arguments = try await launch(web: web).arguments
        for flag in ["-p", "--restricted", "--strict-mcp-config", "--setting-sources=", "--disable-slash-commands", "--no-session-persistence"] {
            #expect(arguments.contains(flag), "\(flag)")
        }
        #expect(arguments.contains("--tools=") == !web)
        let tools = zip(arguments, arguments.dropFirst()).filter { ["--tools", "--allowedTools"].contains($0.0) }.map(\.1)
        #expect(tools == (web ? ["WebSearch,WebFetch", "WebSearch,WebFetch"] : []))
        for word in ["Bash", "Read", "Edit", "Write", "bypassPermissions", "--add-dir", "--dangerously-skip-permissions"] {
            #expect(!arguments.contains { $0.contains(word) }, "\(word)")
        }
        #expect(arguments.contains { $0.contains("PreToolUse") } == web)
        #expect(!arguments.contains { $0.contains("someone") }, "private words are never on the command line")
    }

    @Test func environmentIsBare() async throws {
        #expect(try await launch(web: true).environment == ["HOME", "USER", "PATH", "CLAUDE_CODE_DISABLE_ENVIRONMENT_INFO"])
    }

    @Test func nothingIsLeftBehind() async throws {
        let work = temporaryFolder()
        let claude = ClaudeCLI(executable: script("cat > /dev/null; cat '\(fixture("plain.jsonl").path)'"), workFolder: work, privateWords: ["someone"])
        _ = try await claude.run(request(web: true)) { _ in }
        #expect(try FileManager.default.contentsOfDirectory(atPath: work.path) == [])
    }

    @Test func findsTheProgram() throws {
        let home = temporaryFolder()
        #expect(ClaudeCLI.find(chosen: nil, home: home, others: []) == nil)
        let local = home.appending(path: ".local/bin/claude")
        try FileManager.default.createDirectory(at: local.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: script("true"), to: local)
        #expect(ClaudeCLI.find(chosen: nil, home: home, others: [])?.path == local.path)
        let chosen = script("true")
        #expect(ClaudeCLI.find(chosen: chosen, home: home, others: []) == chosen)
        #expect(ClaudeCLI.find(chosen: URL(filePath: "/nowhere/claude"), home: home, others: [])?.path == local.path)
    }

    @Test func privateWordsComeFromTheAccount() async {
        let account = await ClaudeCLI.account(executable: script(#"echo '{"loggedIn":true,"email":"Jo.Example99@example.com"}'"#))
        #expect(ClaudeCLI.privateWords(of: account, userName: "joexample") == ["jo.example99@example.com", "jo.example99", "joexample"])
        #expect(ClaudeCLI.privateWords(of: nil, userName: "jo") == [], "short names would block ordinary words")
    }

    // MARK: The one on this Mac

    /// A program that knows `auth status` and otherwise plays back a run, and notes that it was asked to run.
    func installed(_ status: String) -> (claude: InstalledClaude, ran: URL) {
        let ran = temporaryFolder().appending(path: "ran")
        let program = script("if [ \"$1\" = auth ]; then echo '\(status)'; exit; fi; touch '\(ran.path)'; cat > /dev/null; cat '\(fixture("plain.jsonl").path)'")
        return (InstalledClaude(workFolder: temporaryFolder()) { program }, ran)
    }

    @Test func runsOnlyWhenTheAccountIsKnown() async throws {
        #expect(try await installed(#"{"loggedIn":true,"email":"jo@example.com"}"#).claude.run(request()) { _ in }.cost > 0)
        for (status, problem) in [(#"{"loggedIn":false}"#, ClaudeProblem.signedOut), ("Something new", .unreadable(version: "unknown", detail: "`claude auth status` does not say who is signed in."))] {
            let (claude, ran) = installed(status)
            await #expect(throws: problem) { try await claude.run(request()) { _ in } }
            #expect(!FileManager.default.fileExists(atPath: ran.path))
        }
        await #expect(throws: ClaudeProblem.notInstalled) { try await InstalledClaude { nil }.run(request()) { _ in } }
    }

    @Test func anAnswerWithPrivateWordsIsRefused() async {
        let claude = ClaudeCLI(executable: script("cat > /dev/null; cat '\(fixture("plain.jsonl").path)'"), workFolder: temporaryFolder(), privateWords: ["container image"])
        await #expect(throws: ClaudeProblem.noValidAnswer) { try await claude.run(request()) { _ in } }
    }
}
