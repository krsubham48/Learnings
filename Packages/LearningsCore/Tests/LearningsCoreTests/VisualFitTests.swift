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

    /// Labels that only appear in a later step.
    @Test(arguments: [
        #""kind":"sequence","participants":[{"id":"a","label":"A"},{"id":"b","label":"B"}],"messages":[{"id":"x","from":"a","to":"b","label":"ok"}]"#,
        #""kind":"grid","columns":4,"cells":[{"id":"x","label":"1"},{"id":"b","label":"2"},{"id":"c","label":"3"},{"id":"d","label":"4"}]"#,
        #""kind":"layers","mode":"stack","layers":[{"id":"x","label":"A"}]"#,
        #""kind":"tree","root":{"id":"x","label":"/"}"#,
    ]) func laterLabelsMustFitToo(fields: String) {
        let long = Array(repeating: "Retransmission", count: 12).joined(separator: " ")
        let visual = Self.visual(fields + #","steps":[{"caption":"1"},{"caption":"2","relabel":[{"id":"x","label":"\#(long)"}]}]"#)
        #expect(VisualFit.issues(visual, width: 361, scale: 1).contains { $0.contains("Retransmission") })
    }

    @Test func longGridHeadingsAreReported() {
        let cells = (0..<4).map { #"{"id":"c\#($0)","label":"1"}"# }.joined(separator: ",")
        let visual = Self.visual(#""kind":"grid","columns":4,"columnLabels":["Destination address","B","C","D"],"rowLabels":["Transmission control"],"cells":[\#(cells)]"#)
        let found = VisualFit.issues(visual, width: 361, scale: 1)
        #expect(found.contains { $0.contains("Destination address") } && found.contains { $0.contains("Transmission control") })
    }

    static func timeline(_ lanes: String, markers: String = "") -> Visual {
        visual(#""kind":"timeline","unit":"s","end":100,"lanes":[\#(lanes)],"markers":[\#(markers)]"#)
    }

    static func bar(_ id: String, _ label: String, _ start: Int, _ end: Int) -> String {
        #"{"id":"\#(id)","label":"\#(label)","start":\#(start),"end":\#(end)}"#
    }

    @Test func crowdedTimelineIsReported() {
        let short = #"{"id":"l","label":"Pod","bars":[\#(Self.bar("a", "Pulling image", 0, 4)),\#(Self.bar("b", "Starting container", 6, 10))]}"#
        #expect(VisualFit.issues(Self.timeline(short), width: 680, scale: 1).contains { $0.contains("'a'") || $0.contains("'b'") })
        let overlapping = #"{"id":"l","label":"Pod","bars":[\#(Self.bar("a", "A", 0, 60)),\#(Self.bar("b", "B", 40, 100))]}"#
        #expect(VisualFit.issues(Self.timeline(overlapping), width: 680, scale: 1).contains { $0.contains("overlap") })
        let longName = #"{"id":"l","label":"The container runtime on the second worker node","bars":[\#(Self.bar("a", "A", 0, 60))]}"#
        #expect(VisualFit.issues(Self.timeline(longName), width: 680, scale: 1).contains { $0.contains("container runtime") })
        let fine = #"{"id":"l","label":"Pod","bars":[\#(Self.bar("a", "Pull", 0, 40)),\#(Self.bar("b", "Start", 50, 90))]}"#
        #expect(VisualFit.issues(Self.timeline(fine), width: 680, scale: 1) == [])
    }

    @Test func timelineMarkersKeepApart() throws {
        let markers = #"{"id":"m","label":"Liveness probe fails","at":96},{"id":"n","label":"Restarted again","at":100}"#
        guard case .timeline(let timeline) = Self.timeline(#"{"id":"l","label":"Pod","bars":[]}"#, markers: markers).kind else { return }
        let layout = TimelineLayout.make(timeline, relabels: [], width: 361, scale: 1)
        let m = try #require(layout.markers["m"]), n = try #require(layout.markers["n"])
        #expect(!m.label.intersects(n.label) && m.label.maxX <= 361 && n.label.maxX <= 361)
    }

    @Test func crowdedChartIsReported() {
        let points = (0..<8).map { #"{"x":\#($0),"y":1,"label":"distribution-\#($0)"}"# }.joined(separator: ",")
        let bars = Self.visual(#""kind":"chart","form":"bar","xLabel":"x","yLabel":"y","series":[{"id":"s","label":"S","points":[\#(points)]}]"#)
        #expect(VisualFit.issues(bars, width: 361, scale: 1).contains { $0.contains("distribution-0") })
        let line = #""points":[{"x":0,"y":0},{"x":1,"y":10}]"#
        let names = (0..<4).map { #"{"id":"s\#($0)","label":"Requests per second",\#(line)}"# }.joined(separator: ",")
        #expect(VisualFit.issues(Self.visual(#""kind":"chart","form":"line","xLabel":"x","yLabel":"y","series":[\#(names)]"#), width: 361, scale: 1)
            .contains { $0.contains("names") })
        let rules = Self.visual(#""kind":"chart","form":"line","xLabel":"x","yLabel":"y","series":[{"id":"s","label":"S",\#(line)}],"rules":[{"id":"a","label":"Request","y":5},{"id":"b","label":"Limit","y":5.2}]"#)
        #expect(VisualFit.issues(rules, width: 361, scale: 1).contains { $0.contains("'a'") && $0.contains("'b'") })
    }

    /// A picture in a question has less room than one in the text, because the question has a border.
    @Test func quizPicturesAreCheckedAtTheirOwnWidth() throws {
        let items = [S.box("a", 0, "Load balancer"), S.box("b", 0, "API server"), S.box("c", 0, "Database x")].joined(separator: ",")
        let scene = S.scene(items)
        let needed = S.layout(scene, 361).size.width
        try #require(needed > 321 && needed <= 361, "this scene must fit the text but not a question; it is \(needed) wide")
        var lesson = try LessonValidatorTests.sampleLesson("gallery-visuals")
        let visual = Visual(title: "T", alt: "A", kind: .scene(scene), steps: [])
        lesson.quiz[0].body = .tapDiagram(visual: visual, correct: ["a"], notes: [:])
        #expect(VisualFit.issues(in: lesson, width: 361, scale: 1).map(\.path) == ["quiz[0].visual"])
    }

    @Test(arguments: [(361, 1), (680, 1), (680, 1.5)] as [(CGFloat, CGFloat)])
    func sampleLessonsFit(width: CGFloat, scale: CGFloat) throws {
        for ref in LessonValidatorTests.sample.topic.lessons {
            #expect(VisualFit.issues(in: try LessonValidatorTests.sampleLesson(ref.id), width: width, scale: scale) == [], "\(ref.id)")
        }
    }
}
