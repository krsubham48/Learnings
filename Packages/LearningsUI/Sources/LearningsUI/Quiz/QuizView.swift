import LearningsCore
import SwiftUI

/// A lesson's quiz, one question at a time.
public struct QuizView: View {
    @State private var model: QuizModel
    private let onFinish: (_ correct: Int, _ total: Int) -> Void

    public init(questions: [Question], onFinish: @escaping (_ correct: Int, _ total: Int) -> Void) {
        self.init(model: QuizModel(questions: questions), onFinish: onFinish)
    }

    init(model: QuizModel, onFinish: @escaping (_ correct: Int, _ total: Int) -> Void) {
        _model = State(initialValue: model)
        self.onFinish = onFinish
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let question = model.question {
                Text("\(model.session.index + 1) of \(model.session.total)")
                    .reading(.small).monospacedDigit().foregroundStyle(.secondary)
                    .accessibilityIdentifier("quiz-position")
                InlineText(question.prompt, size: 16).fontWeight(.semibold)
                QuestionView(question: question, model: model).id(question.id)
                if let grade = model.grade { GradeView(grade: grade) }
                action
            } else {
                finished
            }
        }
        .padding(VisualMetrics.quizPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(.page)
        .onAppear { model.onFinish = onFinish }
    }

    private var action: some View {
        Button(model.grade == nil ? "Check" : "Next") {
            model.grade == nil ? model.check() : model.next()
        }
        .buttonStyle(.borderedProminent)
        .tint(Color.appAccent)
        .controlSize(.large)
        .keyboardShortcut(.defaultAction)
        .disabled(model.grade == nil && !model.canCheck)
        .accessibilityIdentifier("quiz-action")
    }

    private var finished: some View {
        let passed = model.session.correctCount >= model.needed
        return VStack(alignment: .leading, spacing: 10) {
            Label("\(model.session.correctCount) of \(model.session.total) right", systemImage: passed ? "checkmark.seal.fill" : "arrow.counterclockwise")
                .reading(.heading)
                .foregroundStyle(passed ? Tone.success.color : Color.primary)
            InlineText(passed
                ? "You passed. This lesson is done once you have read it."
                : "You need \(model.needed) of \(model.session.total) to finish this lesson. Your best attempt counts.")
            Button("Try again") { model.restart() }
                .controlSize(.large)
        }
    }
}

private struct GradeView: View {
    var grade: Grade

    var body: some View {
        let tone = grade.correct ? Tone.success : .danger
        VStack(alignment: .leading, spacing: 6) {
            Label(grade.correct ? "Correct" : "Not quite", systemImage: grade.correct ? "checkmark.circle.fill" : "xmark.circle.fill")
                .reading(.body).fontWeight(.semibold)
                .foregroundStyle(tone.color)
            InlineText(grade.explanation)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(tone.color.opacity(0.07), border: tone.color.opacity(0.3))
        .accessibilityElement(children: .combine)
    }
}
