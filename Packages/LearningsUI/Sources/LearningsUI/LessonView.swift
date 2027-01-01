import LearningsCore
import Observation
import SwiftUI

public enum PageKey: Sendable { case left, right, space }

/// Everything on a lesson page that moves or remembers: its visuals and its quiz.
@MainActor @Observable public final class LessonPageModel {
    public let lesson: Lesson
    public let ref: LessonRef
    /// One player per visual, by block id.
    public let players: [String: VisualPlayerModel]
    /// The visual that the keyboard controls.
    public var activeVisual: String?
    /// While the person types, keys belong to the text field.
    public var isTyping = false
    let quiz: QuizModel
    /// Called once, when the lesson has been read.
    @ObservationIgnored public var onRead: (() -> Void)?
    /// Called with the number of right answers and of questions.
    @ObservationIgnored public var onQuizFinished: ((Int, Int) -> Void)?

    @ObservationIgnored private var wasRead = false
    @ObservationIgnored private let visualOrder: [String]
    @ObservationIgnored private var inView: Set<String> = []
    @ObservationIgnored private var touched: String?

    public init(lesson: Lesson, ref: LessonRef, narrator: any Narrating) {
        self.lesson = lesson
        self.ref = ref
        quiz = QuizModel(questions: lesson.quiz)
        var players: [String: VisualPlayerModel] = [:]
        var order: [String] = []
        let narration = NarrationSetting()
        for block in lesson.readingBlocks {
            guard case .visual(let visual) = block.content, players[block.id] == nil else { continue }
            players[block.id] = VisualPlayerModel(visual: visual, narrator: narrator, narration: narration)
            order.append(block.id)
        }
        self.players = players
        visualOrder = order
        for (id, player) in players {
            player.onPlay = { [weak self] in
                guard let self else { return }
                for (other, model) in self.players where other != id { model.stop() }
            }
        }
    }

    /// Returns false when the key was not used, so it can do its normal job.
    public func handle(_ key: PageKey) -> Bool {
        guard !isTyping, let player = activeVisual.flatMap({ players[$0] }) else { return false }
        switch key {
        case .left: player.previous()
        case .right: player.next()
        case .space: player.toggle()
        }
        return true
    }

    /// Reaching the quiz means the lesson above it has been read.
    func reachedQuiz() {
        guard !wasRead else { return }
        wasRead = true
        onRead?()
    }

    func quizFinished(correct: Int, total: Int) {
        reachedQuiz()
        onQuizFinished?(correct, total)
    }

    public func stopAll() {
        for player in players.values { player.stop() }
    }

    func visual(_ id: String, isInView: Bool) {
        if isInView { inView.insert(id) } else { inView.remove(id) }
        pickActive()
    }

    /// Nothing of the visual is on screen any more.
    func visualLeft(_ id: String) {
        inView.remove(id)
        if touched == id { touched = nil }
        pickActive()
    }

    /// The last visual clicked has the keys until it leaves the screen, even when only part of it shows.
    func touch(_ id: String) {
        touched = id
        pickActive()
    }

    private func pickActive() {
        activeVisual = touched ?? visualOrder.first(where: inView.contains)
    }
}

/// A whole lesson, from its point to its sources. Put it inside a scroll view.
public struct LessonView: View {
    private let model: LessonPageModel
    private let breadcrumb: String
    private let mediaFolder: URL?

    public init(model: LessonPageModel, breadcrumb: String, mediaFolder: URL?) {
        self.model = model
        self.breadcrumb = breadcrumb
        self.mediaFolder = mediaFolder
    }

    public var body: some View {
        let lesson = model.lesson
        VStack(alignment: .leading, spacing: 48) {
            header
            section("Why it exists", lesson.why)
            section("How it works", lesson.how)
            section("Worked example", lesson.example)
            section("What goes wrong", lesson.pitfalls)
            if !lesson.deeper.isEmpty { deeper }
            if !lesson.quiz.isEmpty { quiz }
            sources
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    Text(breadcrumb)
                    Label("\(model.ref.minutes) min", systemImage: "clock")
                }
                .reading(.small)
                .foregroundStyle(.secondary)
                Text(model.ref.title)
                    .reading(.title)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("lesson-title")
            }
            InlineText(model.lesson.point, size: 18)
            if !model.lesson.outcomes.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("You'll be able to").reading(.small).fontWeight(.semibold).foregroundStyle(.secondary)
                    ForEach(model.lesson.outcomes, id: \.self) { outcome in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Image(systemName: "arrow.right").reading(.small).foregroundStyle(Color.appAccent).accessibilityHidden(true)
                            InlineText(outcome)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private func section(_ title: String, _ blocks: [Block]) -> some View {
        if !blocks.isEmpty {
            VStack(alignment: .leading, spacing: 20) {
                Text(title).reading(.section).accessibilityAddTraits(.isHeader)
                ForEach(blocks) { self.block($0) }
            }
        }
    }

    @ViewBuilder private func block(_ block: Block) -> some View {
        if let player = model.players[block.id] {
            VStack(spacing: 0) {
                Divider()
                VisualPlayerView(model: player)
                Divider()
            }
            .contentShape(.rect)
            .simultaneousGesture(TapGesture().onEnded { model.touch(block.id) })
            .onScrollVisibilityChange(threshold: 0.6) { model.visual(block.id, isInView: $0) }
            .onScrollVisibilityChange(threshold: 0.01) { if !$0 { model.visualLeft(block.id) } }
            .onDisappear { model.visualLeft(block.id) }
        } else {
            BlockView(block, mediaFolder: mediaFolder)
        }
    }

    private var deeper: some View {
        Fold(title: "Go deeper", style: .section, spacing: 20) {
            ForEach(model.lesson.deeper) { block($0) }
        }
    }

    private var quiz: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Check yourself")
                .reading(.section)
                .accessibilityAddTraits(.isHeader)
                .onScrollVisibilityChange(threshold: 0.5) { if $0 { model.reachedQuiz() } }
            QuizView(model: model.quiz, onFinish: model.quizFinished)
        }
    }

    private var sources: some View {
        Fold(title: "Sources (\(model.lesson.sources.count))", style: .heading, spacing: 12) {
            ForEach(model.lesson.sources) { source in
                VStack(alignment: .leading, spacing: 2) {
                    WebLink(title: source.title, url: source.url).reading(.body)
                    Text([source.version, "checked \(source.checked)"].compactMap(\.self).joined(separator: ", "))
                        .reading(.small).foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// A part of the page that opens with a click on its title.
private struct Fold<Content: View>: View {
    var title: String
    var style: ReadingStyle
    var spacing: CGFloat
    @ViewBuilder var content: Content
    @State private var isOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            Button {
                withAnimation(.snappy) { isOpen.toggle() }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "chevron.right").rotationEffect(.degrees(isOpen ? 90 : 0)).foregroundStyle(Color.appAccent)
                    Text(title)
                    Spacer(minLength: 0)
                }
                .reading(style)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityValue(isOpen ? "Open" : "Closed")
            if isOpen { content }
        }
    }
}
