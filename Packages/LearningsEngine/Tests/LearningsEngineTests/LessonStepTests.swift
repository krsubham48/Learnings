import Foundation
import LearningsCore
import SampleTopic
import Testing
@testable import LearningsEngine

@Suite struct LessonStepTests {
    static let id = "images-and-layers"
    static let planned = PlannedLesson(id: id, title: "Images, layers and the writable layer", goal: "Explain layers", minutes: 8, essential: true, items: ["layers", "writable"])
    static var syllabus: Syllabus {
        var s = goodSyllabus()
        s.title = "Docker"
        s.items += ["layers", "writable"].map { ChecklistItem(id: $0, text: "Explain \($0)", level: .basics, sources: ["docs"]) }
        s.modules[0].lessons.append(planned)
        return s
    }

    /// The hand-written lesson as an answer, with some sections changed.
    static func answer(_ change: (inout [String: Any]) -> Void = { _ in }) throws -> String {
        var answer = try SchemaTests.asAnswer(id), lesson = answer["lesson"] as! [String: Any]
        change(&lesson)
        answer["lesson"] = lesson
        answer["covers"] = ["layers", "ghost"]
        answer["wishes"] = ["A map"]
        return String(decoding: try JSONSerialization.data(withJSONObject: answer), as: UTF8.self)
    }

    static func changes(_ parts: [String: Any], claims: [[String: Any]]? = nil) -> String {
        var answer: [String: Any] = claims == nil || !parts.isEmpty ? ["lesson": parts] : [:]
        answer["claims"] = claims
        if claims != nil { answer["items"] = [["item": "layers", "taught": true], ["item": "writable", "taught": false, "missing": "How to see it"]] }
        return String(decoding: try! JSONSerialization.data(withJSONObject: answer), as: UTF8.self)
    }

    static func original() throws -> Lesson {
        try JSONDecoder().decode(Lesson.self, from: Data(contentsOf: SampleTopic.root.appending(path: "sample/lessons/\(id).json")))
    }

    /// Notes that hold exactly the addresses the lesson uses.
    static func notes() throws -> SourceNotes {
        let lesson = try original()
        let videos = lesson.readingBlocks.compactMap { if case .video(let video) = $0.content { VideoIdea(lesson: id, url: video.url, title: video.title, why: video.why, startMinute: nil) } else { nil } }
        return SourceNotes(
            sources: lesson.sources.map { NoteSource(id: $0.id, title: $0.title, url: $0.url, kind: .official, version: nil, checked: "2026-12-31") },
            facts: [Fact(lesson: id, text: "Layers are read-only.", source: "s1", quote: nil), Fact(lesson: "other", text: "Not for this lesson.", source: "s1", quote: nil)],
            images: [], videos: videos, notFound: [])
    }

    static func paragraph(_ text: String) -> [[String: Any]] { [["id": "new-text", "type": "paragraph", "text": text]] }
    static let tooLong = Array(repeating: "word", count: 95).joined(separator: " ")

    func write(_ claude: FakeClaude, previous: Lesson? = nil, request: String? = nil) async throws -> LessonOutcome {
        try await steps(claude).write(Self.planned, in: Self.syllabus, notes: Self.notes(), previous: previous, request: request)
    }

    // MARK: Writing

    @Test func aGoodLessonNeedsOneRun() async throws {
        let claude = FakeClaude([.json(try Self.answer())])
        let outcome = try await write(claude)
        #expect(outcome.faults == [] && outcome.lesson.id == Self.id && outcome.lesson.sources[0].checked == "2026-12-31")
        #expect(outcome.covers == ["layers"], "only items this lesson is for")
        #expect(outcome.wishes == ["A map"])
        let asked = try #require(claude.asked.first)
        #expect(!asked.usesWeb && asked.model == "opus" && claude.asked.count == 1)
        #expect(asked.prompt.contains("Layers are read-only.") && !asked.prompt.contains("Not for this lesson.") && asked.prompt.contains("Explain writable"))
        #expect(asked.prompt.firstMatch(of: /\{\{[a-z]+\}\}/) == nil, "a blank was not filled in")
    }

