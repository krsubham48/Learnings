import LearningsCore
import LearningsUI
import SampleTopic
import SwiftUI

@main struct LearningsApp: App {
    @State private var model = AppModel(roots: [SampleTopic.root], supportFolder: Self.supportFolder)
    @AppStorage("readingScale") private var readingScale = 1.0

    var body: some Scene {
        Window("Learnings", id: "main") {
            NavigationSplitView {
                SidebarView(model: model)
                    .navigationSplitViewColumnWidth(min: 220, ideal: 260, max: 360)
            } detail: {
                ReaderView(model: model)
            }
            .environment(\.readingScale, readingScale)
            .tint(Color.appAccent)
            .frame(minWidth: 900, minHeight: 600)
            .task { await model.start() }
        }
        .defaultSize(width: 1180, height: 820)
        .commands {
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
    }

    private func resize(by step: Double) {
        readingScale = min(1.5, max(0.9, ((readingScale + step) * 10).rounded() / 10))
    }

    /// Tests pass `--support-dir` so they never touch real progress.
    private static var supportFolder: URL {
        let arguments = CommandLine.arguments
        if let flag = arguments.firstIndex(of: "--support-dir"), arguments.indices.contains(flag + 1) {
            return URL(filePath: arguments[flag + 1])
        }
        return URL.applicationSupportDirectory.appending(path: "Learnings")
    }
}
