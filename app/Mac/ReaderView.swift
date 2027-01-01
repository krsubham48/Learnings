import AppKit
import LearningsCore
import LearningsEngine
import LearningsUI
import SwiftUI

struct ReaderView: View {
    var model: AppModel
    var research: ResearchModel?
    @State private var isReporting = false

    var body: some View {
        VStack(spacing: 0) {
            if let problem = model.saveProblem {
                Label(problem, systemImage: "exclamationmark.triangle.fill")
                    .padding(10)
                    .frame(maxWidth: .infinity)
                    .background(Tone.danger.color.opacity(0.15))
            }
            if let key = model.selection {
                lesson(key).id(key)
            } else {
                ContentUnavailableView("Choose a lesson", systemImage: "book")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.page)
        .background { PageKeys(model: model) }
    }

    @ViewBuilder private func lesson(_ key: LessonKey) -> some View {
        let title = model.ref(of: key)?.title ?? "This lesson"
        switch model.state(of: key) {
        case .ready:
            if let page = model.page { reader(key, page) }
        case .missing:
            ContentUnavailableView {
                Label(title, systemImage: "hourglass")
            } description: {
                Text("This lesson hasn't been written yet.")
            } actions: {
                if research?.snapshots[key.topic] != nil { Button("Show the research") { model.place = .research(key.topic) } }
            }
        case .broken(let reason):
            ContentUnavailableView(title, systemImage: "exclamationmark.triangle", description: Text("This lesson can't be opened. \(reason)"))
        }
    }

    private func reader(_ key: LessonKey, _ page: LessonPageModel) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 40) {
                ForEach(model.unmetPrerequisites(of: key)) { lesson in
                    HStack(spacing: 6) {
                        Text("Builds on:").foregroundStyle(.secondary)
                        Button(lesson.title) { model.selection = LessonKey(topic: key.topic, lesson: lesson.id) }
                            .buttonStyle(.link)
                    }
                }
                if model.hasNewVersion {
                    HStack {
                        Label("This lesson was just rewritten.", systemImage: "sparkles")
                        Spacer()
                        Button("Show the new version") { model.showNewVersion() }
                    }
                    .padding(14)
                    .background(Color.surface, in: .rect(cornerRadius: 10))
                }
                attention(model.attention(for: key))
                LessonView(model: page, breadcrumb: breadcrumb(key), mediaFolder: model.topic(of: key)?.mediaFolder)
                footer(key)
            }
            .frame(maxWidth: 680)
            .padding(.horizontal, 32)
            .padding(.vertical, 36)
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder private func attention(_ issues: [String]) -> some View {
        if !issues.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Label("This lesson needs attention. Parts of it may be missing or wrong.", systemImage: "exclamationmark.triangle.fill")
                    .fontWeight(.semibold)
                ForEach(issues.prefix(3), id: \.self) { Text($0).foregroundStyle(.secondary) }
                if issues.count > 3 { Text("And \(issues.count - 3) more.").foregroundStyle(.secondary) }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Tone.danger.color.opacity(0.12), in: .rect(cornerRadius: 10))
            .accessibilityIdentifier("lesson-attention")
        }
    }

    private func footer(_ key: LessonKey) -> some View {
        let isDone = model.status(of: key) == .done
        return VStack(spacing: 20) {
            Divider()
            HStack {
                Button(isDone ? "Mark as not done" : "Mark as done", systemImage: isDone ? "arrow.uturn.backward" : "checkmark") {
                    model.record(isDone ? .markedNotDone : .markedDone)
                }
                .accessibilityIdentifier("mark-done")
                reportButton(key)
                Spacer()
                if let next = model.nextLesson(after: key) {
                    Button { model.selection = next } label: {
                        Label("Next lesson", systemImage: "arrow.right").labelStyle(.titleAndIcon)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .controlSize(.large)
        }
    }

    /// Only for lessons Claude wrote. The sample can't be researched again.
    @ViewBuilder private func reportButton(_ key: LessonKey) -> some View {
        if let research, let job = research.snapshots[key.topic]?.job {
            if job.lessons[key.lesson]?.request != nil, job.step(key.lesson) != .needsAttention {
                Label("Claude will look into your report", systemImage: "clock").foregroundStyle(.secondary)
            } else {
                Button("Report a problem…", systemImage: "flag") { isReporting = true }
                    .accessibilityIdentifier("report-problem")
                    .popover(isPresented: $isReporting, arrowEdge: .top) {
                        ReportView { problem in
                            isReporting = false
                            Task { await research.report(problem, lesson: key) }
                        }
                    }
            }
        }
    }

    private func breadcrumb(_ key: LessonKey) -> String {
        guard let topic = model.topic(of: key)?.topic else { return "" }
        for level in topic.levels {
            for module in level.modules where module.lessons.contains(where: { $0.id == key.lesson }) {
                return "\(topic.title) › \(level.id.title) › \(module.title)"
            }
        }
        return topic.title
    }
}

/// Sends the arrow keys and Space to the visual on screen, wherever the focus is, unless the person is typing.
private struct PageKeys: NSViewRepresentable {
    var model: AppModel

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak view, model] event in
            let isUsed = MainActor.assumeIsolated {
                guard let window = view?.window, event.window === window else { return false }
                return Self.handle(event.keyCode, event.modifierFlags, window, model)
            }
            return isUsed ? nil : event
        }
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator() }

    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) {
        if let monitor = coordinator.monitor { NSEvent.removeMonitor(monitor) }
        coordinator.monitor = nil
    }

    final class Coordinator {
        var monitor: Any?
    }

    private static func handle(_ code: UInt16, _ modifiers: NSEvent.ModifierFlags, _ window: NSWindow, _ model: AppModel) -> Bool {
        guard let page = model.page, modifiers.isDisjoint(with: [.command, .option, .control, .shift]) else { return false }
        page.isTyping = window.firstResponder is NSText
        switch code {
        case 123: return page.handle(.left)
        case 124: return page.handle(.right)
        // With full keyboard access, Space presses the focused button, so leave it alone.
        case 49 where !NSApp.isFullKeyboardAccessEnabled: return page.handle(.space)
        default: return false
        }
    }
}
