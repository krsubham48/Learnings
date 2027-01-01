import Foundation
import Testing
@testable import LearningsCore

@Suite struct VisualFitTests {
    typealias S = SceneLayoutTests

    static func visual(_ fields: String) -> Visual {
        try! decode(Visual.self, #"{"title":"T","alt":"A",\#(fields)}"#)
    }

    static func sceneIssues(_ scene: SceneVisual, _ width: CGFloat = 680) -> [String] {
        VisualFit.issues(Visual(title: "T", alt: "A", kind: .scene(scene), steps: []), width: width, scale: 1)
    }

    @Test func edgeThroughAnotherBoxIsReported() {
        let scene = S.scene([S.box("a", 0), S.box("b", 1), S.box("c", 2)].joined(separator: ","), S.edge("a", "c"))
        let issues = Self.sceneIssues(scene)
        #expect(issues.count == 1 && issues[0].contains("a-c") && issues[0].contains("'b'"), "\(issues)")
    }

    @Test func edgeAroundAGroupIsReportedToo() {
        let scene = S.scene([S.box("a", 0), S.box("g", 1, children: S.box("inner", 0)), S.box("c", 2)].joined(separator: ","), S.edge("a", "c"))
        #expect(Self.sceneIssues(scene).contains { $0.contains("'g'") })
    }

    @Test func fourBoxesSideBySideAreTooWideForPhone() {
        let scene = S.scene((0..<4).map { S.box("n\($0)", 0) }.joined(separator: ","))
        #expect(Self.sceneIssues(scene, 361).contains { $0.contains("wide") })
        #expect(Self.sceneIssues(scene, 680) == [])
    }

    @Test func labelThatSplitsAWordIsReported() {
        let scene = S.scene(S.box("a", 0, "Supercalifragilisticexpial"))
        #expect(Self.sceneIssues(scene).contains { $0.contains("Supercali") })
    }

    @Test func edgeLabelsGetRoom() {
        let scene = S.scene(S.box("a", 0) + "," + S.box("b", 1), S.edge("a", "b", label: "reads the image layers"))
        #expect(Self.sceneIssues(scene) == [] && Self.sceneIssues(scene, 361) == [])
    }

    @Test func edgeToItsOwnGroupIsReported() {
        let scene = S.scene(S.box("g", 0, children: S.box("a", 0)), S.edge("a", "g"))
        #expect(Self.sceneIssues(scene).contains { $0.contains("own group") })
    }

    @Test func crowdedSequenceIsReportedOnPhone() {
        let people = (0..<5).map { #"{"id":"p\#($0)","label":"P\#($0)"}"# }.joined(separator: ",")
        let visual = Self.visual(#""kind":"sequence","participants":[\#(people)]"#)
        #expect(VisualFit.issues(visual, width: 361, scale: 1).contains { $0.contains("at most 4") })
        #expect(VisualFit.issues(visual, width: 680, scale: 1) == [])
    }

    @Test func gridLabelMustFitItsCell() {
        let cells = (0..<8).map { #"{"id":"c\#($0)","label":"Acknowledgement"}"# }.joined(separator: ",")
        let visual = Self.visual(#""kind":"grid","columns":8,"cells":[\#(cells)]"#)
        #expect(VisualFit.issues(visual, width: 361, scale: 1).contains { $0.contains("Acknowledgement") })
    }

    @Test func deepTreeIsReported() {
        let tree = (0..<14).reversed().reduce("") { #"{"id":"d\#($1)","label":"folder","children":[\#($0)]}"# }
        #expect(VisualFit.issues(Self.visual(#""kind":"tree","root":\#(tree)"#), width: 361, scale: 1).contains { $0.contains("deep") })
    }

    @Test(arguments: [(361, 1), (680, 1), (680, 1.5)] as [(CGFloat, CGFloat)])
    func sampleLessonsFit(width: CGFloat, scale: CGFloat) throws {
        for ref in LessonValidatorTests.sample.topic.lessons {
            let lesson = try LessonValidatorTests.sampleLesson(ref.id)
            let quizVisuals = lesson.quiz.compactMap { if case .tapDiagram(let visual, _, _) = $0.body { visual } else { nil } }
            for visual in lesson.visuals + quizVisuals {
                #expect(VisualFit.issues(visual, width: width, scale: scale) == [], "\(visual.title)")
            }
        }
    }
}
