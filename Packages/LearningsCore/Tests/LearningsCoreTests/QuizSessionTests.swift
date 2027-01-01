import Testing
@testable import LearningsCore

@Suite struct QuizSessionTests {
    static func question(_ fields: String, id: String = "q") -> Question {
        try! decode(Question.self, #"{"id":"\#(id)","prompt":"P","explanation":"Because",\#(fields)}"#)
    }

    static let multiple = question(#"""
    "type":"multiple","options":[{"id":"a","text":"A","explanation":"Yes A","correct":true},
      {"id":"b","text":"B","explanation":"Yes B","correct":true},{"id":"c","text":"C","explanation":"Not C"}]
    """#)
    static let single = question(#"""
    "type":"single","options":[{"id":"a","text":"A","explanation":"Yes A","correct":true},{"id":"b","text":"B","explanation":"Not B"}]
    """#)
    static let complete = question(#""type":"complete","template":"docker ___","accepted":["docker run nginx","docker container run nginx"]"#)
    static let order = question(#""type":"order","items":[{"id":"1","text":"1"},{"id":"2","text":"2"},{"id":"3","text":"3"}]"#)
    static let match = question(#"""
    "type":"match","pairs":[{"id":"x","left":"X","right":"1"},{"id":"y","left":"Y","right":"2"},{"id":"z","left":"Z","right":"2"}]
    """#)
    static let tap = question(#"""
    "type":"tapDiagram","visual":{"kind":"layers","title":"T","alt":"A","mode":"stack","layers":[{"id":"l","label":"L"},{"id":"m","label":"M"}]},
      "correct":["l"],"notes":{"m":"Read-only"}
    """#)

    @Test func multipleNeedsExactlyTheCorrectSet() {
        #expect(grade(Self.multiple, .choices(["a", "b"])).correct)
        #expect(!grade(Self.multiple, .choices(["a"])).correct)
        #expect(!grade(Self.multiple, .choices(["a", "b", "c"])).correct)
    }

    @Test func singleNeedsTheCorrectOption() {
        #expect(grade(Self.single, .choice("a")).correct)
        #expect(!grade(Self.single, .choice("b")).correct)
    }

    @Test func completeIgnoresExtraSpacesNotCase() {
        #expect(grade(Self.complete, .text(" docker   run nginx ")).correct)
        #expect(grade(Self.complete, .text("docker container run nginx")).correct)
        #expect(!grade(Self.complete, .text("Docker run nginx")).correct)
    }

    @Test func orderMustBeExact() {
        #expect(grade(Self.order, .order(["1", "2", "3"])).correct)
        #expect(!grade(Self.order, .order(["2", "1", "3"])).correct)
    }

    @Test func matchComparesWhatThePersonSees() {
        #expect(grade(Self.match, .match(["x": "x", "y": "y", "z": "z"])).correct)
        #expect(grade(Self.match, .match(["x": "x", "y": "z", "z": "y"])).correct, "both read '2', so either is right")
        #expect(!grade(Self.match, .match(["x": "y", "y": "x", "z": "z"])).correct)
        #expect(!grade(Self.match, .match(["x": "x"])).correct)
    }

    @Test func tapIsCorrectOnAnyListedPart() {
        #expect(grade(Self.tap, .tapped("l")).correct)
        let wrong = grade(Self.tap, .tapped("m"))
        #expect(!wrong.correct && wrong.optionNotes["m"] == "Read-only")
    }

    @Test func gradeExplainsEveryOption() {
        let result = grade(Self.multiple, .choices(["c"]))
        #expect(result.optionNotes == ["a": "Yes A", "b": "Yes B", "c": "Not C"])
        #expect(result.explanation == "Because")
    }

    @Test(arguments: [single, multiple, complete, order, match, tap])
    func wrongAnswerTypeIsIncorrectNotACrash(question: Question) {
        let answers: [Answer] = [.choice("?"), .choices([]), .text(""), .order([]), .match([:]), .tapped("?")]
        for answer in answers { #expect(!grade(question, answer).correct) }
    }

    @Test func secondAnswerDoesNotChangeTheScore() {
        var session = QuizSession(questions: [Self.single], seed: 1)
        #expect(!session.submit(.choice("b")).correct)
        #expect(!session.submit(.choice("a")).correct)
        #expect(session.correctCount == 0)
    }

    @Test func walksThroughTheQuestions() {
        var session = QuizSession(questions: [Self.single, Self.question(#""type":"complete","template":"___","accepted":["ls"]"#, id: "q2")], seed: 1)
        session.advance()
        #expect(session.index == 0, "an unanswered question can't be skipped")
        session.submit(.choice("a"))
        session.advance()
        #expect(session.index == 1 && !session.isFinished)
        session.submit(.text("ls"))
        session.advance()
        #expect(session.isFinished && session.correctCount == 2 && session.total == 2)
    }

    @Test func orderIsNeverShownSolved() {
        for seed in UInt64(0)..<200 {
            let shown = QuizSession(questions: [Self.order], seed: seed).displayOrder(for: "q")
            #expect(shown != ["1", "2", "3"] && shown.sorted() == ["1", "2", "3"])
        }
    }

    @Test func sameSeedSameOrder() {
        func shown(_ seed: UInt64) -> [String] { QuizSession(questions: [Self.multiple], seed: seed).displayOrder(for: "q") }
        #expect(shown(7) == shown(7))
        #expect(Set((0..<20).map(shown)).count > 1, "different seeds should shuffle differently")
    }
}
