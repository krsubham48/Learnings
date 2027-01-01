import Foundation

public enum Answer: Equatable, Sendable {
    case choice(String)
    case choices(Set<String>)
    case order([String])
    /// Left id to the id of the pair whose right side was chosen.
    case match([String: String])
    case text(String)
    case tapped(String)
}

public struct Grade: Equatable, Sendable {
    public var correct: Bool
    public var explanation: String
    /// Why each option is right or wrong, by option or element id.
    public var optionNotes: [String: String]
}

public func grade(_ question: Question, _ answer: Answer) -> Grade {
    var notes = Dictionary(question.body.options.map { ($0.id, $0.explanation) }, uniquingKeysWith: { first, _ in first })
    let correct: Bool
    switch (question.body, answer) {
    case (.single(let options), .choice(let id)), (.predict(_, let options), .choice(let id)), (.diagnose(_, let options), .choice(let id)):
        correct = options.contains { $0.id == id && $0.correct }
    case (.multiple(let options), .choices(let ids)):
        correct = ids == Set(options.filter(\.correct).map(\.id))
    case (.order(let items), .order(let ids)):
        correct = ids == items.map(\.id)
    case (.match(let pairs), .match(let chosen)):
        correct = pairs.allSatisfy { pair in pairs.first { $0.id == chosen[pair.id] }?.right == pair.right }
    case (.complete(_, let accepted), .text(let text)):
        correct = accepted.map(tidied).contains(tidied(text))
    case (.tapDiagram(_, let ids, let elementNotes), .tapped(let id)):
        correct = ids.contains(id)
        notes = elementNotes
    default:
        correct = false
    }
    return Grade(correct: correct, explanation: question.explanation, optionNotes: notes)
}

private func tidied(_ text: String) -> String {
    text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
}

/// One attempt at a lesson's quiz. Only the first answer to each question counts.
public struct QuizSession: Sendable {
    public let questions: [Question]
    public private(set) var index = 0
    private var grades: [String: Grade] = [:]
    private let orders: [String: [String]]

    public init(questions: [Question], seed: UInt64) {
        self.questions = questions
        var generator = SplitMix64(state: seed)
        var orders: [String: [String]] = [:]
        for question in questions { orders[question.id] = Self.shuffled(question.body, using: &generator) }
        self.orders = orders
    }

    public var total: Int { questions.count }
    public var isFinished: Bool { index >= questions.count }
    public var correctCount: Int { grades.values.count(where: \.correct) }

    /// Ids in the order to show them. For a matching question these are the right-hand sides.
    public func displayOrder(for questionID: String) -> [String] { orders[questionID] ?? [] }

    @discardableResult
    public mutating func submit(_ answer: Answer) -> Grade {
        let question = questions[index]
        if let first = grades[question.id] { return first }
        let result = grade(question, answer)
        grades[question.id] = result
        return result
    }

    public mutating func advance() {
        guard !isFinished, grades[questions[index].id] != nil else { return }
        index += 1
    }

    private static func shuffled(_ body: QuestionBody, using generator: inout SplitMix64) -> [String] {
        switch body {
        case .order(let items):
            let solved = items.map(\.id)
            let shown = solved.shuffled(using: &generator)
            // Moving the first item to the end always breaks a solved order.
            return shown == solved ? Array(solved.dropFirst() + solved.prefix(1)) : shown
        case .match(let pairs):
            return pairs.map(\.id).shuffled(using: &generator)
        default:
            return body.options.map(\.id).shuffled(using: &generator)
        }
    }
}

/// A small repeatable random source, so an attempt keeps its order while it is on screen.
struct SplitMix64: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
