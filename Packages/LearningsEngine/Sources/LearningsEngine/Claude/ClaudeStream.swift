import Foundation

public struct UsageWindow: Codable, Equatable, Sendable {
    /// From 0 to 1.
    public var used: Double
    public var resetsAt: Date
}

/// How much of the Claude allowance is used, as the CLI reported it.
public struct UsageWindows: Codable, Equatable, Sendable {
    public var fiveHour: UsageWindow?
    public var weekly: UsageWindow?
    public var at: Date
}

public enum ClaudeProblem: Error, Equatable, Sendable {
    case notInstalled
    case signedOut
    case unknownModel(String)
    case limitReached(until: Date?)
    /// Overloaded, offline or stuck: worth trying again.
    case busy(String)
    case noValidAnswer
    case tooExpensive
    case stopped
    /// The CLI said something we don't understand, most likely because an update changed it.
    case unreadable(version: String, detail: String)
}

/// Reads what `claude --output-format stream-json` prints. Everything that depends on the CLI's format is here.
struct ClaudeStream {
    var model: String
    private(set) var usage: UsageWindows?
    private var version = "unknown"
    private var errorCode: String?
    private var rejectedUntil: Date?
    private var result: [String: Any]?
    private var odd: String?
    private static let allowedTools: Set = ["WebSearch", "WebFetch", "StructuredOutput"]

    init(model: String) {
        self.model = model
    }

    /// Returns false when the run must end now.
    mutating func read(_ line: Data) -> Bool {
        guard let object = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any], let type = object["type"] as? String else {
            odd = odd ?? String(decoding: line.prefix(200), as: UTF8.self)
            return true
        }
        switch type {
        case "system" where object["subtype"] as? String == "init":
            version = object["claude_code_version"] as? String ?? version
            let extra = Set(object["tools"] as? [String] ?? []).subtracting(Self.allowedTools)
            if !extra.isEmpty {
                odd = "Claude was given tools we did not ask for: \(extra.sorted().joined(separator: ", "))"
                return false
            }
        case "rate_limit_event": readUsage(object["rate_limit_info"] as? [String: Any] ?? [:])
        case "assistant": errorCode = object["error"] as? String ?? errorCode
        case "result": result = object
        default: break
        }
        return true
    }

    private mutating func readUsage(_ info: [String: Any]) {
        let windows = info["unifiedWindows"] as? [String: Any] ?? [:]
        func date(_ value: Any?) -> Date? { (value as? Double).map(Date.init(timeIntervalSince1970:)) }
        func window(_ name: String) -> UsageWindow? {
            guard let window = windows[name] as? [String: Any], let used = window["utilization"] as? Double, let resetsAt = date(window["resetsAt"]) else { return nil }
            if window["status"] as? String == "rejected" { rejectedUntil = max(rejectedUntil ?? resetsAt, resetsAt) }
            return UsageWindow(used: used, resetsAt: resetsAt)
        }
        usage = UsageWindows(fiveHour: window("five_hour"), weekly: window("seven_day"), at: .now)
        if info["status"] as? String == "rejected", rejectedUntil == nil { rejectedUntil = date(info["resetsAt"]) }
    }

    /// The answer as JSON and the cost, or what went wrong.
    func finish(_ end: LineProcess.End) throws(ClaudeProblem) -> (answer: Data, cost: Double) {
        guard let result else {
            if let odd { throw .unreadable(version: version, detail: odd) }
            if end.wasSilent { throw .busy("Claude stopped answering.") }
            if end.errors.localizedCaseInsensitiveContains("option") || end.errors.localizedCaseInsensitiveContains("--") {
                throw .unreadable(version: version, detail: String(end.errors.prefix(200)))
            }
            throw .busy("Claude stopped before it was finished.")
        }
        let text = result["result"] as? String ?? (result["errors"] as? [String])?.first ?? "Claude could not answer."
        switch result["subtype"] as? String {
        case "error_max_budget_usd": throw .tooExpensive
        case "error_max_structured_output_retries", "error_max_turns": throw .noValidAnswer
        default: break
        }
        if result["is_error"] as? Bool != false { throw problem(text) }
        guard let answer = result["structured_output"], JSONSerialization.isValidJSONObject(answer),
              let data = try? JSONSerialization.data(withJSONObject: answer, options: [.sortedKeys, .withoutEscapingSlashes]) else { throw .noValidAnswer }
        return (data, result["total_cost_usd"] as? Double ?? 0)
    }

    private func problem(_ text: String) -> ClaudeProblem {
        switch errorCode {
        case "authentication_failed", "oauth_org_not_allowed", "account_on_hold", "billing_error": .signedOut
        case "model_not_found": .unknownModel(model)
        case "rate_limit": rejectedUntil == nil ? .busy(text) : .limitReached(until: rejectedUntil)
        case "max_output_tokens": .noValidAnswer
        case "invalid_request": .unreadable(version: version, detail: text)
        default: .busy(text)
        }
    }
}