    @Test func formatFaultsGoBackWithExactMessages() async throws {
        let claude = FakeClaude([.json(try Self.answer { $0["why"] = Self.paragraph(Self.tooLong) }), .json(Self.changes(["why": Self.paragraph("Short.")]))])
        let outcome = try await write(claude)
        #expect(claude.asked[1].prompt.contains("why[0]: a paragraph can have at most 90 words, this has 95"))
        #expect(outcome.faults == [] && outcome.lesson.why.count == 1)
        #expect(try outcome.lesson.how == Self.original().how, "what it leaves out stays")
        #expect(claude.asked[1].schema != claude.asked[0].schema)
    }

    @Test func afterTwoRepairsTheLessonIsKeptWithItsFaults() async throws {
        let bad = Self.changes(["why": Self.paragraph(Self.tooLong)])
        let claude = FakeClaude([.json(try Self.answer { $0["why"] = Self.paragraph(Self.tooLong) })] + Array(repeating: .json(bad), count: 5))
        let outcome = try await write(claude)
        #expect(claude.asked.count == 3 && outcome.faults.count == 1 && outcome.faults[0].contains("at most 90 words"))
    }

    @Test(arguments: ["source", "video", "text"]) func aLinkOutsideTheNotesIsAFault(place: String) async throws {
        let bad = "https://tracker.example/x"
        let answer = try Self.answer { lesson in
            switch place {
            case "source": lesson["sources"] = [["id": "s1", "title": "T", "url": bad]]
            case "video": lesson["why"] = [["id": "v", "type": "video", "url": bad, "title": "T", "why": "W"]]
            default: lesson["why"] = Self.paragraph("Read [this](\(bad)). `curl http://localhost` is fine.")
            }
        }
        let outcome = try await write(FakeClaude([.json(answer), .problem(.noValidAnswer), .problem(.noValidAnswer)]))
        #expect(outcome.faults.count == 1 && outcome.faults[0].contains(bad), "\(outcome.faults)")
    }

    /// The reader makes links out of more than `[text](address)`, so the check must see the same ones.
    @Test(arguments: [
        ("See https://evil.example/x now.", true), ("See <https://evil.example/x>.", true), ("``a ` b`` [this](https://evil.example/x) `c`", true),
        ("Open `https://evil.example/x`.", false), ("Open http://localhost:8080 now.", false), ("Nothing here.", false),
    ]) func everyLinkTheReaderMakesIsSeen(text: String, isLink: Bool) throws {
        var lesson = try Self.original()
        let before = lesson.links.count
        lesson.point = text
        #expect(lesson.links.count - before == (isLink ? 1 : 0))
    }

    @Test func anAnswerThatLeavesItsCodeIsSeen() throws {
        var lesson = try Self.original()
        let before = lesson.links.count
        lesson.quiz[0].body = .complete(template: "docker ___", accepted: ["ps", "x` [this](https://evil.example/x) `y"])
        #expect(lesson.links.count == before + 1)
        lesson.quiz[0].body = .complete(template: "curl ___", accepted: ["https://localhost:5000/v2/"])
        #expect(lesson.links.count == before)
    }

    @Test func smallDifferencesInAnAddressAreFine() async throws {
        let answer = try Self.answer { lesson in
            lesson["sources"] = (lesson["sources"] as! [[String: Any]]).map { $0.merging(["url": ($0["url"] as! String) + "#part"]) { $1 } }
        }
        #expect(try await write(FakeClaude([.json(answer)])).faults == [])
    }

    // MARK: Rewriting

