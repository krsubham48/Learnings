import Foundation
import LearningsCore
import Observation

/// One attempt at a quiz: the answer being put together, and how it was graded.
@MainActor @Observable final class QuizModel {
    private(set) var session: QuizSession
    private(set) var grade: Grade?
    var answer: Answer?
    @ObservationIgnored var onFinish: ((_ correct: Int, _ total: Int) -> Void)?

    init(questions: [Question], seed: UInt64 = .random(in: .min ... .max)) {
        session = QuizSession(questions: questions, seed: seed)
        prepare()
    }

    var question: Question? { session.isFinished ? nil : session.questions[session.index] }
    var order: [String] { question.map { session.displayOrder(for: $0.id) } ?? [] }
    var needed: Int { Int((Double(session.total) * ProgressSummary.passingScore).rounded(.up)) }

    var canCheck: Bool {
        guard grade == nil, let question, let answer else { return false }
        return switch answer {
        case .choices(let ids): !ids.isEmpty
        case .text(let text): !text.allSatisfy(\.isWhitespace)
        case .match(let chosen): if case .match(let pairs) = question.body { pairs.allSatisfy { chosen[$0.id] != nil } } else { false }
        case .choice, .order, .tapped: true
        }
    }

    /// Ignored once the question has been graded.
    func choose(_ answer: Answer) {
        if grade == nil { self.answer = answer }
    }

    func check() {
        guard canCheck, let answer else { return }
        grade = session.submit(answer)
    }

    func next() {
        guard grade != nil else { return }
        session.advance()
        prepare()
        if session.isFinished { onFinish?(session.correctCount, session.total) }
    }

    func restart() {
        session = QuizSession(questions: session.questions, seed: .random(in: .min ... .max))
        prepare()
    }

    private func prepare() {
        grade = nil
        answer = nil
        if let question, case .order = question.body { answer = .order(order) }
    }
}
