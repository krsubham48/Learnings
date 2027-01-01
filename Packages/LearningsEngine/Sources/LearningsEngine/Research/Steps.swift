import Foundation
import LearningsCore
import Synchronization

public struct Models: Codable, Equatable, Sendable {
    /// Also for the syllabus, the checks and the search for gaps.
    public var writing = "opus"
    public var sources = "sonnet"
    public init() {}
}

/// An answer that still breaks rules after every chance to repair it.
public struct StepProblem: Error, Equatable, Sendable {
    public var issues: [ValidationIssue]
}

private final class FirstUsage: Sendable {
    let value = Mutex<UsageWindows?>(nil)
}

/// The questions we ask Claude. Each one checks the answer, sends faults back and writes the run to the log.
public struct Steps: Sendable {
    var claude: any ClaudeRunning
    var models: Models
    var store: JobStore
    var today: String
    var onUsage: @Sendable (UsageWindows) -> Void
    var images = CommonsImages()
    /// A lesson that shows the standard, when it should not be the hand-written one.
    public var example: String?
    private var now: @Sendable () -> Date

    public init(claude: any ClaudeRunning, models: Models, store: JobStore, today: String, now: @escaping @Sendable () -> Date = { .now }, onUsage: @escaping @Sendable (UsageWindows) -> Void = { _ in }) {
        (self.claude, self.models, self.store, self.today, self.now, self.onUsage) = (claude, models, store, today, now, onUsage)
    }

    /// The first try and two repairs.
    private static let tries = 3

    // MARK: Syllabus

    /// Sources and checklist, without lessons. What was found is kept, so a second call goes on from there.
    public func collect(topic: String, focus: String) async throws -> Syllabus {
        let task = try Prompt.load("collect", ["today": today, "topic": topic, "focus": Self.focus(focus)])
        let how = """
            Fix them. Send back only the sources and items that change or are new, each with the same id as before. For a source, send only the sections that change, with \
            exactly the same titles. Everything you leave out is kept as it is. Search again only where a fault needs it.
            """
        let (syllabus, faults) = try await repairing(try store.load(Syllabus.self, "collected"), issues: { $0.issues() }) { previous, faults in
            let prompt = try previous.map { try Self.repair(task, previous: CollectedText($0), faults, how: how) } ?? task
            let answer: CollectAnswer = try await ask("collect", about: topic, models.writing, .collect, prompt, usesWeb: true, costLimit: 6)
            var syllabus = previous ?? Syllabus(title: "", summary: "", sources: [], items: [], modules: [])
            syllabus.merge(answer)
            try store.save(syllabus, as: "collected")
            return syllabus
        }
        guard faults.isEmpty else { throw StepProblem(issues: faults) }
        return syllabus
    }

    /// Puts the checklist into lessons.
    public func arrange(_ syllabus: Syllabus, focus: String = "") async throws -> Syllabus {
        let items = syllabus.items.map { "\($0.id) | \($0.level.rawValue) | \($0.text)" }.joined(separator: "\n")
        let task = try Prompt.load("arrange", [
            "topic": syllabus.title, "focus": Self.focus(focus), "items": items,
            "count": String(syllabus.items.count), "fewest": String(max(4, syllabus.items.count * 2 / 9)), "most": String(max(6, syllabus.items.count / 3)),
        ])
        let (arranged, faults) = try await repairing(nil as Syllabus?, issues: { $0.issues() }) { previous, faults in
            let prompt = try previous.map { try Self.repair(task, previous: ["modules": $0.modules], faults, how: Self.wholeAnswer) } ?? task
            let answer: ArrangeAnswer = try await ask("arrange", about: syllabus.title, models.writing, .arrange, prompt, usesWeb: false, costLimit: 4)
            var result = syllabus
            result.modules = LevelID.allCases.flatMap { level in answer.modules.filter { $0.level == level } }
            return result
        }
        guard faults.isEmpty, !arranged.modules.isEmpty else { throw StepProblem(issues: faults) }
        return arranged
    }

