import Foundation
import LearningsCore
import Testing
@testable import LearningsEngine

@Suite struct CoverageTests {
    /// Every lesson written, and each one teaches its item.
    func finishedJob() -> ResearchJob {
        var job = ResearchJob(topic: "tea", title: "Tea", focus: "")
        job.phase = .writing
        for lesson in smallSyllabus().lessons {
            job.lessons[lesson.id] = LessonWork(step: .done, taught: lesson.items)
            job.researched.insert(lesson.id)
        }
        return job
    }

    func status(_ job: ResearchJob, _ syllabus: Syllabus = smallSyllabus(), item: String) -> CoverageStatus? {
        Coverage.rows(syllabus, job).first { $0.item.id == item }?.status
    }

    @Test func eachStatus() {
        var job = finishedJob(), syllabus = smallSyllabus()
        #expect(status(job, item: "item-a1") == .covered)
        job.lessons["a2"] = LessonWork(step: .drafted)
        #expect(status(job, item: "item-a2") == .notWrittenYet)
        job.lessons["a2"] = nil
        #expect(status(job, item: "item-a2") == .notWrittenYet)
        job.lessons["b1"] = LessonWork(step: .needsAttention, note: "Two faults")
        #expect(status(job, item: "item-b1") == .missing("Two faults"))
        syllabus.remove(lesson: "b2")
        #expect(status(job, syllabus, item: "item-b2") == .leftOut)
    }

    @Test func rowsNameSourcesAndLessons() throws {
        var job = finishedJob()
        job.lessons = [:]
        let row = try #require(Coverage.rows(goodSyllabus(), job).first)
        #expect(row.item.id == "boil" && row.sources.map(\.id) == ["docs", "book"] && row.lessons.map(\.id) == ["l-boil"])
    }

    @Test func aLessonMeantForAnItemIsNotEnough() {
        var job = finishedJob()
        job.lessons["a1"] = LessonWork(step: .done, taught: [], missing: ["item-a1": "Only mentioned"])
        #expect(status(job, item: "item-a1") == .missing("Only mentioned"))
    }

    // MARK: Closing gaps

    func expect(_ hasWork: Bool, _ job: inout ResearchJob, _ syllabus: inout Syllabus, at place: SourceLocation = #_sourceLocation) {
        let result = job.closeGaps(in: &syllabus)
        #expect(result == hasWork, sourceLocation: place)
    }

    @Test func aMissingItemGoesBackToItsLessonWithNewResearch() throws {
        var job = finishedJob(), syllabus = smallSyllabus()
        job.lessons["a1"] = LessonWork(step: .done, taught: [], missing: ["item-a1": "Only mentioned"])
        expect(true, &job, &syllabus)
        let work = try #require(job.lessons["a1"])
        #expect(work.step == .waiting && work.request?.contains("Only mentioned") == true && work.request?.contains("a1") == true)
        #expect(!job.researched.contains("a1") && job.gapRounds == 1 && syllabus == smallSyllabus())
        #expect(Planner.next(job, syllabus, running: [], slots: 3) == [.sources("a")])
    }

    @Test func aStubbornItemGetsItsOwnLesson() throws {
        var job = finishedJob(), syllabus = smallSyllabus()
        job.gapRounds = 1
        job.lessons["a1"] = LessonWork(step: .done, taught: [], missing: ["item-a1": "Only mentioned"])
        expect(true, &job, &syllabus)
        let lesson = try #require(syllabus.modules[0].lessons.last)
        #expect(syllabus.lessons.count == 5 && lesson.items == ["item-a1"] && lesson.dependsOn == ["a1"] && lesson.id.isSafeID)
        #expect(job.step("a1") == .done && job.step(lesson.id) == .waiting && job.gapRounds == 2)
    }

    @Test func stillMissingAfterTheSecondRoundStaysVisible() {
        var job = finishedJob(), syllabus = smallSyllabus()
        job.gapRounds = 2
        job.lessons["a1"] = LessonWork(step: .done, taught: [], missing: ["item-a1": "No source explains it"])
        expect(false, &job, &syllabus)
        #expect(syllabus == smallSyllabus() && status(job, item: "item-a1") == .missing("No source explains it"))
    }

    @Test func nothingMissingMeansNothingToDo() {
        var job = finishedJob(), syllabus = smallSyllabus()
        expect(false, &job, &syllabus)
        // A lesson that failed is shown as needing attention. Trying it again is the person's choice.
        job.lessons["b1"] = LessonWork(step: .needsAttention, note: "N")
        expect(false, &job, &syllabus)
        syllabus.remove(lesson: "b2")
        expect(false, &job, &syllabus)
    }

    @Test func twoMissingItemsOfOneLessonGoBackTogether() throws {
        var job = finishedJob(), syllabus = smallSyllabus()
        syllabus.items.append(ChecklistItem(id: "more", text: "More", level: .basics, sources: []))
        syllabus.modules[0].lessons[0].items.append("more")
        job.lessons["a1"] = LessonWork(step: .done, taught: [], missing: ["item-a1": "First", "more": "Second"])
        expect(true, &job, &syllabus)
        let request = try #require(job.lessons["a1"]?.request)
        #expect(request.contains("First") && request.contains("Second"))
    }
}
