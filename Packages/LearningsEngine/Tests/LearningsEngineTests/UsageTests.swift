import Foundation
import Testing
@testable import LearningsEngine

@Suite struct UsageTests {
    static let now = Date(timeIntervalSince1970: 1_800_000_000)
    static let soon = now.addingTimeInterval(3600), later = now.addingTimeInterval(86400)

    static func usage(_ fiveHour: Double, _ weekly: Double, soon: Date = soon, later: Date = later) -> UsageWindows {
        UsageWindows(fiveHour: UsageWindow(used: fiveHour, resetsAt: soon), weekly: UsageWindow(used: weekly, resetsAt: later), at: now)
    }

    func decide(_ usage: UsageWindows?) -> UsageDecision { UsageGuard.decide(usage, limits: UsageLimits(), now: Self.now) }

    @Test func pausesAtEitherLimit() {
        #expect(decide(Self.usage(0.79, 0.69)) == .go)
        guard case .wait(Self.soon, let reason) = decide(Self.usage(0.80, 0.69)) else { Issue.record("must wait"); return }
        #expect(reason.contains("5-hour") && reason.contains("80%"))
        guard case .wait(Self.later, let weekly) = decide(Self.usage(0.79, 0.70)) else { Issue.record("must wait"); return }
        #expect(weekly.contains("week") && weekly.contains("70%"))
        guard case .wait(Self.later, _) = decide(Self.usage(0.95, 0.95)) else { Issue.record("the later reset counts"); return }
    }

    @Test func aWindowThatHasResetCountsAsEmpty() {
        #expect(decide(Self.usage(0.99, 0.5, soon: Self.now.addingTimeInterval(-1))) == .go)
    }

    @Test func unknownUsageStillGoes() {
        #expect(decide(nil) == .go)
        #expect(decide(UsageWindows(fiveHour: nil, weekly: nil, at: Self.now)) == .go)
    }

    // MARK: Estimate

    static func record(_ step: String, cost: Double, minute: Double = 0, usage: UsageWindows? = nil) -> RunRecord {
        RunRecord(at: now.addingTimeInterval(minute * 60), step: step, subject: "s", model: "opus", cost: cost, seconds: 600, usage: usage)
    }

    /// Sources 0.2 per module, writing 0.5 and checking 0.3 per lesson. Each shows the allowance at its start.
    static let pilot = [
        record("sources", cost: 0.2, minute: 0, usage: usage(0.10, 0.52)),
        record("write", cost: 0.5, minute: 10, usage: usage(0.14, 0.52)),
        record("check", cost: 0.3, minute: 20, usage: usage(0.24, 0.53)),
        record("usage", cost: 0, minute: 30, usage: usage(0.30, 0.54)),
    ]

    @Test func estimateScalesByLessonsAndModules() throws {
        let estimate = try #require(TopicEstimate.make(pilot: Self.pilot, lessonsLeft: 10, modulesLeft: 5, runsAtOnce: 2))
        // 5 × 0.2 + 10 × 0.8 = 9 times what the pilot cost.
        let windows = try #require(estimate.fiveHourWindows)
        #expect(abs(windows.lowerBound - 9 * 0.19) < 0.001 && abs(windows.upperBound - 9 * 0.21) < 0.001)
        #expect(estimate.lessons == 10)
        #expect(abs(estimate.hours - (5 * 600 + 10 * 1200) / 3600.0 / 2) < 0.001)
    }

    /// Usage moves in whole percents, so 52% to 54% may really be anything from 1 to 3.
    @Test func estimateIsARange() throws {
        let share = try #require(TopicEstimate.make(pilot: Self.pilot, lessonsLeft: 10, modulesLeft: 5, runsAtOnce: 1)?.weeklyShare)
        #expect(abs(share.lowerBound - 0.09) < 0.001 && abs(share.upperBound - 0.27) < 0.001)
    }

    @Test func aResetDuringThePilotGivesNoShare() throws {
        var pilot = Self.pilot
        pilot[3].usage = Self.usage(0.02, 0.54, soon: Self.later)
        let estimate = try #require(TopicEstimate.make(pilot: pilot, lessonsLeft: 10, modulesLeft: 5, runsAtOnce: 1))
        #expect(estimate.fiveHourWindows == nil && estimate.weeklyShare != nil)
    }

    @Test func noPilotNoEstimate() {
        #expect(TopicEstimate.make(pilot: [], lessonsLeft: 10, modulesLeft: 5, runsAtOnce: 1) == nil)
        #expect(TopicEstimate.make(pilot: [Self.record("collect", cost: 1)], lessonsLeft: 10, modulesLeft: 5, runsAtOnce: 1) == nil)
    }

    @Test func repairsCountTowardsTheLesson() throws {
        var pilot = Self.pilot
        pilot[3] = Self.record("write", cost: 0.8, minute: 30, usage: Self.usage(0.30, 0.54))
        pilot.append(Self.record("usage", cost: 0, minute: 40, usage: Self.usage(0.40, 0.55)))
        let estimate = try #require(TopicEstimate.make(pilot: pilot, lessonsLeft: 1, modulesLeft: 0, runsAtOnce: 1))
        // The lesson cost 1.6 of the pilot's 1.8, and the pilot moved the 5-hour window by 30 points.
        #expect(abs(try #require(estimate.fiveHourWindows).upperBound - 1.6 / 1.8 * 0.31) < 0.001)
    }

    @Test func withoutALaterRunTheShareIsUnknown() throws {
        let estimate = try #require(TopicEstimate.make(pilot: Self.pilot.dropLast(), lessonsLeft: 10, modulesLeft: 5, runsAtOnce: 1))
        #expect(estimate.weeklyShare == nil && estimate.fiveHourWindows == nil && estimate.hours > 0)
    }
}
