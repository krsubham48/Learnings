import Foundation
@testable import LearningsCore
import SwiftUI
import Testing
@testable import LearningsUI

/// Draws one researched lesson for looking at: the page, every step of its pictures and every question.
///   LESSON=<folder with topics>/<topic>/<lesson> swift test --filter AnyLessonTests
@MainActor @Suite(.enabled(if: ProcessInfo.processInfo.environment["LESSON"] != nil)) struct AnyLessonTests {
    @Test func draw() throws {
        let path = URL(filePath: ProcessInfo.processInfo.environment["LESSON"]!), id = path.lastPathComponent
        let folder = path.deletingLastPathComponent()
        let topic = try #require(TopicLibrary(roots: [folder.deletingLastPathComponent()]).load().first { $0.id == folder.lastPathComponent })
        let ref = try #require(topic.topic.lessons.first { $0.id == id })
        guard case .ready(let lesson) = topic.lessons[id] else { Issue.record("\(id) doesn't open"); return }
        let page = LessonPageModel(lesson: lesson, ref: ref, narrator: FakeNarrator())
        for width in [361, 680] as [CGFloat] {
            let shots = try snapshot(LessonView(model: page, breadcrumb: topic.topic.title, mediaFolder: topic.mediaFolder), "any-page", width: width)
            #expect(shots.values.allSatisfy { $0.size.width <= width + 1 })
            _ = try snapshot(VStack(alignment: .leading, spacing: 20) { ForEach(lesson.deeper) { BlockView($0, mediaFolder: topic.mediaFolder) } }, "any-deeper", width: width)
            for block in lesson.readingBlocks {
                guard case .visual(let visual) = block.content else { continue }
                for step in 0..<max(visual.steps.count, 1) {
                    _ = try snapshot(VisualCanvas(visual: visual, state: visual.state(at: step)), "any-\(block.id)-\(step)", width: width)
                }
            }
            for question in lesson.quiz {
                _ = try snapshot(QuizView(model: QuizModel(questions: [question], seed: 3)) { _, _ in }, "any-\(question.id)", width: width)
            }
        }
    }
}
