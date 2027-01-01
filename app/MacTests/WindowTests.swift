import AppKit
import LearningsCore
import LearningsUI
import SampleTopic
import SwiftUI
import Testing

/// The real sidebar and reader in a window that is never shown.
@MainActor @Suite(.serialized) struct WindowTests {
    let window: NSWindow
    let model: AppModel

    init() async {
        _ = NSApplication.shared
        model = AppModel(roots: [SampleTopic.root], supportFolder: FileManager.default.temporaryDirectory.appending(path: "learnings-\(UUID().uuidString)"))
        await model.start()
        window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 1180, height: 820), styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: HStack(spacing: 0) {
            SidebarView(model: model).frame(width: 260)
            ReaderView(model: model)
        })
        settle()
    }

    /// Lets SwiftUI lay out and run what it does on appear.
    private func settle() {
        for _ in 0..<10 {
            window.contentView?.layoutSubtreeIfNeeded()
            RunLoop.current.run(until: .now + 0.02)
        }
    }

    private func press(_ code: UInt16, _ characters: String, _ modifiers: NSEvent.ModifierFlags = []) {
        NSApp.sendEvent(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: window.windowNumber, context: nil,
            characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)!)
        settle()
    }

    @Test(arguments: [NSAppearance.Name.aqua, .darkAqua]) func looksRight(appearance: NSAppearance.Name) throws {
        window.appearance = NSAppearance(named: appearance)
        settle()
        let view = try #require(window.contentView)
        let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let folder = URL(filePath: #filePath).appending(path: "../../../build/snapshots").standardized
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try #require(bitmap.representation(using: .png, properties: [:])).write(to: folder.appending(path: "window-\(appearance == .aqua ? "light" : "dark").png"))
        window.close()
    }

    @Test func arrowKeysStepTheActiveVisual() throws {
        let page = try #require(model.page)
        let player = try #require(page.players["v-stack"])
        page.activeVisual = "v-stack"
        press(124, "\u{F703}", [.numericPad, .function])
        #expect(player.index == 1)
        press(123, "\u{F702}", [.numericPad, .function])
        #expect(player.index == 0)
        press(124, "\u{F703}", [.command])
        #expect(player.index == 0, "shortcuts are not ours")
        window.close()
    }

    @Test func keysGoToTheTextFieldWhileTyping() throws {
        let page = try #require(model.page)
        let player = try #require(page.players["v-stack"])
        page.activeVisual = "v-stack"
        let field = NSTextField(frame: CGRect(x: 0, y: 0, width: 100, height: 20))
        window.contentView?.addSubview(field)
        #expect(window.makeFirstResponder(field))
        press(49, " ")
        press(124, "\u{F703}", [.numericPad, .function])
        #expect(player.index == 0 && !player.isPlaying)
        window.close()
    }
}
