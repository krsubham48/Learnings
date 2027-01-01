@testable import LearningsCore
import SwiftUI
import Testing
@testable import LearningsUI

@MainActor @Suite struct VisualKindTests {
    @Test(arguments: Gallery.visuals.map(\.kind.typeName), [361, 680] as [CGFloat])
    func rendersAtEveryStep(kind: String, width: CGFloat) throws {
        let visual = Gallery.visuals.first { $0.kind.typeName == kind }!
        var heights: Set<CGFloat> = []
        var previous: [ColorScheme: Data] = [:]
        for index in visual.steps.indices {
            let canvas = VisualCanvas(visual: visual, state: visual.state(at: index))
            let shots = try snapshot(canvas, "\(kind)-\(index)", width: width)
            for (scheme, shot) in shots {
                #expect(shot.size.width == width)
                heights.insert(shot.size.height)
                #expect(shot.png != previous[scheme], "step \(index + 1) looks the same as the one before")
                previous[scheme] = shot.png
            }
        }
        #expect(heights.count == 1, "the page must not jump between steps")
        #expect(try staysInside(VisualCanvas(visual: visual, state: visual.state(at: 99)), width: width))
        #expect(heights.first! > 40)
    }

    @Test(arguments: Gallery.visuals.map(\.kind.typeName)) func biggerTextStillFits(kind: String) throws {
        let visual = Gallery.visuals.first { $0.kind.typeName == kind }!
        let canvas = VisualCanvas(visual: visual, state: visual.state(at: 99))
        _ = try snapshot(canvas, "\(kind)-last", width: 680, scale: 1.5)
        #expect(try staysInside(canvas, width: 680, scale: 1.5))
    }

    /// Proves that the check above notices a picture that is too wide.
    @Test func aSceneThatIsTooWideIsNoticed() throws {
        let boxes = (0..<4).map { #"{"id":"n\#($0)","label":"Box \#($0)","rank":0}"# }.joined(separator: ",")
        let visual = decode(Visual.self, #"{"kind":"scene","title":"T","alt":"A","items":[\#(boxes)]}"#)
        let canvas = VisualCanvas(visual: visual, state: visual.state(at: 0))
        #expect(try !staysInside(canvas, width: 361))
        #expect(try staysInside(canvas, width: 680))
    }

    /// The validator promises that these parts can be tapped, so the drawing has to keep that promise.
    @Test(arguments: Gallery.visuals.map(\.kind.typeName)) func everyTappablePartCanBeTapped(kind: String) {
        let visual = Gallery.visuals.first { $0.kind.typeName == kind }!
        let hits = Hits()
        clickEverywhere(VisualCanvas(visual: visual, state: visual.state(at: 99)) { hits.ids.insert($0) })
        #expect(hits.ids == visual.kind.tappableIDs.intersection(visual.state(at: 99).visible))
    }

    @Test(arguments: ["SYN", nil] as [String?]) func changedArrowLabelIsDrawn(first: String?) throws {
        let label = first.map { #","label":"\#($0)""# } ?? ""
        let visual = decode(Visual.self, #"""
        {"kind":"scene","title":"T","alt":"A","items":[{"id":"a","label":"Client","rank":0},{"id":"b","label":"Server","rank":1}],
         "edges":[{"id":"e","from":"a","to":"b"\#(label)}],
         "steps":[{"caption":"1"},{"caption":"2","relabel":[{"id":"e","label":"retransmitted SYN"}]}]}
        """#)
        let shots = try [0, 1].map { try snapshot(VisualCanvas(visual: visual, state: visual.state(at: $0)), "arrow-label-\(first ?? "none")-\($0)", width: 680)[.light]! }
        #expect(shots[0].size == shots[1].size && shots[0].png != shots[1].png)
    }

    @Test(arguments: Gallery.lesson("images-and-layers").visuals.map(\.title), [361, 680] as [CGFloat])
    func lessonVisualsKeepTheirSize(title: String, width: CGFloat) throws {
        let visual = Gallery.lesson("images-and-layers").visuals.first { $0.title == title }!
        var sizes: Set<CGFloat> = []
        for index in visual.steps.indices {
            let canvas = VisualCanvas(visual: visual, state: visual.state(at: index))
            sizes.insert(try snapshot(canvas, "\(title)-\(index)", width: width)[.light]!.size.height)
        }
        #expect(sizes.count == 1)
    }

    @Test func barChartRenders() throws {
        let visual = decode(Visual.self, #"""
        {"kind":"chart","form":"bar","title":"Image size","alt":"A","xLabel":"Base image","yLabel":"MB",
         "series":[{"id":"s","label":"Size","tone":"storage","points":[{"x":0,"label":"ubuntu","y":78},{"x":1,"label":"alpine","y":8}]}]}
        """#)
        let shot = try snapshot(VisualCanvas(visual: visual, state: visual.state(at: 0)), "chart-bar", width: 361)
        #expect(shot[.light]!.size.height > 100)
    }

    @Test func sequenceFitsAMessageToItself() throws {
        let visual = decode(Visual.self, #"""
        {"kind":"sequence","title":"T","alt":"A","participants":[{"id":"a","label":"Client"},{"id":"b","label":"Server"}],
         "messages":[{"id":"m","from":"b","to":"b","label":"Checks the password"},{"id":"n","from":"b","to":"a","label":"OK","reply":true}]}
        """#)
        let shot = try snapshot(VisualCanvas(visual: visual, state: visual.state(at: 0)), "sequence-self", width: 361)
        #expect(shot[.light]!.size.width == 361)
    }

    /// Places for text are made with our own measurement. If SwiftUI needs more, it cuts the text off with "…".
    @Test(arguments: [VisualText.label, .detail, .edge], [0.9, 1, 1.1, 1.2, 1.35, 1.5] as [CGFloat])
    func textFitsInTheRoomMeasuredForIt(style: VisualText, scale: CGFloat) {
        for (text, width) in [("run hello-world", 74), ("Docker Hub", 60), ("pull", 74), ("create a container and start it", 90), ("a longer text that needs four or five lines", 70)] as [(String, CGFloat)] {
            let measured = textSize(text, style, scale: scale, maxWidth: width * scale)
            let view = Text(text).visual(style).environment(\.readingScale, scale)
            let needed = NSHostingController(rootView: view).sizeThatFits(in: CGSize(width: width * scale, height: 10_000))
            #expect(needed.height <= measured.height, "'\(text)' needs \(needed), measured \(measured)")
        }
    }
}
