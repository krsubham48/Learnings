import LearningsCore
import LearningsEngine
import LearningsUI
import SwiftUI

/// The plan of a course, for checking and changing before anything is written.
struct SyllabusView: View {
    let topic: String
    let syllabus: Syllabus
    var research: ResearchModel
    @State private var addingTo: String?

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 28) {
            VStack(alignment: .leading, spacing: 8) {
                Text(summary)
                Text("Take out what you don't need and add what you miss. A star marks the essentials: with those alone you can use \(syllabus.title) for real work.").foregroundStyle(.secondary)
                sources
            }
            ForEach(LevelID.allCases, id: \.self) { level in
                let modules = syllabus.modules.filter { $0.level == level }
                if !modules.isEmpty {
                    Text(level.title).font(.title2.bold()).padding(.top, 8)
                    ForEach(modules) { section($0) }
                }
            }
        }
    }

    private var summary: String {
        let essential = syllabus.lessons.filter(\.essential)
        return "\(syllabus.lessons.count) lessons, \(hours(syllabus.lessons)). The \(essential.count) essential ones take \(hours(essential)). "
            + "All together teach \(syllabus.items.count { $0.leftOut != true }) things, taken from \(syllabus.sources.count) sources."
    }

    private func hours(_ lessons: [PlannedLesson]) -> String {
        let minutes = lessons.map(\.minutes).reduce(0, +)
        return minutes < 90 ? "\(minutes) minutes" : "about \((Double(minutes) / 60).rounded().formatted()) hours"
    }

    private var sources: some View {
        DisclosureGroup("Where it comes from") {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(syllabus.sources) { source in
                    let skipped = source.sections.filter(\.items.isEmpty)
                    VStack(alignment: .leading, spacing: 2) {
                        Link(source.title, destination: source.url)
                        Text([source.kind.text, source.version, "\(source.sections.count) sections read"].compactMap(\.self).joined(separator: " · ")).font(.callout).foregroundStyle(.secondary)
                        ForEach(skipped, id: \.title) { Text("Left out: \($0.title). \($0.skipped ?? "")").font(.callout).foregroundStyle(.secondary) }
                    }
                }
            }
            .padding(.top, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func section(_ module: PlannedModule) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(module.title).font(.headline)
                Spacer()
                Button("Add a lesson", systemImage: "plus") { addingTo = module.id }
                    .buttonStyle(.borderless)
                    .popover(isPresented: Binding { addingTo == module.id } set: { if !$0 { addingTo = nil } }, arrowEdge: .bottom) {
                        AddLessonView { title, goal in
                            addingTo = nil
                            research.edit(topic) { $0.add(title: title, goal: goal, to: module.id) }
                        }
                    }
            }
            .padding(.bottom, 6)
            ForEach(Array(module.lessons.enumerated()), id: \.element.id) { index, lesson in
                Divider()
                row(lesson, index, module)
            }
        }
    }

    private func row(_ lesson: PlannedLesson, _ index: Int, _ module: PlannedModule) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Button { research.edit(topic) { $0.setEssential(!lesson.essential, lesson: lesson.id) } } label: {
                Image(systemName: lesson.essential ? "star.fill" : "star").foregroundStyle(lesson.essential ? Color.appAccent : .secondary)
            }
            .help(lesson.essential ? "Essential" : "Make it essential")
            .accessibilityLabel("Essential")
            .accessibilityValue(lesson.essential ? "yes" : "no")
            VStack(alignment: .leading, spacing: 2) {
                Text(lesson.title).fontWeight(.medium)
                Text(lesson.goal).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            Text("\(lesson.minutes) min").font(.callout).monospacedDigit().foregroundStyle(.secondary)
            Menu {
                Button("Move up") { research.edit(topic) { $0.move(lesson: lesson.id, to: module.id, at: index - 1) } }.disabled(index == 0)
                Button("Move down") { research.edit(topic) { $0.move(lesson: lesson.id, to: module.id, at: index + 1) } }.disabled(index == module.lessons.count - 1)
                Menu("Move to") {
                    ForEach(syllabus.modules.filter { $0.id != module.id }) { other in
                        Button(other.title) { research.edit(topic) { $0.move(lesson: lesson.id, to: other.id, at: other.lessons.count) } }
                    }
                }
            } label: {
                Image(systemName: "arrow.up.arrow.down").foregroundStyle(.secondary)
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Move")
            .accessibilityLabel("Move \(lesson.title)")
            Button { research.edit(topic) { $0.remove(lesson: lesson.id) } } label: { Image(systemName: "trash") }
                .help("Take it out")
                .accessibilityLabel("Take out \(lesson.title)")
        }
        .buttonStyle(.borderless)
        .padding(.vertical, 9)
    }
}

private struct AddLessonView: View {
    var add: (_ title: String, _ goal: String) -> Void
    @State private var title = ""
    @State private var goal = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Title", text: $title, prompt: Text("Title"))
            TextField("Goal", text: $goal, prompt: Text("What you want to be able to do afterwards"), axis: .vertical).lineLimit(2...4)
            HStack {
                Spacer()
                Button("Add") { add(title, goal) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(title.allSatisfy(\.isWhitespace) || goal.allSatisfy(\.isWhitespace))
            }
        }
        .textFieldStyle(.roundedBorder)
        .padding(16)
        .frame(width: 340)
    }
}

extension SourceKind {
    var text: String {
        switch self {
        case .official: "Official"
        case .standard: "Standard"
        case .exam: "Exam outline"
        case .book: "Book"
        case .course: "Course"
        case .other: "Other"
        }
    }
}
