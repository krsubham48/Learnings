import AppKit

/// Keeps the research going when the window is closed, and ends Claude's runs when the app quits, so none of them goes on unseen.
@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    var research: ResearchModel?

    /// A click on the Dock icon brings the window back.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let research, research.snapshots.values.contains(where: { !$0.running.isEmpty }) else { return .terminateNow }
        Task {
            await research.stop()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}
