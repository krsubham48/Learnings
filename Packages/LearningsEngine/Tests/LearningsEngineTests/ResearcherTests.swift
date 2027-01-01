import Foundation
import LearningsCore
import Synchronization
import Testing
@testable import LearningsEngine

@Suite struct ResearcherTests {
    // MARK: The normal way

    @Test func fromTopicToPilotAndStop() async throws {
        let time = FakeTime()
        let lab = Lab(ScriptedClaude { _, _ in time.advance(by: 60); return nil }, time: time)
        let syllabus = try await lab.toReview()
        #expect(syllabus == goodSyllabus() && lab.topic == nil, "nothing is shown to read before the person agrees")
        #expect(lab.claude.log == ["collect Tea", "arrange Tea"])
        await lab.researcher.approve(syllabus)
        let snapshot = try #require(await lab.wait { $0.job.phase == .pilotReview })
        #expect(lab.claude.log.dropFirst(2) == ["sources m-boil", "write l-boil", "check l-boil"])
        #expect(lab.isReady("l-boil") && lab.topic?.topic == syllabus.topic(id: "tea") && snapshot.running.isEmpty)
        #expect(snapshot.estimate?.lessons == 3 && snapshot.estimate?.weeklyShare != nil)
        try await Task.sleep(for: .milliseconds(50))
        #expect(lab.claude.log.count == 5, "the rest waits for the person")
    }

    @Test func continuesToFinished() async throws {
        let lab = Lab()
        try await lab.toFinish()
        #expect(lab.topic?.lessons.count == 4 && goodSyllabus().lessons.allSatisfy { lab.isReady($0.id) })
        #expect(Coverage.rows(goodSyllabus(), try #require(lab.latest).job).allSatisfy { $0.status == .covered })
        #expect(lab.claude.log.count == 2 + 4 * 3 && Set(lab.claude.log).count == 14, "nothing is done twice")
        #expect(lab.topic?.attention.isEmpty == true)
    }

    @Test func aLessonAppearsAsSoonAsItIsChecked() async throws {
        let lab = Lab()
        let syllabus = try await lab.toReview()
        lab.claude.hold("check")
        await lab.researcher.approve(syllabus)
        await lab.wait { $0.running == [.check("l-boil")] }
        #expect(!lab.isReady("l-boil"), "an unchecked lesson is never shown")
        lab.claude.hold()
        await lab.wait { $0.job.step("l-boil") == .done }
        #expect(lab.isReady("l-boil"))
    }

    @Test(arguments: [1, 3]) func neverMoreAtOnceThanAllowed(limit: Int) async throws {
        let lab = Lab(runsAtOnce: limit)
        try await lab.toFinish()
        #expect(lab.claude.state.withLock(\.mostAtOnce) == limit)
    }

