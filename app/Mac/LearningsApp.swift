import AppKit
import LearningsCore
import LearningsEngine
import LearningsUI
import SampleTopic
import SwiftUI

@main struct LearningsApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var model: AppModel
    @State private var research: ResearchModel
    @State private var isAdding = false
    @AppStorage("readingScale") private var readingScale = 1.0

    init() {
        let model = AppModel(roots: [SampleTopic.root], supportFolder: Self.supportFolder)
        // Tests pass `--fake-claude` with a folder of answers, and then keep their own settings too.
        let recorded = Self.argument("--fake-claude").map { RecordedClaude(folder: $0) }
        let research = ResearchModel(topicsFolder: model.topicsFolder, settings: recorded == nil ? .load() : EngineSettings(), claude: recorded)
        research.onChange = { await model.reload(topic: $0) }
        if recorded == nil { research.onSettings = { $0.save() } }
        (_model, _research) = (State(initialValue: model), State(initialValue: research))
        delegate.research = research
    }

    var body: some Scene {
        Window("Learnings", id: "main") {
            NavigationSplitView {
                SidebarView(model: model, research: research) { isAdding = true }
                    .navigationSplitViewColumnWidth(min: 220, ideal: 260, max: 360)
            } detail: {
                switch model.place {
                case .research(let id): ResearchView(topic: id, app: model, research: research).id(id)
                case .coverage(let id): CoverageView(topic: id, app: model, research: research).id(id)
                case .lesson, nil: ReaderView(model: model, research: research)
                }
            }
            .sheet(isPresented: $isAdding) {
                AddTopicView { title, focus in
                    switch await research.add(title: title, focus: focus, known: model.topics) {
                    case .invalid(let problem): return problem
                    case .started(let id), .exists(let id):
                        model.place = .research(id)
                        isAdding = false
                        return nil
                    }
                } cancel: { isAdding = false }
            }
            .environment(\.readingScale, readingScale)
            .tint(Color.appAccent)
            .frame(minWidth: 900, minHeight: 600)
            .task {
                await model.start()
                await research.start()
            }
        }
        .defaultSize(width: 1180, height: 820)
        .commands {
            CommandGroup(replacing: .newItem) { Button("New Topic…") { isAdding = true }.keyboardShortcut("n") }
            CommandGroup(before: .toolbar) {
                Button("Bigger Text") { resize(by: 0.1) }.keyboardShortcut("+").disabled(readingScale > 1.45)
                Button("Smaller Text") { resize(by: -0.1) }.keyboardShortcut("-").disabled(readingScale < 0.95)
                Button("Actual Size") { readingScale = 1 }.keyboardShortcut("0")
                Divider()
            }
            CommandMenu("Lesson") {
                let next = model.selection.flatMap(model.nextLesson), previous = model.selection.flatMap(model.previousLesson)
                Button("Next Lesson") { model.selection = next }.keyboardShortcut("]").disabled(next == nil)
                Button("Previous Lesson") { model.selection = previous }.keyboardShortcut("[").disabled(previous == nil)
            }
        }

        Settings { SettingsView(research: research) }
    }

    private func resize(by step: Double) {
        readingScale = min(1.5, max(0.9, ((readingScale + step) * 10).rounded() / 10))
    }

    /// Tests pass `--support-dir` so they never touch real progress.
    private static var supportFolder: URL { argument("--support-dir") ?? URL.applicationSupportDirectory.appending(path: "Learnings") }

    private static func argument(_ name: String) -> URL? {
        let arguments = CommandLine.arguments
        guard let flag = arguments.firstIndex(of: name), arguments.indices.contains(flag + 1) else { return nil }
        return URL(filePath: arguments[flag + 1])
    }
}

/// Ends Claude's runs before the app closes, so none of them goes on unseen.
@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    var research: ResearchModel?

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let research, research.snapshots.values.contains(where: { !$0.running.isEmpty }) else { return .terminateNow }
        Task {
            await research.stop()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}
