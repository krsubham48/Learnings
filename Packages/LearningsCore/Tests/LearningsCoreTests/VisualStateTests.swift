import Testing
@testable import LearningsCore

@Suite struct VisualStateTests {
    /// A Deployment that grows from one pod to two, then hides the whole cluster.
    static func scene(steps: String) throws -> Visual {
        try decode(Visual.self, #"""
        {"kind":"scene","title":"T","alt":"A",
         "items":[{"id":"client","label":"Client","rank":0},
                  {"id":"cluster","label":"Cluster","rank":1,"children":[
                     {"id":"rs","label":"1 of 3","rank":0},{"id":"pod-a","label":"Pod A","rank":1},{"id":"pod-b","label":"Pod B","rank":1}]}],
         "edges":[{"id":"in","from":"client","to":"rs"},{"id":"b","from":"rs","to":"pod-b"}],
         "steps":\#(steps)}
        """#)
    }

    static let growing = #"""
    [{"caption":"One pod"},
     {"caption":"Two pods","show":["pod-b"],"highlight":["pod-b"],"relabel":[{"id":"rs","label":"3 of 3"}],"moves":[{"edge":"b"}]},
     {"caption":"Settled"},
     {"caption":"Gone","hide":["cluster"]}]
    """#

    @Test func elementIsHiddenUntilFirstShown() throws {
        let visual = try Self.scene(steps: Self.growing)
        #expect(!visual.state(at: 0).visible.contains("pod-b"))
        #expect(visual.state(at: 0).visible.contains("pod-a"))
        #expect(visual.state(at: 1).visible.contains("pod-b"))
        #expect(visual.state(at: 2).visible.contains("pod-b"))
    }

    @Test func elementHiddenLaterStartsVisible() throws {
        let visual = try Self.scene(steps: #"[{"caption":"a"},{"caption":"b","hide":["pod-a"]},{"caption":"c","show":["pod-a"]}]"#)
        #expect([0, 1, 2].map { visual.state(at: $0).visible.contains("pod-a") } == [true, false, true])
    }

    @Test func edgeIsHiddenWhenAnEndIsHidden() throws {
        let visual = try Self.scene(steps: Self.growing)
        #expect(!visual.state(at: 0).visible.contains("b"))
        #expect(visual.state(at: 1).visible.contains("b"))
    }

    @Test func highlightAndMovesLastOneStep() throws {
        let visual = try Self.scene(steps: Self.growing)
        #expect(visual.state(at: 1).highlighted == ["pod-b"])
        #expect(visual.state(at: 1).moves.map(\.edge) == ["b"])
        #expect(visual.state(at: 2).highlighted.isEmpty && visual.state(at: 2).moves.isEmpty)
    }

    @Test func relabelCarriesForward() throws {
        let visual = try Self.scene(steps: Self.growing)
        #expect((0...2).map { visual.state(at: $0).labels["rs"] } == [nil, "3 of 3", "3 of 3"])
    }

    @Test func hidingAGroupHidesChildrenAndEdges() throws {
        #expect(try Self.scene(steps: Self.growing).state(at: 3).visible == ["client"])
    }

    @Test func seekingBackGivesTheSameState() throws {
        let visual = try Self.scene(steps: Self.growing)
        let before = visual.state(at: 1)
        _ = visual.state(at: 3)
        #expect(visual.state(at: 1) == before)
    }

    @Test func indexIsClamped() throws {
        let visual = try Self.scene(steps: Self.growing)
        #expect(visual.state(at: 99) == visual.state(at: 3))
        #expect(visual.state(at: -1) == visual.state(at: 0))
    }

    @Test func withoutStepsEverythingIsVisible() throws {
        let visual = try Self.scene(steps: "[]")
        #expect(visual.state(at: 0).visible == Set(visual.elementIDs))
        #expect(Set(visual.elementIDs) == ["client", "cluster", "rs", "pod-a", "pod-b", "in", "b"])
    }

    @Test(arguments: [
        (#""kind":"sequence","participants":[{"id":"c","label":"C"}],"messages":[{"id":"m","from":"c","to":"c","label":"L"}]"#, ["c", "m"]),
        (#""kind":"layers","mode":"stack","layers":[{"id":"l","label":"L"}]"#, ["l"]),
        (#""kind":"tree","root":{"id":"r","label":"/","children":[{"id":"e","label":"etc"}]}"#, ["r", "e"]),
        (#""kind":"grid","columns":1,"cells":[{"id":"c","label":"L"}]"#, ["c"]),
        (#""kind":"timeline","unit":"s","end":1,"lanes":[{"id":"l","label":"L","bars":[{"id":"b","label":"B","start":0,"end":1}]}],"markers":[{"id":"m","label":"M","at":1}]"#, ["l", "b", "m"]),
        (#""kind":"chart","form":"line","xLabel":"x","yLabel":"y","series":[{"id":"s","label":"S"}],"rules":[{"id":"r","label":"R","y":1}]"#, ["s", "r"]),
        (#""kind":"codeWalk","language":"bash","code":"ls","notes":[{"id":"n","from":1,"to":1,"text":"T"}]"#, ["n"]),
    ]) func everyKindListsItsElements(fields: String, ids: [String]) throws {
        #expect(try decode(Visual.self, #"{"title":"T","alt":"A",\#(fields)}"#).elementIDs == ids)
    }
}
