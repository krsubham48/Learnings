import Foundation
import LearningsEngine

// The words the research screens use, apart from the views so they can be tested.

extension ResearchSnapshot {
    /// Nothing goes on until the person decides.
    var isHeldUp: Bool { needsHelp || [.review, .pilotReview].contains(job.phase) }

    /// There is something for the person to do.
    var isYourTurn: Bool { isHeldUp || (job.phase == .finished && !needsAttention.isEmpty) }

    private var needsHelp: Bool {
        switch waiting {
        case .needsYou, .unmeasured: true
        default: false
        }
    }

    var headline: String {
        if needsHelp { return "Needs your help" }
        if job.isPaused { return "Paused" }
        if case .usage = waiting { return "Waiting for your allowance" }
        if case .retry = waiting { return "Waiting for Claude" }
        return switch job.phase {
        case .collecting: "Finding the best sources"
        case .arranging: "Planning the lessons"
        case .review: "Check the syllabus"
        case .pilot: "Writing the first lesson"
        case .pilotReview: "Judge the first lesson"
        case .writing: "Writing lessons, \(finished) of \(lessonCount)"
        case .finished: needsAttention.isEmpty ? "All \(lessonCount) lessons are ready" : needsAttention.count == 1 ? "1 lesson needs attention" : "\(needsAttention.count) lessons need attention"
        }
    }

    var symbol: String {
        if isYourTurn { return "hand.raised" }
        if job.isPaused { return "pause.circle" }
        if waiting != nil { return "clock" }
        return job.phase == .finished ? "checkmark.circle" : "sparkles"
    }

    var lessonCount: Int { syllabus?.lessons.count ?? 0 }
    var finished: Int { syllabus?.lessons.count { [.done, .needsAttention].contains(job.step($0.id)) } ?? 0 }
    var needsAttention: [PlannedLesson] { syllabus?.lessons.filter { job.step($0.id) == .needsAttention } ?? [] }

    func text(_ task: ResearchTask) -> String {
        func title(_ id: String) -> String { syllabus?.lessons.first { $0.id == id }?.title ?? id }
        return switch task {
        case .collect: "Reading tables of contents and making the checklist"
        case .arrange: "Putting the checklist into lessons"
        case .sources(let id): "Gathering facts for “\(syllabus?.modules.first { $0.id == id }?.title ?? id)”"
        case .write(let id): "Writing “\(title(id))”"
        case .check(let id): "Checking every claim in “\(title(id))”"
        }
    }
}

extension Syllabus {
    var inShort: String {
        func time(_ lessons: [PlannedLesson]) -> String {
            let minutes = lessons.map(\.minutes).reduce(0, +)
            return minutes < 90 ? "\(minutes) minutes" : "about \((Double(minutes) / 60).rounded().formatted()) hours"
        }
        let essential = lessons.filter(\.essential)
        return [
            "\(lessons.count) lessons, \(time(lessons)).",
            essential.isEmpty ? nil : essential.count == 1 ? "The essential one takes \(time(essential))." : "The \(essential.count) essential ones take \(time(essential)).",
            "Together they teach \(items.count { $0.leftOut != true }) things, taken from \(sources.count) sources.",
        ].compactMap(\.self).joined(separator: " ")
    }
}

extension Date {
    /// "at 19:10", or with the day when it isn't today.
    func spoken(now: Date = .now) -> String {
        let time = formatted(date: .omitted, time: .shortened)
        return Calendar.current.isDate(self, inSameDayAs: now) ? "at \(time)" : "on \(formatted(.dateTime.weekday(.wide).day().month())) at \(time)"
    }
}

extension ClosedRange<Double> {
    /// "3", "2 to 3" or "less than 1".
    var words: String {
        let low = Int(lowerBound.rounded()), high = Int((upperBound - 0.001).rounded(.up))
        if high <= 1, upperBound < 0.95 { return "less than 1" }
        return low >= high ? "\(high)" : "\(Swift.max(1, low)) to \(high)"
    }
}

extension TopicEstimate {
    /// What the rest of the topic needs, in sentences.
    func sentences(limits: UsageLimits) -> [String] {
        func percent(_ value: Double) -> String { value.formatted(.percent.precision(.fractionLength(0))) }
        var result: [String] = []
        if let weeklyShare {
            if weeklyShare.upperBound <= limits.weekly {
                result.append("\(percent(weeklyShare.lowerBound)) to \(percent(weeklyShare.upperBound)) of one week's Claude allowance.")
            } else {
                let weeks = weeklyShare.lowerBound / limits.weekly...weeklyShare.upperBound / limits.weekly
                result.append("About \(weeks.words) weeks, if \(percent(limits.weekly)) of each week's Claude allowance may be used.")
            }
        } else {
            result.append("How much of your allowance it needs could not be measured this time.")
        }
        if let fiveHourWindows, fiveHourWindows.upperBound >= 1 { result.append("It fills the 5-hour allowance about \(fiveHourWindows.words) times.") }
        let hours = Int(max(1, hours.rounded()))
        result.append("About \(hours) \(hours == 1 ? "hour" : "hours") of work in the background, without the waiting.")
        return result
    }
}