    static func focus(_ text: String) -> String { text.isBlank ? "" : "\n\nThe learner asks for special attention to: \(text)\nThat part goes deeper. The rest stays complete." }

    /// What Claude needs to see again of its own answer.
    private struct CollectedText: Encodable {
        var sources: [SyllabusSource]
        var items: [ChecklistItem]
        init(_ syllabus: Syllabus) { (sources, items) = (syllabus.sources, syllabus.items) }
    }

    // MARK: Usage

    static let usageStep = "usage"

    /// The smallest possible question. Shows whether Claude can be reached, and how much of the allowance is used if the CLI tells.
    func readUsage() async throws -> UsageWindows? {
        let request = ClaudeRequest(
            step: Self.usageStep, subject: "", model: "haiku", system: "Answer at once.", prompt: "Say that it is ok.",
            schema: #"{"type":"object","additionalProperties":false,"required":["ok"],"properties":{"ok":{"type":"boolean"}}}"#, usesWeb: false, costLimit: 0.05)
        let seen = FirstUsage()
        do {
            _ = try await run(request, seen)
        } catch ClaudeProblem.noValidAnswer, ClaudeProblem.tooExpensive {
            // A bad answer is still an answer.
        }
        return seen.value.withLock(\.self)
    }

    // MARK: Asking

    static let wholeAnswer = "Fix them and send the whole answer again. Change nothing that doesn't need it."

    static func repair(_ task: String, previous: some Encodable, _ faults: [ValidationIssue], how: String) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes, .sortedKeys]
        var list = faults.prefix(60).map { "- \($0.path): \($0.message)" }
        if faults.count > list.count { list.append("- and \(faults.count - list.count) more of the same kinds") }
        return try Prompt.load("repair", [
            "task": task, "previous": String(decoding: encoder.encode(previous), as: UTF8.self), "faults": list.joined(separator: "\n"), "how": how,
        ])
    }

    /// Runs until the result has no faults, at most three times. Returns the last result and what is still wrong with it.
    /// `reported` is a problem with the start value that no rule can find.
    func repairing<Value>(
        _ start: Value?, reported: [ValidationIssue] = [], issues: (Value) -> [ValidationIssue], run: (Value?, [ValidationIssue]) async throws -> Value
    ) async throws -> (Value, [ValidationIssue]) {
        var value = start, faults = reported + (start.map(issues) ?? [])
        if let value, faults.isEmpty { return (value, []) }
        for _ in 1...Self.tries {
            do {
                let next = try await run(value, faults)
                (value, faults) = (next, issues(next))
                if faults.isEmpty { return (next, []) }
            } catch ClaudeProblem.noValidAnswer {
                continue
            }
        }
        guard let value else { throw ClaudeProblem.noValidAnswer }
        return (value, faults)
    }

    func ask<Answer: Decodable>(
        _ step: String, about subject: String, _ model: String, _ format: AnswerFormat, _ prompt: String, usesWeb: Bool, costLimit: Double
    ) async throws -> Answer {
        let data = try await askForData(step, about: subject, model, format, prompt, usesWeb: usesWeb, costLimit: costLimit)
        do { return try JSONDecoder().decode(Answer.self, from: data) } catch { throw ClaudeProblem.noValidAnswer }
    }

    func askForData(
        _ step: String, about subject: String, _ model: String, _ format: AnswerFormat, _ prompt: String, usesWeb: Bool, costLimit: Double
    ) async throws -> Data {
        let request = ClaudeRequest(
            step: step, subject: subject, model: model, system: try Prompt.load("system"), prompt: prompt, schema: try format.schema, usesWeb: usesWeb, costLimit: costLimit)
        return try await run(request)
    }

    private func run(_ request: ClaudeRequest, _ first: FirstUsage = FirstUsage()) async throws -> Data {
        let start = now()
        let reply = try await claude.run(request) { usage in
            first.value.withLock { $0 = $0 ?? usage }
            onUsage(usage)
        }
        try store.append(RunRecord(at: start, step: request.step, subject: request.subject, model: request.model, cost: reply.cost, seconds: reply.seconds, usage: first.value.withLock(\.self)))
        return reply.answer
    }
}
