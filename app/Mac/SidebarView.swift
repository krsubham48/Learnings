import LearningsCore
import LearningsUI
import SwiftUI

struct SidebarView: View {
    @Bindable var model: AppModel
    @State private var closed: Set<String> = []

    var body: some View {
        List(selection: $model.place) {
            ForEach(model.topics) { topic in
                Section {
                    if let problem = topic.problem {
                        Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
                    }
                    ForEach(topic.topic.levels) { level in
                        group("\(topic.id)/\(level.id.rawValue)", level.id.title) {
                            ForEach(level.modules) { module in
                                group("\(topic.id)/\(level.id.rawValue)/\(module.id)", module.title) {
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
    }

    private func group(_ id: String, _ title: String, @ViewBuilder content: @escaping () -> some View) -> some View {
        DisclosureGroup(isExpanded: Binding { !closed.contains(id) } set: { isOpen in
            if isOpen { closed.remove(id) } else { closed.insert(id) }
        }, content: content) {
            Text(title)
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
