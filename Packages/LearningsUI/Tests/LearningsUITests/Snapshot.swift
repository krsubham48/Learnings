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