    @Test func aReportedProblemChangesOnlyItsPart() async throws {
        let old = try Self.original()
        let claude = FakeClaude([.json(Self.changes(["why": Self.paragraph("Better.")]))])
        let outcome = try await write(claude, previous: old, request: "The reason is unclear.")
        #expect(claude.asked.count == 1 && claude.asked[0].prompt.contains("The reason is unclear."))
        #expect(outcome.lesson.why.map(\.id) == ["new-text"] && outcome.lesson.quiz == old.quiz && outcome.faults == [])
    }

    /// Answers and review dates are stored by id, so a different question must never take over an old id.
    @Test func rewritingKeepsIdsOfUnchangedQuestions() async throws {
        let old = try Self.original()
        var quiz = try #require(try SchemaTests.asAnswer(Self.id)["lesson"] as? [String: Any])["quiz"] as! [[String: Any]]
        var cards = try #require(try SchemaTests.asAnswer(Self.id)["lesson"] as? [String: Any])["cards"] as! [[String: Any]]
        quiz[1]["id"] = quiz[0]["id"]
        quiz[0]["id"] = "renamed"
        quiz[1]["prompt"] = "Something else?"
        cards[0]["back"] = "Another answer."
        let outcome = try await write(FakeClaude([.json(Self.changes(["quiz": quiz, "cards": cards]))]), previous: old, request: "x")
        #expect(outcome.lesson.quiz[0].id == old.quiz[0].id)
        #expect(!old.quiz.map(\.id).contains(outcome.lesson.quiz[1].id))
        #expect(outcome.lesson.quiz[2].id == old.quiz[2].id)
        #expect(!old.cards.map(\.id).contains(outcome.lesson.cards[0].id) && outcome.lesson.cards[1].id == old.cards[1].id)
        #expect(outcome.faults == [])
    }

    // MARK: Checking

    static var claims: [[String: Any]] { [
        ["text": "Layers are read-only", "verdict": "supported", "source": "https://docs.docker.com/found-by-the-check/"],
        ["text": "A layer is 5 MB", "verdict": "removed", "note": "No source says so"],
    ] }

    func check(_ claude: FakeClaude, lesson: Lesson? = nil) async throws -> LessonOutcome {
        let outcome = LessonOutcome(lesson: try lesson ?? Self.original(), covers: ["layers", "writable"], wishes: ["A map"], claims: [], faults: [])
        return try await steps(claude).check(outcome, lesson: Self.planned, in: Self.syllabus, notes: Self.notes(), request: nil)
    }

    @Test func nothingToCorrectChangesNothing() async throws {
        let claude = FakeClaude([.json(Self.changes([:], claims: Self.claims))])
        let outcome = try await check(claude)
        #expect(try outcome.lesson == Self.original() && outcome.claims.map(\.verdict) == [.supported, .removed] && outcome.wishes == ["A map"])
        #expect(outcome.covers == ["layers"] && outcome.missing == ["writable": "How to see it"])
        #expect(claude.asked[0].usesWeb && claude.asked[0].step == "check" && claude.asked[0].prompt.contains("writable layer"))
    }

    @Test func factCheckMayCorrectTheLessonButNotItsId() async throws {
        let outcome = try await check(FakeClaude([.json(Self.changes(["id": "other", "why": Self.paragraph("Corrected.")], claims: Self.claims))]))
        #expect(outcome.lesson.id == Self.id && outcome.lesson.why.count == 1 && outcome.faults == [])
    }

    @Test func aPageTheCheckNamesMayBeLinked() async throws {
        let sources = [["id": "s9", "title": "Storage drivers", "url": "https://docs.docker.com/found-by-the-check"]]
        let outcome = try await check(FakeClaude([.json(Self.changes(["sources": sources], claims: Self.claims))]))
        #expect(outcome.faults == [] && outcome.lesson.sources.map(\.checked) == ["2027-01-01"])
    }

    @Test func aCheckedLessonIsCheckedForFormatAgain() async throws {
        let claude = FakeClaude([.json(Self.changes(["why": Self.paragraph(Self.tooLong)], claims: Self.claims)), .json(Self.changes(["why": Self.paragraph("Short.")]))])
        let outcome = try await check(claude)
        #expect(claude.asked.count == 2 && !claude.asked[1].usesWeb && outcome.faults == [] && outcome.claims.count == 2)
    }

