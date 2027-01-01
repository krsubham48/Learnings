import AppKit
@testable import LearningsCore
import SampleTopic
import SwiftUI
import Testing
@testable import LearningsUI

struct Shot {
    /// The size the view chose when offered the width, so a view that grows too wide shows up here.
    var size: CGSize
    var png: Data
}

/// Draws a view in light and dark mode and saves both pictures in build/snapshots for looking at.
@MainActor
func snapshot(_ view: some View, _ name: String, width: CGFloat, scale: CGFloat = 1) throws -> [ColorScheme: Shot] {
    _ = NSApplication.shared
    let folder = URL(filePath: #filePath).appending(path: "../../../../../build/snapshots").standardized
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

    var shots: [ColorScheme: Shot] = [:]
    for (scheme, appearance) in [(ColorScheme.light, NSAppearance.Name.aqua), (.dark, .darkAqua)] {
        let content = view.environment(\.readingScale, scale).environment(\.colorScheme, scheme)
        let size = NSHostingController(rootView: content).sizeThatFits(in: CGSize(width: width, height: 100_000))

        let hosting = NSHostingView(rootView: content.frame(width: width, alignment: .topLeading).background(Color.page))
        hosting.frame = CGRect(x: 0, y: 0, width: width, height: max(size.height, 1))
        let window = NSWindow(contentRect: hosting.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: appearance)
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        let bitmap = try #require(hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds))
        hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
        let png = try #require(bitmap.representation(using: .png, properties: [:]))
        try png.write(to: folder.appending(path: "\(name)-\(Int(width))\(scale == 1 ? "" : "-x\(scale)")-\(scheme == .light ? "light" : "dark").png"))
        window.close()
        shots[scheme] = Shot(size: size, png: png)
    }
    return shots
}

/// Whether a view keeps to its width: draws it on a wider page and looks for anything outside.
@MainActor
func staysInside(_ view: some View, width: CGFloat, scale: CGFloat = 1) throws -> Bool {
    _ = NSApplication.shared
    let margin: CGFloat = 60
    let content = view.environment(\.readingScale, scale).environment(\.colorScheme, .light).frame(width: width, alignment: .topLeading)
    let hosting = NSHostingView(rootView: content.padding(.horizontal, margin).background(Color.page))
    hosting.appearance = NSAppearance(named: .aqua)
    hosting.frame = CGRect(x: 0, y: 0, width: width + 2 * margin, height: hosting.fittingSize.height)
    hosting.layoutSubtreeIfNeeded()
    let bitmap = try #require(hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds))
    hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
    let data = try #require(bitmap.bitmapData), pixel = bitmap.bitsPerPixel / 8
    let edge = Int((margin - 2) * CGFloat(bitmap.pixelsWide) / hosting.bounds.width) * pixel
    let end = bitmap.pixelsWide * pixel
    for y in 0..<bitmap.pixelsHigh {
        let row = data + y * bitmap.bytesPerRow
        for x in stride(from: 0, to: edge, by: pixel) where memcmp(row + x, data, pixel) != 0 || memcmp(row + end - pixel - x, data, pixel) != 0 {
            return false
        }
    }
    return true
}

/// Clicks all over a view with real mouse events. The view reports what was hit.
@MainActor
func clickEverywhere(_ view: some View, width: CGFloat = 680) {
    _ = NSApplication.shared
    let hosting = NSHostingView(rootView: view.frame(width: width, alignment: .topLeading))
    hosting.frame = CGRect(x: 0, y: 0, width: width, height: hosting.fittingSize.height)
    let window = NSWindow(contentRect: hosting.frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = hosting
    // Clicks only count in a window that is open, so it opens where nobody sees it.
    window.setFrameOrigin(NSPoint(x: -5000, y: -5000))
    window.orderBack(nil)
    defer { window.close() }
    for _ in 0..<5 {
        hosting.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: .now + 0.02)
    }
    for y in stride(from: 4, to: hosting.frame.height, by: 8) {
        for x in stride(from: 4, to: width, by: 12) {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                window.sendEvent(NSEvent.mouseEvent(
                    with: type, location: NSPoint(x: x, y: y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!)
            }
        }
    }
    RunLoop.current.run(until: .now + 0.05)
}

@MainActor final class Hits {
    var ids: Set<String> = []
}

enum Gallery {
    static let topic = TopicLibrary(roots: [SampleTopic.root]).load().first { $0.id == "sample" }!

    static func lesson(_ id: String) -> Lesson {
        guard case .ready(let lesson) = topic.lessons[id] else { fatalError("\(id) doesn't open") }
        return lesson
    }

    static let blocks = lesson("gallery-blocks").readingBlocks
    static let visuals = lesson("gallery-visuals").visuals
}

func decode<T: Decodable>(_ type: T.Type, _ json: String) -> T {
    try! JSONDecoder().decode(type, from: Data(json.utf8))
}
