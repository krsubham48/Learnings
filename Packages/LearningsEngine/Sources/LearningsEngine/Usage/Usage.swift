import Foundation

/// When to pause, as a share of each window.
public struct UsageLimits: Codable, Equatable, Sendable {
    public var fiveHour = 0.8
    public var weekly = 0.7
    public init() {}
}

public enum UsageDecision: Equatable, Sendable {
    case go
    case wait(until: Date, reason: String)
}

public enum UsageGuard {
    /// Decides whether another run may start. Usage is unknown until the first answer arrives, and then it may.
    public static func decide(_ usage: UsageWindows?, limits: UsageLimits, now: Date) -> UsageDecision {
        let windows = [("the 5-hour allowance", usage?.fiveHour, limits.fiveHour), ("this week's allowance", usage?.weekly, limits.weekly)]
        let over = windows.compactMap { name, window, limit -> (until: Date, reason: String)? in
            // Usage arrives in whole percents, and 0.7 is not exact as a number.
            guard let window, window.resetsAt > now, window.used >= limit - 0.001 else { return nil }
            return (window.resetsAt, "\(window.used.formatted(.percent.precision(.fractionLength(0)))) of \(name) is used.")
        }
        guard let latest = over.max(by: { $0.until < $1.until }) else { return .go }
        return .wait(until: latest.until, reason: latest.reason)
    }
}

/// One Claude run, for the log and the estimate.
public struct RunRecord: Codable, Equatable, Sendable {
    /// When it started.
    public var at: Date
    public var step: String
    public var subject: String
    public var model: String
    public var cost: Double
    public var seconds: Double
    /// The allowance used when it started. The CLI reports it once, with the first words of the answer.
    public var usage: UsageWindows?
}

/// What the rest of a topic will need, judged from its first lesson.
public struct TopicEstimate: Codable, Equatable, Sendable {
    public var lessons: Int
    /// Share of one week's allowance; 1.5 is a week and a half. Nil when it couldn't be measured.
    public var weeklyShare: ClosedRange<Double>?
    public var fiveHourWindows: ClosedRange<Double>?
    /// Hours of work, without the waiting for resets.
    public var hours: Double

    /// `pilot` must end with a run that came after the lesson, because only that one shows what the lesson used.
    public static func make(pilot: [RunRecord], lessonsLeft: Int, modulesLeft: Int, runsAtOnce: Int) -> TopicEstimate? {
        let sources = pilot.filter { $0.step == "sources" }, lesson = pilot.filter { ["write", "check"].contains($0.step) }
        let all = sources + lesson
        let total = all.map(\.cost).reduce(0, +)
        guard !lesson.isEmpty, total > 0 else { return nil }

        func rest(_ value: (RunRecord) -> Double) -> Double {
            sources.map(value).reduce(0, +) * Double(modulesLeft) + lesson.map(value).reduce(0, +) * Double(lessonsLeft)
        }
        let times = rest(\.cost) / total

        func share(_ window: (UsageWindows) -> UsageWindow?) -> ClosedRange<Double>? {
            guard let start = all.map(\.at).min(), let end = lesson.map(\.at).max(),
                  let first = all.first(where: { $0.at == start })?.usage.flatMap(window),
                  let last = pilot.filter({ $0.at > end }).min(by: { $0.at < $1.at })?.usage.flatMap(window),
                  first.resetsAt == last.resetsAt, last.used >= first.used else { return nil }
            // Whole percents: each end can be off by almost one.
            let moved = last.used - first.used
            return max(0, moved - 0.01) * times...(moved + 0.01) * times
        }
        return TopicEstimate(
            lessons: lessonsLeft, weeklyShare: share(\.weekly), fiveHourWindows: share(\.fiveHour),
            hours: rest(\.seconds) / 3600 / Double(max(1, runsAtOnce)))
    }
}
