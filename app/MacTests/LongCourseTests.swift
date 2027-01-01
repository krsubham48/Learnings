import AppKit
import LearningsCore
@testable import LearningsEngine
import SwiftUI
import Testing

/// The whole window with a course as long as a real one.
@MainActor @Suite(.serialized) struct LongCourseTests {
    /// 22 modules with 110 lessons, waiting to be checked. `COURSE` can name a support folder with a real one.
    private func desk() throws -> Desk {
        if let real = ProcessInfo.processInfo.environment["COURSE"] { return Desk(folder: URL(filePath: real)) }
        let desk = Desk()
        var syllabus = Course.syllabus
        let lesson = syllabus.modules[1].lessons[1]
        syllabus.modules = (0..<22).map { m in
            PlannedModule(id: "m\(m)", title: "Module \(m + 1)", level: LevelID.allCases[m / 6], lessons: (0..<5).map { l in
                var copy = lesson
                (copy.id, copy.items, copy.essential) = ("m\(m)-l\(l)", ["i-m\(m)-l\(l)"], m < 4)
                return copy
            })
        }
        syllabus.items = syllabus.modules.flatMap { module in module.lessons.map { ChecklistItem(id: $0.items[0], text: $0.goal, level: module.level, sources: ["docs"]) } }
        var job = ResearchJob(topic: "docker", title: "Docker", focus: "")
        job.phase = .review
        let store = JobStore(folder: desk.app.topicsFolder.appending(path: "docker/research"))
        try store.save(syllabus, as: "syllabus")
        try store.save(job, as: "job")
        return desk
    }

    private func window(_ desk: Desk, _ view: some View) -> NSWindow {
        _ = NSApplication.shared
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 1180, height: 820), styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: HStack(spacing: 0) {
            SidebarView(model: desk.app, research: desk.research).frame(width: 260)
            view
        })
        settle(window)
        return window
    }

    private func settle(_ window: NSWindow) {
        for _ in 0..<10 {
            window.contentView?.layoutSubtreeIfNeeded()
            RunLoop.current.run(until: .now + 0.02)
        }
    }

    private func draw(_ window: NSWindow, _ name: String) throws {
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            window.appearance = NSAppearance(named: appearance)
            settle(window)
            let view = try #require(window.contentView), bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: bitmap)
            let folder = URL(filePath: #filePath).appending(path: "../../../build/snapshots").standardized
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try #require(bitmap.representation(using: .png, properties: [:])).write(to: folder.appending(path: "window-\(name)-\(appearance == .aqua ? "light" : "dark").png"))
        }
    }

    @Test func checkingALongSyllabus() async throws {
        let desk = try desk()
        await desk.app.start()
        await desk.research.start()
        await desk.wait { desk.phase("docker") == .review }
        desk.app.place = .research("docker")
        let window = window(desk, ResearchView(topic: "docker", app: desk.app, research: desk.research))
        defer { window.close() }
        try draw(window, "syllabus")
        // Every change draws the page again, so a change must not be felt.
        let first = try #require(desk.research.snapshots["docker"]?.syllabus?.lessons.first)
        let time = ContinuousClock().measure {
            for turn in 0..<10 {
                desk.research.edit("docker") { $0.setEssential(turn.isMultiple(of: 2) != first.essential, lesson: first.id) }
                window.contentView?.layoutSubtreeIfNeeded()
                window.displayIfNeeded()
            }
        }
        #expect(time < .seconds(1), "10 changes took \(time)")
    }

    @Test func readingALongCourse() async throws {
        let desk = try desk()
        await desk.research.start()
        await desk.wait { desk.phase("docker") == .review }
        let syllabus = try #require(desk.research.snapshots["docker"]?.syllabus)
        try JSONEncoder().encode(syllabus.topic(id: "docker")).write(to: desk.app.topicsFolder.appending(path: "docker/topic.json"))
        await desk.app.start()
        desk.app.selection = LessonKey(topic: "docker", lesson: syllabus.modules[2].lessons[1].id)
        let window = window(desk, ReaderView(model: desk.app, research: desk.research))
        defer { window.close() }
        try draw(window, "long")
        desk.app.place = .coverage("docker")
        let coverage = self.window(desk, CoverageView(topic: "docker", app: desk.app, research: desk.research))
        defer { coverage.close() }
        try draw(coverage, "coverage")
    }
}
