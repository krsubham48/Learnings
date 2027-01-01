import AppKit
import Testing
@testable import LearningsCore

@Suite struct SceneLayoutTests {
    static func scene(_ items: String, _ edges: String = "") -> SceneVisual {
        try! decode(SceneVisual.self, #"{"items":[\#(items)],"edges":[\#(edges)]}"#)
    }

    static func box(_ id: String, _ rank: Int, _ label: String? = nil, children: String = "") -> String {
        #"{"id":"\#(id)","label":"\#(label ?? id)","rank":\#(rank),"children":[\#(children)]}"#
    }

    static func edge(_ from: String, _ to: String, label: String? = nil) -> String {
        #"{"id":"\#(from)-\#(to)","from":"\#(from)","to":"\#(to)""# + (label.map { #","label":"\#($0)""# } ?? "") + "}"
    }

    static let service = scene(
        [box("client", 0), box("cluster", 1, children: [box("service", 0), box("pod-a", 1), box("pod-b", 1)].joined(separator: ","))].joined(separator: ","),
        [edge("client", "service"), edge("service", "pod-a"), edge("service", "pod-b"), edge("pod-b", "client")].joined(separator: ","))

    static func layout(_ scene: SceneVisual, _ width: CGFloat, scale: CGFloat = 1) -> SceneLayout {
        SceneLayout.make(scene, relabels: [], width: width, scale: scale)
    }

    @Test(arguments: [("Service", VisualText.label), ("kube-controller-manager", .label), ("read-only", .detail), ("GET /index.html", .edge)])
    func textIsMeasuredLikeTheSystemDoes(text: String, style: VisualText) {
        let weight: NSFont.Weight = switch style { case .label: .semibold; case .detail: .regular; case .edge: .medium }
        let expected = (text as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: style.pointSize, weight: weight)])
        let size = textSize(text, style, scale: 1, maxWidth: .greatestFiniteMagnitude)
        #expect(abs(size.width - expected.width) <= 1.5 && abs(size.height - expected.height) <= 1.5, "\(size) vs \(expected)")
    }

    @Test func bandsFollowTheFlow() throws {
        let wide = Self.layout(Self.service, 680), narrow = Self.layout(Self.service, 361)
        let order = ["client", "service", "pod-a"]
        let x = try order.map { try #require(wide.frames[$0]) }, y = try order.map { try #require(narrow.frames[$0]) }
        #expect(x[0].maxX < x[1].minX && x[1].maxX < x[2].minX)
        #expect(y[0].maxY < y[1].minY && y[1].maxY < y[2].minY)
    }

    @Test(arguments: [361, 680] as [CGFloat]) func childrenStayInsideTheirGroup(width: CGFloat) throws {
        let frames = Self.layout(Self.service, width).frames
        let group = try #require(frames["cluster"])
        for id in ["service", "pod-a", "pod-b"] { #expect(group.contains(try #require(frames[id]))) }
        #expect(!group.intersects(try #require(frames["client"])))
    }

    @Test func siblingsNeverOverlap() {
        var random = SplitMix64(state: 42)
        for round in 0..<50 {
            func items(_ prefix: String, depth: Int) -> String {
                (0..<Int.random(in: 1...4, using: &random)).map { index in
                    let id = "\(prefix)\(index)"
                    let children = depth < 2 && Bool.random(using: &random) ? items(id + ".", depth: depth + 1) : ""
                    let label = ["API", "Container runtime", "kube-controller-manager", "Pod"].randomElement(using: &random)!
                    return Self.box(id, Int.random(in: 0...2, using: &random), label, children: children)
                }.joined(separator: ",")
            }
            let scene = Self.scene(items("n", depth: 0))
            for (width, scale) in [(361, 1), (361, 1.5), (680, 1), (680, 1.5)] as [(CGFloat, CGFloat)] {
                let frames = Self.layout(scene, width, scale: scale).frames
                func check(_ siblings: [SceneItem]) {
                    for (i, a) in siblings.enumerated() {
                        for b in siblings[(i + 1)...] { #expect(!frames[a.id]!.intersects(frames[b.id]!), "round \(round): \(a.id) \(b.id)") }
                        check(a.children)
                    }
                }
                check(scene.items)
            }
        }
    }

    @Test func roomIsKeptForEveryLabel() throws {
        let scene = Self.scene(Self.box("rs", 0, "1"))
        let long = Relabel(id: "rs", label: "A much longer label")
        let plain = try #require(Self.layout(scene, 680).frames["rs"])
        let roomy = try #require(SceneLayout.make(scene, relabels: [long], width: 680, scale: 1).frames["rs"])
        #expect(roomy.width > plain.width)
    }

    @Test(arguments: [361, 680] as [CGFloat]) func edgesStartAndEndOnBoxBorders(width: CGFloat) throws {
        let layout = Self.layout(Self.service, width)
        func onBorder(_ point: CGPoint, _ frame: CGRect) -> Bool {
            frame.insetBy(dx: -0.5, dy: -0.5).contains(point) && !frame.insetBy(dx: 0.5, dy: 0.5).contains(point)
        }
        for (path, edge) in zip(layout.edges, Self.service.edges) {
            #expect(path.id == edge.id)
            #expect(onBorder(path.points.first!, layout.frames[edge.from]!), "\(edge.id) start")
            #expect(onBorder(path.points.last!, layout.frames[edge.to]!), "\(edge.id) end")
        }
    }

    @Test func everythingIsInsideTheDrawing() {
        for width in [361, 680] as [CGFloat] {
            let layout = Self.layout(Self.service, width)
            let canvas = CGRect(origin: .zero, size: layout.size).insetBy(dx: -0.5, dy: -0.5)
            #expect(layout.frames.values.allSatisfy(canvas.contains))
            #expect(layout.edges.flatMap(\.points).allSatisfy(canvas.contains), "a backward edge must not leave the drawing")
        }
    }

    @Test func sameRankBoxesJoinAtTheirNearSides() throws {
        let layout = Self.layout(Self.scene(Self.box("a", 0) + "," + Self.box("b", 0), Self.edge("a", "b")), 361)
        let path = try #require(layout.edges.first)
        #expect(path.points.first!.x == layout.frames["a"]!.maxX && path.points.last!.x == layout.frames["b"]!.minX)
    }

    @Test func nearlyLinedUpBoxesJoinStraight() throws {
        let path = try #require(Self.layout(Self.service, 680).edges.first { $0.id == "client-service" })
        let ys = path.points.map(\.y)
        #expect(ys.max()! - ys.min()! < 0.001, "the group title pushes the Service a little lower than the client")
    }

    @Test func stackedBoxesShareAWidth() {
        let scene = Self.scene(Self.box("a", 0, "Pod") + "," + Self.box("b", 0, "Container runtime"))
        let frames = Self.layout(scene, 680).frames
        #expect(frames["a"]!.width == frames["b"]!.width)
    }

    @Test func movingAlongAnEdgeIsEven() {
        let path = EdgePath(id: "e", points: [CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0), CGPoint(x: 100, y: 0)], labelFrame: nil)
        #expect(path.point(at: 0) == CGPoint(x: 0, y: 0))
        #expect(path.point(at: 0.5) == CGPoint(x: 50, y: 0))
        #expect(path.point(at: 1) == CGPoint(x: 100, y: 0))
        #expect(path.point(at: 7) == CGPoint(x: 100, y: 0))
    }

    @Test(arguments: ["SYN", nil] as [String?], [361, 680] as [CGFloat])
    func arrowLabelsHaveRoomForLaterOnes(first: String?, width: CGFloat) throws {
        let scene = Self.scene([Self.box("a", 0), Self.box("b", 1)].joined(separator: ","), Self.edge("a", "b", label: first))
        let layout = SceneLayout.make(scene, relabels: [Relabel(id: "a-b", label: "retransmitted SYN")], width: width, scale: 1)
        let label = try #require(layout.edges[0].labelFrame)
        #expect(label.width >= textSize("retransmitted SYN", .edge, scale: 1, maxWidth: .greatestFiniteMagnitude).width)
        #expect(!label.intersects(layout.frames["a"]!) && !label.intersects(layout.frames["b"]!))
    }
}