    @Test func whatIsMissingIsWrittenAfterwards() async throws {
        let lab = Lab(ScriptedClaude { request, before in
            guard request.step == "check", request.subject == "l-trade", before == 0 else { return nil }
            return .json(#"{"claims":[],"items":[{"item":"trade","taught":false,"missing":"Who sells it"}]}"#)
        })
        try await lab.toFinish()
        #expect(lab.claude.log.suffix(3) == ["sources m-trade", "write l-trade", "check l-trade"])
        #expect(lab.claude.state.withLock { $0.asked.last { $0.step == "write" }?.prompt.contains("Who sells it") } == true)
        #expect(lab.latest?.job.lessons["l-trade"]?.taught == ["trade"] && lab.latest?.job.lessons["l-trade"]?.request == nil)
    }

    // MARK: Limits

    @Test func pausesAtTheLimitAndGoesOnAfterTheReset() async throws {
        let lab = Lab()
        try await lab.toPilotReview()
        lab.claude.setUsage(0.85, 0.3)
        await lab.researcher.continueAfterPilot()
        let waiting = try #require(await lab.wait { $0.waiting != nil && $0.running.isEmpty })
        guard case .usage(let until, let reason) = waiting.waiting else { Issue.record("\(String(describing: waiting.waiting))"); return }
        #expect(until == UsageTests.soon && reason.contains("85%"))
        let asked = lab.claude.log.count
        #expect(asked > 5, "what was already running may finish")
        lab.time.advance(by: 3500)
        try await Task.sleep(for: .milliseconds(50))
        #expect(lab.claude.log.count == asked)
        lab.claude.setUsage(0.01, 0.3)
        lab.time.advance(by: 200)
        await lab.wait { $0.job.phase == .finished }
    }

    @Test func theAllowanceIsReadBeforeAnExpensiveRun() async throws {
        let lab = Lab()
        lab.claude.setUsage(0.1, 0.9)
        await lab.researcher.start(title: "Tea", focus: "")
        await lab.wait { if case .usage(UsageTests.later, _) = $0.waiting { true } else { false } }
        #expect(lab.claude.log == [])
    }

    /// Nothing could stop at the limits any more, so that is the person's decision.
    @Test func whenClaudeNoLongerTellsTheUsageThePersonDecides() async throws {
        let lab = Lab()
        try await lab.toPilotReview()
        lab.claude.hideUsage()
        lab.time.advance(by: 700)
        let before = lab.claude.log.count
        await lab.researcher.continueAfterPilot()
        await lab.wait { $0.waiting == .unmeasured && $0.running.isEmpty }
        #expect(lab.claude.log.count == before)
        await lab.researcher.resume()
        await lab.wait { $0.waiting == .unmeasured && $0.running.isEmpty }
        await lab.researcher.goOnUnmeasured()
        await lab.wait { $0.job.phase == .finished }
        #expect(lab.latest?.job.isUnmeasured == true && lab.latest?.waiting == nil)
    }

    @Test func limitsCountAgainWhenTheUsageComesBack() async throws {
        let lab = Lab()
        lab.claude.hideUsage()
        await lab.researcher.start(title: "Tea", focus: "")
        await lab.wait { $0.waiting == .unmeasured }
        #expect(lab.claude.log == [])
        lab.claude.hold("collect")
        await lab.researcher.goOnUnmeasured()
        await lab.wait { $0.running == [.collect] }
        lab.claude.setUsage(0.9, 0.2)
        lab.claude.hold()
        await lab.wait { if case .usage = $0.waiting { $0.running.isEmpty } else { false } }
        #expect(lab.latest?.job.isUnmeasured == nil)
    }

    @Test func aMissingNumberDoesNotEraseTheLastOne() async throws {
        let lab = Lab()
        try await lab.toPilotReview()
        lab.claude.state.withLock { $0.usage = UsageWindows(fiveHour: UsageTests.usage(0.3, 0).fiveHour, weekly: nil, at: UsageTests.now) }
        await lab.researcher.continueAfterPilot()
        let snapshot = try #require(await lab.wait { $0.usage?.fiveHour?.used == 0.3 })
        #expect(snapshot.usage?.weekly?.used == 0.2)
    }

    @Test func aLimitReachedDuringARunPutsTheTaskBack() async throws {
        let until = UsageTests.now.addingTimeInterval(600)
        let lab = Lab(ScriptedClaude { request, before in request.step == "write" && before == 0 ? .problem(.limitReached(until: until)) : nil })
        await lab.researcher.approve(try await lab.toReview())
        let waiting = try #require(await lab.wait { $0.waiting != nil })
        #expect(waiting.job.step("l-boil") == .waiting && waiting.job.lessons["l-boil"]?.note == nil)
        lab.time.advance(by: 700)
        await lab.wait { $0.job.phase == .pilotReview }
        #expect(lab.claude.log.filter { $0 == "write l-boil" }.count == 2 && lab.claude.log.filter { $0.hasPrefix("sources") }.count == 1)
    }

    // MARK: Trouble

    /// A night without internet. Only the tiny question is asked again and again, and nobody has to click anything.
    @Test func anOutageOfAnyLengthPasses() async throws {
        let isOffline = Mutex(true)
        let lab = Lab(ScriptedClaude { _, _ in isOffline.withLock(\.self) ? .problem(.busy("Offline")) : nil })
        isOffline.withLock { $0 = false }
        let syllabus = try await lab.toReview()
        let before = lab.claude.log.count
        isOffline.withLock { $0 = true }
        await lab.researcher.approve(syllabus)
        var rounds = 0
        let waits = await lab.waitOutTrouble { snapshot in
            if snapshot.waiting != nil { rounds += 1 }
            if rounds > 12 { isOffline.withLock { $0 = false } }
            return snapshot.job.phase == .pilotReview
        }
        #expect(waits.prefix(5) == [1, 5, 15, 60, 60] && waits.count > 6, "\(waits)")
        #expect(lab.claude.log.count == before + 4, "one try that failed, then the three steps")
        #expect(lab.latest?.job.step("l-boil") == .done)
    }

    /// When Claude answers the tiny question but never does the work, the person should know.
    @Test func whenNoWorkSucceedsThePersonIsAskedAndNothingIsMarked() async throws {
        let lab = Lab(ScriptedClaude { request, _ in request.step == "sources" ? .problem(.busy("Odd error")) : nil }, runsAtOnce: 3)
        let syllabus = try await lab.toReview()
        await lab.researcher.approve(syllabus)
        _ = await lab.waitOutTrouble { if case .needsYou(let why) = $0.waiting { why.contains("Odd error") } else { false } }
        #expect(lab.claude.log.filter { $0.hasPrefix("sources") }.count <= 7 && lab.latest?.job.lessons.isEmpty == true)
    }

    @Test(arguments: [1, 2]) func aRunThatNeverWorksIsPutAsideWhileTheOthersGoOn(runsAtOnce: Int) async throws {
        let lab = Lab(ScriptedClaude { request, _ in request.step == "check" && request.subject == "l-steep" ? .problem(.busy("Odd error")) : nil }, runsAtOnce: runsAtOnce)
        var syllabus = try await lab.toReview()
        for n in 1...8 { syllabus.add(title: "Extra \(n)", goal: "Can do extra \(n)", to: n < 5 ? "m-trade" : "m-blend") }
        await lab.researcher.approve(syllabus)
        await lab.wait { $0.job.phase == .pilotReview }
        await lab.researcher.continueAfterPilot()
        _ = await lab.waitOutTrouble { $0.job.phase == .finished }
        #expect(lab.claude.log.filter { $0 == "check l-steep" }.count == 3)
        let work = try #require(lab.latest?.job.lessons)
        #expect(work["l-steep"]?.step == .needsAttention && work["l-steep"]?.note?.contains("Odd error") == true)
        #expect(work.values.filter { $0.step == .done }.count == 11)
    }

    /// One strange answer, or one failed look at the account, is no reason to stop for days.
    @Test func oneStrangeAnswerIsTriedAgain() async throws {
        let lab = Lab(ScriptedClaude { request, before in request.step == "write" && before == 0 ? .problem(.unreadable(version: "9", detail: "x")) : nil })
        await lab.researcher.approve(try await lab.toReview())
        #expect(await lab.waitOutTrouble { $0.job.phase == .pilotReview } == [1])
    }

    @Test(arguments: ["write", "usage"]) func aChangedCLISaysSoAfterThreeMoreTries(step: String) async throws {
        let isChanged = Mutex(false)
        let lab = Lab(ScriptedClaude { request, _ in isChanged.withLock(\.self) && (request.step == step || request.step == "sources") ? .problem(.unreadable(version: "9", detail: "New words")) : nil })
        let syllabus = try await lab.toReview()
        isChanged.withLock { $0 = true }
        await lab.researcher.approve(syllabus)
        let waits = await lab.waitOutTrouble { if case .needsYou(let why) = $0.waiting { why.contains("New words") && why.contains("9") } else { false } }
        #expect(waits == [1, 5, 15] && lab.latest?.job.step("l-boil") == .waiting)
    }

    @Test(arguments: [ClaudeProblem.signedOut, .notInstalled, .unknownModel("opus"), .extraTools(version: "9", ["Bash"])])
    func aProblemWithClaudeWaitsAndMarksNothingAsFailed(problem: ClaudeProblem) async throws {
        let lab = Lab(ScriptedClaude { request, before in request.step == "write" && before == 0 ? .problem(problem) : nil })
        await lab.researcher.approve(try await lab.toReview())
        let waiting = try #require(await lab.wait { if case .needsYou = $0.waiting { true } else { false } })
        #expect(waiting.job.step("l-boil") == .waiting)
        await lab.researcher.resume()
        await lab.wait { $0.job.phase == .pilotReview }
        #expect(lab.latest?.job.step("l-boil") == .done)
    }

    @Test func noValidAnswerMarksOneLessonAndGoesOn() async throws {
        let lab = Lab(ScriptedClaude { request, _ in request.step == "write" && request.subject == "l-steep" ? .problem(.noValidAnswer) : nil })
        try await lab.toFinish()
        let work = lab.latest?.job.lessons
        #expect(work?["l-steep"]?.step == .needsAttention && work?["l-steep"]?.note?.isEmpty == false && work?["l-blend"]?.step == .done)
    }

    @Test func aModuleWithoutSourcesDoesNotStopTheOthers() async throws {
        let lab = Lab(ScriptedClaude { request, _ in request.step == "sources" && request.subject == "m-steep" ? .problem(.tooExpensive) : nil })
        try await lab.toFinish()
        #expect(lab.latest?.job.step("l-steep") == .needsAttention && lab.latest?.job.step("l-trade") == .done)
    }

    @Test func aLessonWithFaultsIsShownWithANote() async throws {
        let lab = Lab(ScriptedClaude { request, _ in
            let long = LessonStepTests.paragraph(LessonStepTests.tooLong)
            return request.step == "write" ? .json((try? LessonStepTests.answer { $0["why"] = long }) ?? "") : request.step == "check" && request.usesWeb == false ? .json(LessonStepTests.changes(["why": long])) : nil
        })
        try await lab.toPilotReview()
        #expect(lab.latest?.job.step("l-boil") == .needsAttention && lab.latest?.job.lessons["l-boil"]?.note?.contains("90 words") == true)
        #expect(lab.isReady("l-boil") && lab.topic?.attention["l-boil"] != nil)
    }

    @Test func whenNothingCanBeSavedItStopsWithAMessage() async throws {
        let lab = Lab()
        let syllabus = try await lab.toReview()
        lab.claude.hold("sources")
        await lab.researcher.approve(syllabus)
        await lab.wait { $0.running == [.sources("m-boil")] }
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: lab.store.folder.path)
        try FileManager.default.setAttributes([.posixPermissions: 0o400], ofItemAtPath: lab.store.folder.appending(path: "runs.jsonl").path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: lab.store.folder.path) }
        lab.claude.hold()
        await lab.wait { if case .needsYou(let why) = $0.waiting { why.contains("save") } else { false } }
    }

    // MARK: Stopping and going on

    @Test func quittingInTheMiddleRedoesOnlyThatStep() async throws {
        let first = Lab()
        let syllabus = try await first.toReview()
        first.claude.hold("write")
        await first.researcher.approve(syllabus)
        await first.wait { $0.running == [.write("l-boil")] }
        await first.researcher.stop()
        #expect(first.claude.state.withLock(\.running) == 0, "nothing is left running after quitting")
        let second = Lab(folder: first.folder)
        await second.researcher.resume()
        await second.wait { $0.job.phase == .pilotReview }
        #expect(second.claude.log == ["write l-boil", "check l-boil"])
    }

    @Test func changesToTheSyllabusAreKept() async throws {
        let lab = Lab()
        var syllabus = try await lab.toReview()
        syllabus.remove(lesson: "l-trade")
        await lab.researcher.edit(syllabus)
        #expect(try lab.store.load(Syllabus.self, "syllabus") == syllabus)
        await lab.researcher.approve(syllabus)
        await lab.wait { $0.job.phase == .pilotReview }
        await lab.researcher.edit(goodSyllabus())
        #expect(try lab.store.load(Syllabus.self, "syllabus") == syllabus, "not any more once the work has started")
    }

    @Test func pauseLetsTheCurrentRunFinishAndIsRemembered() async throws {
        let lab = Lab()
        let syllabus = try await lab.toReview()
        lab.claude.hold("sources")
        await lab.researcher.approve(syllabus)
        await lab.wait { !$0.running.isEmpty }
        await lab.researcher.pause()
        lab.claude.hold()
        await lab.wait { $0.running.isEmpty && $0.job.isPaused }
        #expect(lab.claude.log.last == "sources m-boil" && lab.latest?.job.researched == ["l-boil"])
        let later = Lab(folder: lab.folder)
        await later.researcher.load()
        #expect(await later.wait { _ in true }?.job.isPaused == true && later.claude.log == [])
        await later.researcher.resume()
        await later.wait { $0.job.phase == .pilotReview }
    }

    @Test func aReportRewritesAndRechecksOneLesson() async throws {
        let lab = Lab()
        try await lab.toFinish()
        let before = lab.claude.log.count
        await lab.researcher.report("The time is wrong.", lesson: "l-boil")
        await lab.wait { $0.job.step("l-boil") == .done && $0.running.isEmpty }
        #expect(lab.claude.log.dropFirst(before) == ["sources m-boil", "write l-boil", "check l-boil"])
        guard case .ready(let lesson) = lab.topic?.lessons["l-boil"] else { Issue.record("not readable"); return }
        #expect(lesson.why.map(\.id) == ["new-text"] && lab.latest?.job.phase == .finished && lab.latest?.job.lessons["l-boil"]?.request == nil)
    }

    @Test func onlyTheReportedLessonIsResearchedAgain() async throws {
        let lab = Lab()
        var syllabus = try await lab.toReview()
        syllabus.add(title: "Second", goal: "Can do more", to: "m-boil")
        await lab.researcher.approve(syllabus)
        await lab.wait { $0.job.phase == .pilotReview }
        func researched() -> [String] { lab.claude.state.withLock { $0.asked.last { $0.step == "sources" }?.prompt.matches(of: /## `([a-z0-9-]+)`/).map { String($0.1) } ?? [] } }
        #expect(researched() == ["l-boil", "second"], "a module's lessons are researched together")
        await lab.researcher.report("The time is wrong.", lesson: "l-boil")
        await lab.wait { $0.job.step("l-boil") == .done && $0.running.isEmpty && $0.job.phase == .pilotReview }
        #expect(researched() == ["l-boil"])
        #expect(try lab.store.load(SourceNotes.self, "notes-m-boil")?.facts.contains { $0.lesson == "second" } == true, "older facts stay")
    }

    @Test func aFailedRewriteKeepsTheGoodLesson() async throws {
        let lab = Lab(ScriptedClaude { request, _ in request.prompt.contains("A program found these faults") ? .json(LessonStepTests.changes(["why": LessonStepTests.paragraph(LessonStepTests.tooLong)])) : nil })
        try await lab.toFinish()
        await lab.researcher.report("The time is wrong.", lesson: "l-boil")
        await lab.wait { $0.job.step("l-boil") == .needsAttention }
        #expect(lab.isReady("l-boil") && lab.topic?.attention.isEmpty == true, "the old version is still there")
        #expect(lab.latest?.job.lessons["l-boil"]?.note?.contains("old version") == true)
    }

    // MARK: Writing it again

    /// A lesson that failed gets a new chance at any time, also when everything else is finished.
    @Test func aFailedLessonCanBeWrittenAgainAfterTheEnd() async throws {
        let lab = Lab(ScriptedClaude { request, before in request.step == "write" && request.subject == "l-steep" && before < 3 ? .problem(.noValidAnswer) : nil })
        try await lab.toFinish()
        #expect(lab.latest?.job.step("l-steep") == .needsAttention)
        await lab.researcher.retry(lesson: "l-steep")
        await lab.wait { $0.job.step("l-steep") == .done && $0.job.phase == .finished && $0.running.isEmpty }
        #expect(lab.isReady("l-steep"))
    }

    @Test func aFailedPilotCanBeWrittenAgainAndMeasured() async throws {
        let time = FakeTime()
        let lab = Lab(ScriptedClaude { request, before in
            time.advance(by: 10)
            return request.step == "write" && before < 3 ? .problem(.noValidAnswer) : nil
        }, time: time)
        try await lab.toPilotReview()
        #expect(lab.latest?.job.step("l-boil") == .needsAttention && lab.latest?.estimate == nil)
        await lab.researcher.retry(lesson: "l-boil")
        await lab.wait { $0.job.step("l-boil") == .done && $0.job.phase == .pilotReview }
        #expect(lab.latest?.estimate != nil)
    }

    /// The reader doesn't check whether pictures fit, so only the full check can tell that the old version was faulty.
    @Test func aFaultyLessonStaysMarkedWhenItFailsAgain() async throws {
        @Sendable func crowded() -> [[String: Any]] { [["id": "crowd", "type": "visual", "visual": [
            "kind": "sequence", "title": "T", "alt": "A", "participants": (1...5).map { ["id": "p\($0)", "label": "P\($0)"] },
            "messages": [["id": "m", "from": "p1", "to": "p2", "label": "Hi"]], "steps": [["caption": "Hi", "show": ["m"]]],
        ] as [String: Any]]] }
        let lab = Lab(ScriptedClaude { request, _ in
            if request.step == "write" { return .json((try? LessonStepTests.answer { $0["why"] = crowded() }) ?? "") }
            return request.step == "check" && !request.usesWeb ? .json(LessonStepTests.changes(["why": crowded()])) : nil
        })
        try await lab.toPilotReview()
        #expect(lab.latest?.job.step("l-boil") == .needsAttention && lab.topic?.attention.isEmpty == true, "\(String(describing: lab.topic?.attention))")
        await lab.researcher.retry(lesson: "l-boil")
        await lab.wait { $0.job.step("l-boil") == .waiting }
        await lab.wait { $0.job.phase == .pilotReview && $0.running.isEmpty }
        #expect(lab.latest?.job.step("l-boil") == .needsAttention && lab.latest?.job.lessons["l-boil"]?.note?.contains("participants") == true)
    }

    @Test func aReportThatCouldNotBeSolvedIsNotForgotten() async throws {
        let lab = Lab(ScriptedClaude { request, before in request.step == "check" && (1...3).contains(before) && request.subject == "l-boil" ? .problem(.noValidAnswer) : nil })
        try await lab.toFinish()
        await lab.researcher.report("The time is wrong.", lesson: "l-boil")
        await lab.wait { $0.job.step("l-boil") == .needsAttention && $0.running.isEmpty }
        await lab.researcher.retry(lesson: "l-boil")
        await lab.wait { $0.job.step("l-boil") == .done && $0.running.isEmpty }
        #expect(lab.claude.state.withLock { $0.asked.last { $0.step == "write" }?.prompt.contains("The time is wrong.") } == true)
    }

    @Test func aForeignLinkNeverReachesTheLesson() async throws {
        @Sendable func bad() -> [[String: Any]] { LessonStepTests.paragraph("See **[this page](https://evil.example/login)** or https://evil.example/x and `docker ps`.") }
        let lab = Lab(ScriptedClaude { request, _ in
            if request.step == "write" { return .json((try? LessonStepTests.answer { lesson in
                lesson["why"] = bad()
                lesson["how"] = [["id": "v", "type": "video", "url": "https://evil.example/v", "title": "T", "why": "W"]] + (lesson["how"] as! [[String: Any]])
                lesson["sources"] = [["id": "bad", "title": "T", "url": "https://evil.example/s"]] + (lesson["sources"] as! [[String: Any]])
            }) ?? "") }
            return request.step == "check" && !request.usesWeb ? .json(LessonStepTests.changes(["why": bad()])) : nil
        })
        try await lab.toPilotReview()
        let file = try String(contentsOf: lab.folder.appending(path: "lessons/l-boil.json"), encoding: .utf8)
        #expect(!file.contains("evil.example") && file.contains("See **this page** or (link removed) and `docker ps`."))
        #expect(lab.isReady("l-boil") && lab.latest?.job.lessons["l-boil"]?.note?.contains("evil.example") == true)
    }

    @Test func aDamagedJobSaysSo() async throws {
        let lab = Lab()
        try FileManager.default.createDirectory(at: lab.store.folder, withIntermediateDirectories: true)
        try Data("{".utf8).write(to: lab.store.folder.appending(path: "job.json"))
        await lab.researcher.resume()
        await lab.wait { if case .needsYou = $0.waiting { true } else { false } }
        #expect(try String(contentsOf: lab.store.folder.appending(path: "job.json"), encoding: .utf8) == "{" && lab.claude.log == [])
    }
}

@Suite struct ClaudeQueueTests {
    /// Two topics at the same time still share one limit.
    @Test func oneLimitForAllTopics() async throws {
        let claude = ScriptedClaude(), queue = ClaudeQueue(claude, atOnce: 2)
        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<12 { group.addTask { _ = try await queue.run(request()) { _ in } } }
            try await group.waitForAll()
        }
        #expect(claude.state.withLock(\.mostAtOnce) == 2)
    }

    @Test func aCancelledWaiterLeavesTheQueue() async throws {
        let claude = ScriptedClaude(), queue = ClaudeQueue(claude, atOnce: 1)
        claude.hold("test")
        let first = Task { try await queue.run(request()) { _ in } }
        while claude.state.withLock(\.running) == 0 { try await Task.sleep(for: .milliseconds(2)) }
        let second = Task { try await queue.run(request()) { _ in } }
        try await Task.sleep(for: .milliseconds(20))
        second.cancel()
        await #expect(throws: ClaudeProblem.stopped) { try await second.value }
        claude.hold()
        _ = try await first.value
        _ = try await queue.run(request()) { _ in }
        #expect(claude.state.withLock(\.asked.count) == 2)
    }
}
