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

    @ObservationIgnored private let visualOrder: [String]
    @ObservationIgnored private var inView: Set<String> = []
    @ObservationIgnored private var touched: String?

    public init(lesson: Lesson, ref: LessonRef, narrator: any Narrating) {
        self.lesson = lesson
        self.ref = ref
        quiz = QuizModel(questions: lesson.quiz)
        var players: [String: VisualPlayerModel] = [:]
        var order: [String] = []
        for block in lesson.readingBlocks {
            guard case .visual(let visual) = block.content, players[block.id] == nil else { continue }
            players[block.id] = VisualPlayerModel(visual: visual, narrator: narrator)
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

    public func stopAll() {
        for player in players.values { player.stop() }
    }

    func visual(_ id: String, isInView: Bool) {
        if isInView { inView.insert(id) } else { inView.remove(id) }
        pickActive()
    }

    func touch(_ id: String) {
        touched = id
        pickActive()
    }

    private func pickActive() {
        if let touched, inView.contains(touched) {
            activeVisual = touched
        } else {
            activeVisual = visualOrder.first(where: inView.contains)
        }
    }
}

/// A whole lesson, from its point to its sources. Put it inside a scroll view.
public struct LessonView: View {
    private let model: LessonPageModel
    private let breadcrumb: String
    private let mediaFolder: URL?
    private let onRead: () -> Void
    private let onQuizFinished: (Int, Int) -> Void
    @State private var isDeeperOpen = false
    @State private var wasRead = false

    public init(
        model: LessonPageModel, breadcrumb: String, mediaFolder: URL?,
        onRead: @escaping () -> Void, onQuizFinished: @escaping (Int, Int) -> Void
    ) {
        self.model = model
        self.breadcrumb = breadcrumb
        self.mediaFolder = mediaFolder
        self.onRead = onRead
        self.onQuizFinished = onQuizFinished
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
        } else {
            BlockView(block, mediaFolder: mediaFolder)
        }
    }

    private var deeper: some View {
        VStack(alignment: .leading, spacing: 20) {
            Button {
                withAnimation(.snappy) { isDeeperOpen.toggle() }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "chevron.right").rotationEffect(.degrees(isDeeperOpen ? 90 : 0)).foregroundStyle(Color.appAccent)
                    Text("Go deeper")
                    Spacer(minLength: 0)
                }
                .reading(.section)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityValue(isDeeperOpen ? "Open" : "Closed")
            if isDeeperOpen {
                ForEach(model.lesson.deeper) { block($0) }
            }
        }
    }

    private var quiz: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Check yourself")
                .reading(.section)
                .accessibilityAddTraits(.isHeader)
                // Reaching the quiz means the lesson above it has been read.
                .onScrollVisibilityChange(threshold: 0.5) { isVisible in
                    guard isVisible, !wasRead else { return }
                    wasRead = true
                    onRead()
                }
            QuizView(model: model.quiz, onFinish: onQuizFinished)
        }
    }

    private var sources: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Sources").reading(.heading).accessibilityAddTraits(.isHeader)
            ForEach(model.lesson.sources) { source in
                VStack(alignment: .leading, spacing: 2) {
                    Link(source.title, destination: source.url).reading(.body).foregroundStyle(Color.appAccent)
                    Text([source.version, "checked \(source.checked)"].compactMap(\.self).joined(separator: ", "))
                        .reading(.small).foregroundStyle(.secondary)
                }
            }
        }
    }
}