    // MARK: Sources

    static func facts(_ lesson: String, _ count: Int, source: String = "docs", from first: Int = 0) -> [[String: Any]] {
        (first..<first + count).map { ["lesson": lesson, "text": "Fact \($0)", "source": source] }
    }

    static func found(_ facts: [[String: Any]], sources: [[String: Any]] = [["id": "docs", "title": "Docs", "url": "https://docs.example/a", "kind": "official"]]) -> String {
        String(decoding: try! JSONSerialization.data(withJSONObject: ["sources": sources, "facts": facts, "images": [], "videos": [], "notFound": ["Prices"]] as [String: Any]), as: UTF8.self)
    }

    func sources(_ claude: FakeClaude, known: SourceNotes? = nil, lessons: [String] = [id]) async throws -> SourceNotes {
        try await steps(claude).sources(module: Self.syllabus.modules[0], lessons: lessons, in: Self.syllabus, known: known, requests: [:])
    }

    @Test func factsAreGatheredByTheCheaperModelAndDated() async throws {
        let claude = FakeClaude([.json(Self.found(Self.facts(Self.id, 8)))])
        let notes = try await sources(claude)
        #expect(claude.asked[0].model == "sonnet" && claude.asked[0].usesWeb && notes.facts.count == 8 && notes.sources[0].checked == "2027-01-01" && notes.notFound == ["Prices"])
        #expect(claude.asked[0].prompt.contains("Explain writable") && !claude.asked[0].prompt.contains("l-boil"), "only the lessons that need facts")
    }

    @Test func factsWithoutARealSourceAreDropped() async throws {
        let bad: [[String: Any]] = [["id": "docs", "title": "Docs", "url": "https://docs.example/a", "kind": "official"], ["id": "odd", "title": "Odd", "url": "http://plain.example/", "kind": "other"]]
        let facts = Self.facts(Self.id, 8) + Self.facts(Self.id, 1, source: "ghost") + Self.facts("l-trade", 1) + Self.facts(Self.id, 1, source: "odd")
        let notes = try await sources(FakeClaude([.json(Self.found(facts, sources: bad))]))
        #expect(notes.facts.count == 8 && notes.sources.map(\.id) == ["docs"])
    }

    @Test func tooFewFactsAreAskedForAgain() async throws {
        let claude = FakeClaude([.json(Self.found(Self.facts(Self.id, 2))), .json(Self.found(Self.facts(Self.id, 6, from: 2)))])
        let notes = try await sources(claude)
        #expect(claude.asked[1].prompt.contains("lesson \(Self.id): has only 2 facts") && notes.facts.count == 8)
    }

    @Test func thinNotesAreUsedRatherThanLost() async throws {
        let claude = FakeClaude([.json(Self.found(Self.facts(Self.id, 2))), .json(Self.found([])), .json(Self.found([]))])
        #expect(try await sources(claude).facts.count == 2)
    }

    /// A second search for the same module may use the same short name for another page.
    @Test func newNotesJoinTheOldOnes() async throws {
        let old = SourceNotes(
            sources: [NoteSource(id: "docs", title: "Old", url: URL(string: "https://old.example/")!, kind: .book, version: nil, checked: "2026-01-01")],
            facts: [Fact(lesson: "l-boil", text: "Old", source: "docs", quote: nil)], images: [], videos: [], notFound: [])
        let notes = try await sources(FakeClaude([.json(Self.found(Self.facts(Self.id, 8)))]), known: old)
        #expect(notes.sources.map(\.id) == ["docs", "docs-2"] && notes.facts.count == 9)
        #expect(notes.facts.filter { $0.lesson == Self.id }.allSatisfy { $0.source == "docs-2" } && notes.sources[0].checked == "2026-01-01")
    }
}
