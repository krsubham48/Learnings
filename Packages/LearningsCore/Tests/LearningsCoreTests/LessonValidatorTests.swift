import Foundation
import SampleTopic
import Testing
@testable import LearningsCore

@Suite struct LessonValidatorTests {
    static let ref = try! decode(LessonRef.self, #"{"id":"l","title":"L","minutes":5}"#)

    /// The smallest lesson that breaks no rule.
    static let valid = try! decode(Lesson.self, #"""
    {"formatVersion":1,"id":"l","point":"A Service gives pods one address.","outcomes":["Explain a Service"],
     "why":[{"id":"w1","type":"paragraph","text":"Pods come and go."}],
     "how":[{"id":"h1","type":"paragraph","text":"It watches labels."},
            {"id":"h2","type":"visual","visual":{"kind":"scene","title":"T","alt":"A",
              "items":[{"id":"a","label":"A","rank":0},{"id":"b","label":"B","rank":1}],
              "edges":[{"id":"e","from":"a","to":"b"}],
              "steps":[{"caption":"One"},{"caption":"Two","highlight":["a"],"moves":[{"edge":"e"}]}]}}],
     "example":[{"id":"x1","type":"code","language":"bash","code":"ls\npwd","highlight":[2]}],
     "pitfalls":[{"id":"p1","type":"table","header":["A","B"],"rows":[["1","2"]]}],
     "quiz":[
       {"id":"q1","type":"single","prompt":"P","explanation":"E","options":[{"id":"a","text":"A","explanation":"Y","correct":true},{"id":"b","text":"B","explanation":"N"}]},
       {"id":"q2","type":"order","prompt":"P","explanation":"E","items":[{"id":"1","text":"1"},{"id":"2","text":"2"},{"id":"3","text":"3"}]},
       {"id":"q3","type":"complete","prompt":"P","explanation":"E","template":"docker ___","accepted":["run"]}],
     "sources":[{"id":"s1","title":"Docs","url":"https://kubernetes.io","checked":"2027-01-01"}]}
    """#)

    static func issues(_ change: (inout Lesson) -> Void) -> [ValidationIssue] {
        var lesson = valid
        change(&lesson)
        return LessonValidator.issues(in: lesson, ref: ref, mediaFolder: nil)
    }

    static func visual(_ fields: String, steps: String = #"[{"caption":"One"}]"#) -> Block {
        Block(id: "h2", content: .visual(try! decode(Visual.self, #"{"title":"T","alt":"A","steps":\#(steps),\#(fields)}"#)))
    }

    static func question(_ fields: String) -> Question {
        try! decode(Question.self, #"{"id":"q1","prompt":"P","explanation":"E",\#(fields)}"#)
    }

    static func words(_ count: Int) -> String { Array(repeating: "word", count: count).joined(separator: " ") }

    struct Case: CustomTestStringConvertible, Sendable {
        var path: String
        var message: String
        var change: @Sendable (inout Lesson) -> Void
        var testDescription: String { "\(path): \(message)" }
        init(_ path: String, _ message: String, _ change: @escaping @Sendable (inout Lesson) -> Void) {
            (self.path, self.message, self.change) = (path, message, change)
        }
    }

    static let twoOptions = #""options":[{"id":"a","text":"A","explanation":"Y","correct":true},{"id":"b","text":"B","explanation":"N","correct":true}]"#
    static let box = #"{"id":"a","label":"A","rank":0}"#

    static let cases: [Case] = [
        // Ids
        Case("id", "does not match") { $0.id = "other" },
        Case("how[0]", "'w1' is used more than once") { $0.how[0].id = "w1" },
        Case("how[1].visual", "'a' is used more than once") { $0.how[1] = visual(#""kind":"scene","items":[\#(box),\#(box)]"#) },
        // Shape
        Case("how", "needs at least one visual") { $0.how.removeLast() },
        Case("why", "is empty") { $0.why = [] },
        Case("example", "is empty") { $0.example = [] },
        Case("pitfalls", "is empty") { $0.pitfalls = [] },
        Case("sources", "at least 1") { $0.sources = [] },
        Case("outcomes", "1 to 4") { $0.outcomes = [] },
        Case("outcomes", "1 to 4") { $0.outcomes = ["1", "2", "3", "4", "5"] },
        // Length
        Case("point", "at most 30 words") { $0.point = words(31) },
        Case("why[0]", "at most 90 words") { $0.why[0].content = .paragraph(words(91)) },
        Case("lesson", "at most 1400") { $0.why = (0..<16).map { Block(id: "w\($0)", content: .paragraph(words(90))) } },
        // Quiz
        Case("quiz", "3 to 6") { $0.quiz.removeLast() },
        Case("quiz[0]", "exactly 1 correct") { $0.quiz[0] = question(#""type":"single",\#(twoOptions)"#) },
        Case("quiz[0]", "1 correct and 1 wrong") { $0.quiz[0] = question(#""type":"multiple",\#(twoOptions)"#) },
        Case("quiz[0]", "at least 2 options") {
            $0.quiz[0] = question(#""type":"predict","command":"ls","options":[{"id":"a","text":"A","explanation":"Y","correct":true}]"#)
        },
        Case("quiz[0].options[1]", "explanation") {
            $0.quiz[0] = question(#""type":"diagnose","options":[{"id":"a","text":"A","explanation":"Y","correct":true},{"id":"b","text":"B","explanation":" "}]"#)
        },
        Case("quiz[0]", "explanation") { $0.quiz[0].explanation = "" },
        Case("quiz[1]", "at least 3 items") { $0.quiz[1] = question(#""type":"order","items":[{"id":"1","text":"1"},{"id":"2","text":"2"}]"#) },
        Case("quiz[1]", "at least 3 pairs") { $0.quiz[1] = question(#""type":"match","pairs":[{"id":"1","left":"1","right":"1"}]"#) },
        Case("quiz[2]", "one ___") { $0.quiz[2] = question(#""type":"complete","template":"docker run","accepted":["run"]"#) },
        Case("quiz[2]", "accepted answer") { $0.quiz[2] = question(#""type":"complete","template":"docker ___""#) },
        Case("quiz[0]", "'zz' is not part of") {
            $0.quiz[0] = question(#""type":"tapDiagram","visual":{"kind":"layers","title":"T","alt":"A","mode":"stack","layers":[{"id":"a","label":"A"}]},"correct":["zz"]"#)
        },
        // Visuals
        Case("how[1].visual", "1 to 10 steps") { $0.how[1] = visual(#""kind":"scene","items":[\#(box)]"#, steps: "[]") },
        Case("how[1].visual.steps[0]", "at most 140 characters") {
            $0.how[1] = visual(#""kind":"scene","items":[\#(box)]"#, steps: #"[{"caption":"\#(String(repeating: "x", count: 141))"}]"#)
        },
        Case("how[1].visual.steps[0]", "'zz' is not part of") {
            $0.how[1] = visual(#""kind":"scene","items":[\#(box)]"#, steps: #"[{"caption":"c","highlight":["zz"]}]"#)
        },
        Case("how[1].visual.steps[0]", "'a' is not an edge") {
            $0.how[1] = visual(#""kind":"scene","items":[\#(box)]"#, steps: #"[{"caption":"c","moves":[{"edge":"a"}]}]"#)
        },
        Case("how[1].visual", "'zz' is not part of") {
            $0.how[1] = visual(#""kind":"scene","items":[\#(box)],"edges":[{"id":"e","from":"a","to":"zz"}]"#)
        },
        Case("how[1].visual", "'zz' is not part of") {
            $0.how[1] = visual(#""kind":"sequence","participants":[\#(box)],"messages":[{"id":"m","from":"a","to":"zz","label":"L"}]"#)
        },
        Case("how[1].visual", "at most 12 boxes") {
            let items = (0..<13).map { #"{"id":"n\#($0)","label":"N","rank":\#($0)}"# }.joined(separator: ",")
            $0.how[1] = visual(#""kind":"scene","items":[\#(items)]"#)
        },
        Case("how[1].visual", "at most 3 levels") {
            $0.how[1] = visual(#""kind":"scene","items":[{"id":"1","label":"1","rank":0,"children":[{"id":"2","label":"2","rank":0,"children":[{"id":"3","label":"3","rank":0,"children":[{"id":"4","label":"4","rank":0}]}]}]}]"#)
        },
        Case("how[1].visual", "at most 28 characters") {
            $0.how[1] = visual(#""kind":"scene","items":[{"id":"a","label":"\#(String(repeating: "x", count: 29))","rank":0}]"#)
        },
        Case("how[1].visual", "whole rows") {
            $0.how[1] = visual(#""kind":"grid","columns":2,"cells":[{"id":"a","label":"A"},{"id":"b","label":"B","span":2}]"#)
        },
        Case("how[1].visual", "'b' must start before it ends") {
            $0.how[1] = visual(#""kind":"timeline","unit":"s","end":5,"lanes":[{"id":"l","label":"L","bars":[{"id":"b","label":"B","start":3,"end":6}]}]"#)
        },
        Case("how[1].visual", "'s' needs at least 2 points") {
            $0.how[1] = visual(#""kind":"chart","form":"line","xLabel":"x","yLabel":"y","series":[{"id":"s","label":"S","points":[{"x":0,"y":0}]}]"#)
        },
        Case("how[1].visual", "'n' points outside the code") {
            $0.how[1] = visual(#""kind":"codeWalk","language":"bash","code":"ls","notes":[{"id":"n","from":1,"to":2,"text":"T"}]"#)
        },
        // Questions that could never be answered
        Case("quiz[0]", "'n' can't be tapped") {
            $0.quiz[0] = question(#""type":"tapDiagram","visual":{"title":"T","alt":"A","kind":"codeWalk","language":"bash","code":"ls","notes":[{"id":"n","from":1,"to":1,"text":"T"}]},"correct":["n"]"#)
        },
        Case("quiz[0]", "'e' can't be tapped") {
            $0.quiz[0] = question(#""type":"tapDiagram","visual":{"title":"T","alt":"A","kind":"scene","items":[{"id":"a","label":"A","rank":0},{"id":"b","label":"B","rank":1}],"edges":[{"id":"e","from":"a","to":"b"}]},"correct":["e"]"#)
        },
        Case("quiz[0]", "'r' can't be tapped") {
            $0.quiz[0] = question(#""type":"tapDiagram","visual":{"title":"T","alt":"A","kind":"chart","form":"line","xLabel":"x","yLabel":"y","series":[{"id":"s","label":"S","points":[{"x":0,"y":0},{"x":1,"y":1}]}],"rules":[{"id":"r","label":"R","y":1}]},"correct":["r"]"#)
        },
        Case("quiz[0]", "'b' is hidden") {
            $0.quiz[0] = question(#""type":"tapDiagram","visual":{"title":"T","alt":"A","kind":"layers","mode":"stack","layers":[{"id":"a","label":"A"},{"id":"b","label":"B"}],"steps":[{"caption":"1"},{"caption":"2","show":["b"]}]},"correct":["b"]"#)
        },
        // Mistakes a writer that isn't a person makes
        Case("point", "is empty") { $0.point = "  " },
        Case("quiz[1]", "'1' is used more than once") {
            $0.quiz[1] = question(#""type":"order","items":[{"id":"1","text":"1"},{"id":"1","text":"2"},{"id":"3","text":"3"}]"#)
        },
        Case("quiz[1]", "'Build' is there twice") {
            $0.quiz[1] = question(#""type":"order","items":[{"id":"1","text":"Build"},{"id":"2","text":"Build"},{"id":"3","text":"Run"}]"#)
        },
        Case("quiz[1]", "'1' is used more than once") {
            $0.quiz[1] = question(#""type":"match","pairs":[{"id":"1","left":"a","right":"A"},{"id":"1","left":"b","right":"B"},{"id":"3","left":"c","right":"C"}]"#)
        },
        Case("quiz[1]", "'Same' is there twice") {
            $0.quiz[1] = question(#""type":"match","pairs":[{"id":"1","left":"a","right":"Same"},{"id":"2","left":"b","right":"Same"},{"id":"3","left":"c","right":"C"}]"#)
        },
        Case("how[1].visual", "'m' must be between 0 and 5") {
            $0.how[1] = visual(#""kind":"timeline","unit":"s","end":5,"lanes":[{"id":"l","label":"L","bars":[]}],"markers":[{"id":"m","label":"M","at":6}]"#)
        },
        Case("how[1].visual.steps[0]", "the caption is empty") {
            $0.how[1] = visual(#""kind":"scene","items":[\#(box)]"#, steps: #"[{"caption":" "}]"#)
        },
        Case("how[1].visual", "'a' needs a label") { $0.how[1] = visual(#""kind":"scene","items":[{"id":"a","label":"","rank":0}]"#) },
        Case("why[0]", "plain text") { $0.why[0].content = .paragraph("Use <b>this</b> one") },
        Case("outcomes[0]", "plain text") { $0.outcomes = ["Run it<br>again"] },
        // Code, tables, media
        Case("example[0]", "line 9") { $0.example[0] = try! decode(Block.self, #"{"id":"x1","type":"code","language":"bash","code":"ls","highlight":[9]}"#) },
        Case("pitfalls[0]", "row 1 has 1") { $0.pitfalls[0].content = .table(TableBlock(header: ["A", "B"], rows: [["1"]])) },
        Case("pitfalls[0]", "at most 5 columns") {
            $0.pitfalls[0].content = .table(TableBlock(header: Array("ABCDEF").map(String.init), rows: [Array("123456").map(String.init)]))
        },
        Case("why[0]", "not found") { $0.why[0].content = .image(ImageBlock(file: "gone.png", alt: "A", credit: "C", licence: "L")) },
        Case("why[0]", "plain file name") { $0.why[0].content = .image(ImageBlock(file: "../a.png", alt: "A", credit: "C", licence: "L")) },
        Case("why[0]", "credit and licence") { $0.why[0].content = .image(ImageBlock(file: "a.png", alt: "A", credit: "", licence: "L")) },
        Case("why[0]", "https") { $0.why[0].content = .video(VideoLink(url: URL(string: "http://a.com")!, title: "T", why: "W")) },
        Case("sources[0]", "https") { $0.sources[0].url = URL(string: "file:///etc/passwd")! },
    ]

    @Test func validLessonHasNoIssues() {
        #expect(Self.issues { _ in } == [])
    }

    @Test(arguments: cases) func breakingOneRuleIsReported(_ one: Case) {
        let found = Self.issues(one.change)
        #expect(found.contains { $0.path == one.path && $0.message.contains(one.message) }, "got \(found)")
    }

    @Test func codeMayHoldTags() {
        #expect(Self.issues { $0.why[0].content = .paragraph("Write `<b>bold</b>` and `docker run <image>`, where a < b.") } == [])
    }

    @Test(arguments: ["../../x", "A", "a_b", "-a", "a-", "", "a--b", String(repeating: "a", count: 61)]) func unsafeLessonIDsAreReported(id: String) throws {
        var topic = Self.sample.topic
        topic.levels[0].modules[0].lessons[0].id = id
        #expect(!id.isSafeID)
        #expect(LessonValidator.issues(in: topic).contains { $0.message.contains("letters, numbers and dashes") })
    }

    @Test func longGoDeeperIsAllowed() {
        #expect(Self.issues { $0.deeper = (0..<20).map { Block(id: "d\($0)", content: .paragraph(Self.words(90))) } } == [])
    }

    @Test func tapDiagramNeedsNoSteps() {
        #expect(Self.issues {
            $0.quiz[0] = Self.question(#""type":"tapDiagram","visual":{"kind":"layers","title":"T","alt":"A","mode":"stack","layers":[{"id":"a","label":"A"}]},"correct":["a"]"#)
        } == [])
    }

    // MARK: Topics

    static func topic(_ lessons: String) -> Topic {
        try! decode(Topic.self, #"{"formatVersion":1,"id":"t","title":"T","summary":"S","levels":[{"id":"basics","modules":[{"id":"m","title":"M","lessons":[\#(lessons)]}]}]}"#)
    }

    @Test(arguments: [
        (#"{"id":"a","title":"A","minutes":5},{"id":"a","title":"A","minutes":5}"#, "'a' is used more than once"),
        (#"{"id":"a","title":"A","minutes":5,"dependsOn":["zz"]}"#, "'zz' is not a lesson"),
        (#"{"id":"a","title":"A","minutes":5,"dependsOn":["b"]},{"id":"b","title":"B","minutes":5,"dependsOn":["a"]}"#, "depend on each other"),
        (#"{"id":"a","title":"A","minutes":11}"#, "1 to 10 minutes"),
    ]) func topicRules(lessons: String, message: String) {
        let found = LessonValidator.issues(in: Self.topic(lessons))
        #expect(found.contains { $0.message.contains(message) }, "got \(found)")
    }

    @Test func goodTopicHasNoIssues() {
        #expect(LessonValidator.issues(in: Self.topic(#"{"id":"a","title":"A","minutes":5},{"id":"b","title":"B","minutes":10,"dependsOn":["a"]}"#)) == [])
    }

    // MARK: The gallery

    static let sample = TopicLibrary(roots: [SampleTopic.root]).load().first { $0.id == "sample" }!

    static func sampleLesson(_ id: String) throws -> Lesson {
        guard case .ready(let lesson) = sample.lessons[id] else { throw CocoaError(.fileReadCorruptFile, userInfo: [NSDebugDescriptionErrorKey: "\(id): \(String(describing: sample.lessons[id]))"]) }
        return lesson
    }

    @Test func sampleLessonsHaveNoIssues() throws {
        #expect(LessonValidator.issues(in: Self.sample.topic) == [])
        for ref in Self.sample.topic.lessons {
            let lesson = try Self.sampleLesson(ref.id)
            #expect(LessonCheck.issues(in: lesson, ref: ref, mediaFolder: Self.sample.mediaFolder) == [], "\(ref.id)")
        }
    }

    /// Claude gets one list with format faults and drawing faults, each fault once.
    @Test func everyFaultIsListedOnce() {
        let boxes = (0..<5).map { #"{"id":"n\#($0)","label":"kube-controller-manager","rank":0}"# }.joined(separator: ",")
        var lesson = Self.valid
        lesson.point = ""
        lesson.how[1] = Self.visual(#""kind":"scene","items":[\#(boxes)]"#)
        let found = LessonCheck.issues(in: lesson, ref: Self.ref, mediaFolder: nil)
        #expect(found.contains { $0.path == "point" } && found.contains { $0.path == "how[1].visual" && $0.message.contains("phone") })
        #expect(Set(found.map { $0.path + $0.message }).count == found.count)
    }

    @Test func imagesAndLayersIsValid() throws {
        let ref = try #require(Self.sample.topic.lessons.first)
        #expect(ref.id == "images-and-layers" && ref.essential && ref.minutes == 8)
        let lesson = try Self.sampleLesson(ref.id)
        #expect(LessonValidator.issues(in: lesson, ref: ref, mediaFolder: Self.sample.mediaFolder) == [])
        for width in [361, 680] as [CGFloat] { #expect(VisualFit.issues(in: lesson, width: width, scale: 1) == []) }
        #expect(lesson.quiz.map(\.body.typeName) == ["single", "order", "complete", "tapDiagram", "diagnose"])
        #expect(lesson.cards.count == 5)
    }

    @Test func galleryCoversEveryBlockVisualAndQuestionType() throws {
        let blocks = try Self.sampleLesson("gallery-blocks"), visuals = try Self.sampleLesson("gallery-visuals")
        #expect(Set(blocks.readingBlocks.map(\.content.typeName)) == Set(FormatTests.blocks.map(\.0)))
        #expect(Set(visuals.visuals.map(\.kind.typeName)) == Set(FormatTests.visuals.map(\.0)))
        #expect(visuals.visuals.allSatisfy { $0.steps.count >= 3 })
        #expect(Set((blocks.quiz + visuals.quiz).map(\.body.typeName)) == Set(FormatTests.questions.map(\.0)))
    }
}
