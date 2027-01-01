import Foundation
import LearningsCore

public enum CoverageStatus: Equatable, Sendable {
    case covered
    case notWrittenYet
    /// Its lesson was taken out of the syllabus by the person.
    case leftOut
    /// And why.
    case missing(String)
}

public struct CoverageRow: Equatable, Identifiable, Sendable {
    public var item: ChecklistItem
    public var sources: [SyllabusSource]
    /// The lessons meant to teach it.
    public var lessons: [PlannedLesson]
    public var status: CoverageStatus

    public var id: String { item.id }
}

/// Shows that nothing was forgotten: every checklist item, where it comes from and which lesson teaches it.
public enum Coverage {
    public static func rows(_ syllabus: Syllabus, _ job: ResearchJob) -> [CoverageRow] {
        syllabus.items.map { item in
            let lessons = syllabus.lessons.filter { $0.items.contains(item.id) }
            return CoverageRow(item: item, sources: syllabus.sources.filter { item.sources.contains($0.id) }, lessons: lessons, status: status(of: item, lessons, job))
        }
    }

    private static func status(of item: ChecklistItem, _ lessons: [PlannedLesson], _ job: ResearchJob) -> CoverageStatus {
        if item.leftOut == true { return .leftOut }
        let work = lessons.map { (step: job.step($0.id), work: job.lessons[$0.id]) }
        if work.contains(where: { $0.step == .done && $0.work?.taught?.contains(item.id) == true }) { return .covered }
        if work.contains(where: { [.waiting, .drafted].contains($0.step) }) { return .notWrittenYet }
        return .missing(work.lazy.compactMap { $0.work?.missing?[item.id] ?? $0.work?.note }.first ?? "No lesson teaches this.")
    }
}

extension ResearchJob {
    static let gapRounds = 2

    /// When every lesson is written, turns what is still missing into work. Returns false when there is nothing left to try.
    public mutating func closeGaps(in syllabus: inout Syllabus) -> Bool {
        guard gapRounds < Self.gapRounds else { return false }
        var hasWork = false
        for row in Coverage.rows(syllabus, self) {
            guard case .missing(let reason) = row.status, let home = row.lessons.first(where: { step($0.id) == .done || (lessons[$0.id]?.request != nil && step($0.id) != .needsAttention) }) else { continue }
            hasWork = true
            if gapRounds == 0 {
                // Its own lesson should teach it, with facts that are looked up again.
                let request = "It doesn't really teach this yet: \(row.item.text). \(reason)"
                lessons[home.id] = LessonWork(step: .waiting, request: [lessons[home.id]?.request, request].compactMap(\.self).joined(separator: "\n"), taught: lessons[home.id]?.taught)
                researched.remove(home.id)
            } else {
                // That didn't work, so there is probably no room for it there.
                guard let module = syllabus.modules.firstIndex(where: { $0.lessons.contains { $0.id == home.id } }) else { continue }
                syllabus.modules[module].lessons.append(PlannedLesson(
                    id: row.item.id.safeID(taken: Set(syllabus.lessons.map(\.id))), title: row.item.text, goal: row.item.text, minutes: 5, dependsOn: [home.id], items: [row.item.id]))
            }
        }
        if hasWork { gapRounds += 1 }
        return hasWork
    }
}
