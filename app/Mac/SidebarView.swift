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
            ForEach(entries) { entry in
                Section {
                    if let snapshot = entry.research { researchRow(entry.id, snapshot) }
                    if let topic = entry.topic { lessons(topic) }
                } header: {
                    HStack {
                        Text(entry.title)
                        Spacer()
                        if let topic = entry.topic { Text(model.fractionDone(of: topic), format: .percent.precision(.fractionLength(0))).monospacedDigit().padding(.trailing, 8) }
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

    /// A topic that is being researched, can be read, or both.
    struct Entry: Identifiable {
        var id: String
        var title: String
        var research: ResearchSnapshot?
        var topic: LoadedTopic?
    }

    /// One list, so that a topic stays where it is when its first lesson arrives.
    var entries: [Entry] {
        let snapshots = research?.snapshots ?? [:], shown = Set(model.topics.map(\.id))
        let known = model.topics.map { Entry(id: $0.id, title: $0.topic.title, research: snapshots[$0.id], topic: $0) }
        let new = snapshots.filter { !shown.contains($0.key) }.map { Entry(id: $0.key, title: $0.value.job.title, research: $0.value) }
        return (known + new).sorted {
            let order = $0.title.localizedStandardCompare($1.title)
            return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
        }
    }

    @ViewBuilder private func lessons(_ topic: LoadedTopic) -> some View {
        if let problem = topic.problem { Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.secondary) }
        ForEach(topic.topic.levels) { level in
            group("\(topic.id)/\(level.id.rawValue)", level.id.title, isOpenAtFirst: true) {
                ForEach(level.modules) { module in
                    group("\(topic.id)/\(level.id.rawValue)/\(module.id)", module.title, isOpenAtFirst: isOpenAtFirst(module, in: topic)) {
                        ForEach(module.lessons) { row($0, in: topic) }
                    }
                }
            }
        }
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
