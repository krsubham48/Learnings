import LearningsCore
import LearningsEngine
import LearningsUI
import SwiftUI

struct SidebarView: View {
    @Bindable var model: AppModel
    var research: ResearchModel?
    var addTopic: () -> Void = {}
    /// What the person opened or closed. Everything else follows `isOpenAtFirst`.
    @State private var choices: [String: Bool] = [:]

    var body: some View {
        List(selection: $model.place) {
            // Topics that have no lessons to show yet.
            ForEach(newTopics, id: \.key) { id, snapshot in
                Section(snapshot.job.title) { researchRow(id, snapshot) }
            }
            ForEach(model.topics) { topic in
                Section {
                    if let snapshot = research?.snapshots[topic.id] { researchRow(topic.id, snapshot) }
                    if let problem = topic.problem {
                        Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
                    }
                    ForEach(topic.topic.levels) { level in
                        group("\(topic.id)/\(level.id.rawValue)", level.id.title, isOpenAtFirst: true) {
                            ForEach(level.modules) { module in
                                group("\(topic.id)/\(level.id.rawValue)/\(module.id)", module.title, isOpenAtFirst: isOpenAtFirst(module, in: topic)) {
                                    ForEach(module.lessons) { row($0, in: topic) }
                                }
                            }
                        }
                    }
                } header: {
                    HStack {
                        Text(topic.topic.title)
                        Spacer()
                        Text(model.fractionDone(of: topic), format: .percent.precision(.fractionLength(0))).monospacedDigit().padding(.trailing, 8)
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            if research != nil {
                Button("New Topic", systemImage: "plus", action: addTopic)
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("new-topic")
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.bar)
            }
        }
    }

    private var newTopics: [(key: String, value: ResearchSnapshot)] {
        let shown = Set(model.topics.map(\.id))
        return (research?.snapshots ?? [:]).filter { !shown.contains($0.key) }.sorted { $0.key < $1.key }
    }

    /// A short topic is open. Of a long one, only the module being read is.
    private func isOpenAtFirst(_ module: Module, in topic: LoadedTopic) -> Bool {
        topic.topic.lessons.count <= 12 || module.lessons.contains { model.selection == LessonKey(topic: topic.id, lesson: $0.id) }
    }

    private func researchRow(_ id: String, _ snapshot: ResearchSnapshot) -> some View {
        let isDone = snapshot.job.phase == .finished && snapshot.needsAttention.isEmpty
        return Label {
            Text(isDone ? "Coverage" : snapshot.headline).lineLimit(2)
        } icon: {
            Image(systemName: isDone ? "checklist" : snapshot.symbol).foregroundStyle(snapshot.isYourTurn ? Color.appAccent : .secondary)
        }
        .tag(isDone ? Place.coverage(id) : .research(id))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("research-\(id)")
    }

    private func group(_ id: String, _ title: String, isOpenAtFirst: Bool, @ViewBuilder content: @escaping () -> some View) -> some View {
        DisclosureGroup(isExpanded: Binding { choices[id] ?? isOpenAtFirst } set: { choices[id] = $0 }, content: content) {
            Text(title).lineLimit(2)
        }
    }

    private func row(_ lesson: LessonRef, in topic: LoadedTopic) -> some View {
        let key = LessonKey(topic: topic.id, lesson: lesson.id)
        let status = model.status(of: key)
        return Label {
            Text(lesson.title).lineLimit(2)
        } icon: {
            Image(systemName: status.symbol).foregroundStyle(status == .done ? Tone.success.color : .secondary)
        }
        .tag(Place.lesson(key))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(lesson.title), \(status.spoken)")
        .accessibilityIdentifier("lesson-\(lesson.id)")
    }
}

extension LessonStatus {
    fileprivate var symbol: String {
        switch self {
        case .notStarted: "circle"
        case .started: "circle.lefthalf.filled"
        case .done: "checkmark.circle.fill"
        }
    }

    fileprivate var spoken: String {
        switch self {
        case .notStarted: "not started"
        case .started: "started"
        case .done: "done"
        }
    }
}
