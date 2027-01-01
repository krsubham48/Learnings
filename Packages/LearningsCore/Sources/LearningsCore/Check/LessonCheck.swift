import CoreGraphics
import Foundation

/// Everything that is wrong with a lesson: its format, and how its pictures fit each screen.
public enum LessonCheck {
    private static let screens: [(name: String, width: CGFloat, scale: CGFloat)] = [
        ("on a phone", VisualMetrics.phoneWidth, 1), ("on a Mac", VisualMetrics.macWidth, 1), ("on a Mac with large text", VisualMetrics.macWidth, 1.5),
    ]

    public static func issues(in lesson: Lesson, ref: LessonRef, mediaFolder: URL?) -> [ValidationIssue] {
        var found = LessonValidator.issues(in: lesson, ref: ref, mediaFolder: mediaFolder)
        var drawn: [ValidationIssue] = []
        for screen in screens {
            for issue in VisualFit.issues(in: lesson, width: screen.width, scale: screen.scale) where !drawn.contains(issue) {
                drawn.append(issue)
                found.append(ValidationIssue(path: issue.path, message: "\(issue.message) (\(screen.name))"))
            }
        }
        return found
    }
}
