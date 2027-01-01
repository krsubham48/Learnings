@testable import LearningsCore
import SwiftUI
import Testing
@testable import LearningsUI

@MainActor @Suite struct QuizViewTests {
    nonisolated static let questions = Gallery.lesson("gallery-blocks").quiz + Gallery.lesson("gallery-visuals").quiz

    static func answer(_ question: Question, right: Bool) -> Answer {
        switch question.body {
        case .single(let options), .predict(_, let options), .diagnose(_, let options):
            .choice(options.first { $0.correct == right }!.id)
        case .multiple(let options): .choices(Set(options.filter { $0.correct == right }.map(\.id)))
        case .order(let items): .order(right ? items.map(\.id) : items.map(\.id).reversed())
        case .match(let pairs): .match(Dictionary(uniqueKeysWithValues: pairs.map { ($0.id, right ? $0.id : pairs[0].id) }))
        case .complete(_, let accepted): .text(right ? accepted[0] : "docker ps")
        case .tapDiagram(_, let correct, let notes): .tapped(right ? correct[0] : notes.keys.sorted()[0])
        }
    }

    @Test(arguments: questions.map(\.id), [361, 680] as [CGFloat])
    func questionRendersBeforeAndAfterAnswering(id: String, width: CGFloat) throws {
        let question = Self.questions.first { $0.id == id }!
        var heights: [CGFloat] = []
        for (name, right) in [("before", nil), ("right", true), ("wrong", false)] as [(String, Bool?)] {
            let model = QuizModel(questions: [question], seed: 3)
            if let right {
                model.answer = Self.answer(question, right: right)
                model.check()
                #expect(model.grade?.correct == right)
            }
            let shot = try snapshot(QuizView(model: model) { _, _ in }, "quiz-\(question.body.typeName)-\(name)", width: width)[.light]!
            #expect(shot.size.width <= width)
            heights.append(shot.size.height)
        }
        #expect(heights[1] > heights[0], "the explanation should appear")
    }

    @Test func checkNeedsACompleteAnswer() {
        for question in Self.questions {
            let model = QuizModel(questions: [question], seed: 3)
            // An order question always has an order to check; everything else needs input first.
            #expect(model.canCheck == (question.body.typeName == "order"), "\(question.id)")
            model.answer = Self.answer(question, right: false)
            #expect(model.canCheck, "\(question.id)")
        }
        let match = QuizModel(questions: [Self.questions.first { $0.body.typeName == "match" }!], seed: 3)
        match.answer = .match(["from": "from"])
        #expect(!match.canCheck, "two rows are still empty")
        let text = QuizModel(questions: [Self.questions.first { $0.body.typeName == "complete" }!], seed: 3)
        text.answer = .text("   ")
        #expect(!text.canCheck)
    }

    @Test func finishingReportsTheScoreOnce() {
        var reports: [String] = []
        let model = QuizModel(questions: Array(Self.questions.prefix(3)), seed: 3)
        model.onFinish = { reports.append("\($0)/\($1)") }
        for (index, question) in Self.questions.prefix(3).enumerated() {
            model.answer = Self.answer(question, right: index != 1)
            model.check()
            model.next()
        }
        #expect(model.session.isFinished)
        #expect(reports == ["2/3"])
        model.next()
        #expect(reports == ["2/3"])
    }

    @Test func answerCantChangeAfterChecking() {
        let model = QuizModel(questions: [Self.questions[0]], seed: 3)
        model.answer = Self.answer(Self.questions[0], right: false)
        model.check()
        model.choose(.choice("a"))
        #expect(model.answer == Self.answer(Self.questions[0], right: false))
    }

    @Test func tryAgainStartsClean() throws {
        let model = QuizModel(questions: [Self.questions[0]], seed: 3)
        model.answer = Self.answer(Self.questions[0], right: false)
        model.check()
        model.next()
        _ = try snapshot(QuizView(model: model) { _, _ in }, "quiz-finished", width: 680)
        model.restart()
        #expect(model.session.index == 0 && model.session.correctCount == 0 && model.grade == nil && !model.canCheck)
    }
}
