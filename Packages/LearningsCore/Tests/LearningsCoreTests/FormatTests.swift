import Foundation
import Testing
@testable import LearningsCore

func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    try JSONDecoder().decode(type, from: Data(json.utf8))
}

func roundTrip<T: Codable>(_ value: T) throws -> T {
    try JSONDecoder().decode(T.self, from: JSONEncoder().encode(value))
}

@Suite struct FormatTests {
    @Test func decodesFlatBlock() throws {
        let block = try decode(Block.self, #"{"id":"b1","type":"callout","kind":"pitfall","text":"…"}"#)
        #expect(block == Block(id: "b1", content: .callout(.pitfall, "…")))
    }

    static let blocks: [(String, String)] = [
        ("heading", #"{"id":"b","type":"heading","text":"T"}"#),
        ("paragraph", #"{"id":"b","type":"paragraph","text":"T"}"#),
        ("callout", #"{"id":"b","type":"callout","kind":"analogy","text":"T"}"#),
        ("code", #"{"id":"b","type":"code","language":"bash","code":"ls","highlight":[1]}"#),
        ("terminal", #"{"id":"b","type":"terminal","entries":[{"command":"ls","output":"a"}]}"#),
        ("table", #"{"id":"b","type":"table","header":["A"],"rows":[["1"]]}"#),
        ("steps", #"{"id":"b","type":"steps","items":["one"]}"#),
        ("term", #"{"id":"b","type":"term","term":"Layer","definition":"D"}"#),
        ("image", #"{"id":"b","type":"image","file":"a.png","alt":"A","credit":"C","licence":"L"}"#),
        ("video", #"{"id":"b","type":"video","url":"https://example.com","title":"T","why":"W","startMinute":3}"#),
        ("visual", #"{"id":"b","type":"visual","visual":{"kind":"tree","title":"T","alt":"A","root":{"id":"r","label":"/"}}}"#),
    ]

    @Test(arguments: blocks) func everyBlockRoundTrips(name: String, json: String) throws {
        let block = try decode(Block.self, json)
        #expect(block.content.typeName == name)
        #expect(try roundTrip(block) == block)
    }

    static let visuals: [(String, String)] = [
        ("scene", #""items":[{"id":"a","label":"A","rank":0,"icon":"server","tone":"compute"},{"id":"b","label":"B","rank":1}],"edges":[{"id":"e","from":"a","to":"b"}]"#),
        ("sequence", #""participants":[{"id":"c","label":"Client"},{"id":"s","label":"Server"}],"messages":[{"id":"m","from":"c","to":"s","label":"Hello","reply":true}]"#),
        ("layers", #""mode":"wrap","layers":[{"id":"l","label":"IP"}]"#),
        ("tree", #""root":{"id":"r","label":"/","children":[{"id":"e","label":"etc"}]}"#),
        ("grid", #""columns":4,"rowLabels":["0"],"cells":[{"id":"c","label":"Port","span":2},{"id":"d","label":"Port"}]"#),
        ("timeline", #""unit":"s","end":10,"lanes":[{"id":"l","label":"Old","bars":[{"id":"b","label":"v1","start":0,"end":4}]}],"markers":[{"id":"m","label":"Ready","at":4}]"#),
        ("chart", #""form":"line","xLabel":"Time","yLabel":"CPU","series":[{"id":"s","label":"App","points":[{"x":0,"y":1},{"x":1,"y":2}]}],"rules":[{"id":"r","label":"Limit","y":1.5}]"#),
        ("codeWalk", #""language":"dockerfile","code":"FROM a\nRUN b","notes":[{"id":"n","from":1,"to":2,"text":"Base"}]"#),
    ]

    @Test(arguments: visuals) func decodesEveryVisualKind(name: String, fields: String) throws {
        let visual = try decode(Visual.self, #"{"kind":"\#(name)","title":"T","alt":"A","steps":[{"caption":"One"}],\#(fields)}"#)
        #expect(visual.kind.typeName == name)
        #expect(visual.title == "T" && visual.steps.count == 1)
        #expect(try roundTrip(visual) == visual)
    }

    static let options = #""options":[{"id":"a","text":"A","explanation":"Yes","correct":true},{"id":"b","text":"B","explanation":"No"}]"#
    static let questions: [(String, String)] = [
        ("single", options),
        ("multiple", options),
        ("order", #""items":[{"id":"1","text":"One"},{"id":"2","text":"Two"}]"#),
        ("match", #""pairs":[{"id":"1","left":"L","right":"R"}]"#),
        ("complete", #""template":"docker ___","accepted":["run"]"#),
        ("predict", #""command":"ls",\#(options)"#),
        ("tapDiagram", #""visual":{"kind":"tree","title":"T","alt":"A","root":{"id":"r","label":"/"}},"correct":["r"],"notes":{"r":"Root"}"#),
        ("diagnose", #""evidence":[{"command":"ls"}],\#(options)"#),
    ]

    @Test(arguments: questions) func decodesEveryQuestionType(name: String, fields: String) throws {
        let question = try decode(Question.self, #"{"id":"q","type":"\#(name)","prompt":"P","explanation":"E",\#(fields)}"#)
        #expect(question.body.typeName == name)
        #expect(question.placement == false)
        #expect(try roundTrip(question) == question)
    }

    @Test func missingFieldsGetDefaults() throws {
        let step = try decode(VisualStep.self, #"{"caption":"One"}"#)
        #expect(step.show == [] && step.hide == [] && step.highlight == [] && step.relabel == [] && step.moves == [])
        #expect(try decode(Cell.self, #"{"id":"c","label":"L"}"#).span == 1)
        #expect(try decode(Layer.self, #"{"id":"c","label":"L"}"#).tone == .neutral)
        #expect(try decode(LessonRef.self, #"{"id":"c","title":"L","minutes":3}"#).essential == false)
    }

    @Test func wrongTypeIsStillAnError() {
        #expect(throws: DecodingError.self) { try decode(VisualStep.self, #"{"caption":"One","show":"a"}"#) }
        #expect(throws: DecodingError.self) { try decode(Layer.self, #"{"id":"c","label":"L","tone":"pink"}"#) }
    }

    @Test func unknownBlockTypeNamesIt() {
        do {
            _ = try decode(Block.self, #"{"id":"b7","type":"hologram"}"#)
            Issue.record("should not decode")
        } catch {
            let text = plainDescription(of: error)
            #expect(text.contains("unknown block type 'hologram'"))
            #expect(text.contains("b7"))
        }
    }

    @Test func decodesTopicAndLesson() throws {
        let topic = try decode(Topic.self, #"""
        {"formatVersion":1,"id":"docker","title":"Docker","summary":"S","levels":[{"id":"basics","modules":[
          {"id":"m","title":"M","lessons":[{"id":"l","title":"L","minutes":5,"essential":true,"dependsOn":["k"]}]}]}]}
        """#)
        #expect(topic.levels[0].modules[0].lessons[0].dependsOn == ["k"])
        let lesson = try decode(Lesson.self, #"""
        {"formatVersion":1,"id":"l","point":"P","outcomes":["O"],"why":[{"id":"w","type":"paragraph","text":"T"}],
         "cards":[{"id":"c","front":"F","back":"B"}],
         "sources":[{"id":"s","title":"Docs","url":"https://docs.docker.com","checked":"2027-01-01"}]}
        """#)
        #expect(lesson.why.count == 1 && lesson.deeper.isEmpty && lesson.quiz.isEmpty)
        #expect(lesson.sources[0].url.host() == "docs.docker.com")
        #expect(try roundTrip(lesson) == lesson)
    }
}
