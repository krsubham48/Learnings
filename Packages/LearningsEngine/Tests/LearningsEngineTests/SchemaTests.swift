import Foundation
import LearningsCore
import SampleTopic
import Testing
@testable import LearningsEngine

/// Checks a value against the small part of JSON Schema we use. Returns the first fault, or nil.
func fault(_ value: Any, _ schema: [String: Any], _ root: [String: Any], at path: String = "") -> String? {
    if let ref = schema["$ref"] as? String {
        let name = String(ref.split(separator: "/").last!)
        return fault(value, (root["$defs"] as! [String: Any])[name] as! [String: Any], root, at: path)
    }
    if let choices = schema["anyOf"] as? [[String: Any]] {
        let faults = choices.map { fault(value, $0, root, at: path) }
        // The choice whose type matches says more than the others.
        return faults.contains { $0 == nil } ? nil : faults.compactMap(\.self).max { $0.count(where: { $0 == "." }) < $1.count(where: { $0 == "." }) }
    }
    if let constant = schema["const"] as? String { return value as? String == constant ? nil : "\(path): is not '\(constant)'" }
    if let values = schema["enum"] as? [String] { return (value as? String).map(values.contains) == true ? nil : "\(path): not one of \(values)" }
    switch schema["type"] as? String {
    case "object":
        guard let object = value as? [String: Any] else { return "\(path): not an object" }
        for key in schema["required"] as? [String] ?? [] where object[key] == nil { return "\(path).\(key): missing" }
        let properties = schema["properties"] as? [String: [String: Any]] ?? [:]
        for (key, inner) in object.sorted(by: { $0.key < $1.key }) {
            if let property = properties[key] {
                if let found = fault(inner, property, root, at: "\(path).\(key)") { return found }
            } else if let extra = schema["additionalProperties"] as? [String: Any] {
                if let found = fault(inner, extra, root, at: "\(path).\(key)") { return found }
            } else { return "\(path).\(key): not allowed" }
        }
        return nil
    case "array":
        guard let list = value as? [Any] else { return "\(path): not a list" }
        return list.enumerated().lazy.compactMap { fault($1, schema["items"] as! [String: Any], root, at: "\(path)[\($0)]") }.first
    case "string": return value is String ? nil : "\(path): not text"
    case "number": return (value as? NSNumber).map { CFGetTypeID($0) != CFBooleanGetTypeID() } == true ? nil : "\(path): not a number"
    case "integer": return (value as? NSNumber).map { CFGetTypeID($0) != CFBooleanGetTypeID() && $0.doubleValue == $0.doubleValue.rounded() } == true ? nil : "\(path): not a whole number"
    case "boolean": return (value as? NSNumber).map { CFGetTypeID($0) == CFBooleanGetTypeID() } == true ? nil : "\(path): not true or false"
    default: return "\(path): the schema says nothing"
    }
}

func object(_ text: String) -> [String: Any] { try! JSONSerialization.jsonObject(with: Data(text.utf8)) as! [String: Any] }

@Suite struct SchemaTests {
    /// A sample lesson the way Claude would send it, without the parts we fill in.
    static func asAnswer(_ id: String) throws -> [String: Any] {
        var lesson = object(try String(contentsOf: SampleTopic.root.appending(path: "sample/lessons/\(id).json"), encoding: .utf8))
        lesson["formatVersion"] = nil
        lesson["id"] = nil
        lesson["sources"] = (lesson["sources"] as! [[String: Any]]).map { source in source.filter { $0.key != "checked" } }
        for section in ["why", "how", "example", "pitfalls", "deeper"] {
            lesson[section] = (lesson[section] as? [[String: Any]] ?? []).map { block in
                block["type"] as? String == "image" ? block.filter { !["credit", "licence"].contains($0.key) } : block
            }
        }
        return ["lesson": lesson, "covers": [String](), "wishes": [String]()]
    }

    @Test(arguments: ["images-and-layers", "gallery-blocks", "gallery-visuals"]) func handWrittenLessonsMatch(id: String) throws {
        let schema = object(try AnswerFormat.lesson.schema)
        #expect(fault(try Self.asAnswer(id), schema, schema) == nil)
    }

    /// Adding a block, visual, question, icon or colour in Swift must not be forgotten here.
    @Test func schemaKnowsEveryKind() throws {
        let definitions = object(try AnswerFormat.lesson.schema)["$defs"] as! [String: Any]
        func constants(_ name: String, _ key: String) -> Set<String> {
            Set(((definitions[name] as! [String: Any])["anyOf"] as! [[String: Any]]).map { (($0["properties"] as! [String: [String: Any]])[key]!["const"] as! String) })
        }
        func values(_ name: String) -> Set<String> { Set((definitions[name] as! [String: Any])["enum"] as! [String]) }
        let sample = TopicLibrary(roots: [SampleTopic.root]).load()[0]
        let lessons = sample.lessons.values.compactMap { if case .ready(let lesson) = $0 { lesson } else { nil } }
        #expect(constants("block", "type") == Set(lessons.flatMap(\.readingBlocks).map(\.content.typeName)))
        #expect(constants("visual", "kind") == Set(lessons.flatMap(\.visuals).map(\.kind.typeName)))
        #expect(constants("question", "type") == Set(lessons.flatMap(\.quiz).map(\.body.typeName)))
        #expect(values("tone") == Set(Tone.allCases.map(\.rawValue)) && values("icon") == Set(NodeIcon.allCases.map(\.rawValue)))
    }

    @Test func wrongAnswersAreRefused() throws {
        let schema = object(try AnswerFormat.lesson.schema)
        func broken(_ change: (inout [String: Any]) -> Void) throws -> String? {
            var answer = try Self.asAnswer("images-and-layers"), lesson = answer["lesson"] as! [String: Any]
            change(&lesson)
            answer["lesson"] = lesson
            return fault(answer, schema, schema)
        }
        #expect(try broken { $0["why"] = [["id": "a", "type": "poem", "text": "x"]] } != nil)
        #expect(try broken { $0["quiz"] = nil }?.contains("quiz: missing") == true)
        #expect(try broken { $0["script"] = "x" }?.contains("script: not allowed") == true)
    }

    /// A repair sends only the parts that change, but each of them whole.
    @Test func changesMayBePartial() throws {
        for format in [AnswerFormat.lessonChanges, .factcheck] {
            let schema = object(try format.schema)
            func answer(_ lesson: String) -> [String: Any] { object(#"{"claims":[],"lesson":\#(lesson)}"#).filter { format == .factcheck || $0.key != "claims" } }
            #expect(fault(answer(#"{"why":[{"id":"a","type":"paragraph","text":"T"}]}"#), schema, schema) == nil)
            #expect(fault(answer(#"{"why":[{"id":"a","type":"paragraph"}]}"#), schema, schema) != nil)
        }
        let whole = object(try AnswerFormat.lesson.schema)
        #expect(fault(object(#"{"lesson":{"why":[]},"covers":[],"wishes":[]}"#), whole, whole) != nil)
    }

    /// What the schema allows must also open in Swift. One small example per format.
    @Test func answersDecode() throws {
        let lesson = #"{"id":"a","title":"A","goal":"G","minutes":8,"essential":true,"dependsOn":[],"items":["i"]}"#
        let examples: [(AnswerFormat, String, (Data) throws -> Void)] = [
            (.collect, #"{"title":"T","summary":"S","sources":[{"id":"s","title":"D","url":"https://d.example","kind":"official","sections":[{"title":"One","items":["i"]},{"title":"Two","items":[],"skipped":"Old"}]}],"items":[{"id":"i","text":"X","level":"basics","sources":["s"]}]}"#,
             { _ = try JSONDecoder().decode(CollectAnswer.self, from: $0) }),
            (.arrange, #"{"modules":[{"id":"m","title":"M","level":"core","lessons":[\#(lesson)]}]}"#, { _ = try JSONDecoder().decode(ArrangeAnswer.self, from: $0) }),
            (.sources, #"{"sources":[{"id":"s","title":"D","url":"https://d.example","kind":"book","version":"2"}],"facts":[{"lesson":"a","text":"F","source":"s","quote":"Q"}],"images":[{"lesson":"a","commonsFile":"File:X.svg","why":"W"}],"videos":[{"lesson":"a","url":"https://v.example","title":"V","why":"W","startMinute":3}],"notFound":["x"]}"#,
             { _ = try JSONDecoder().decode(SourceNotes.self, from: $0) }),
            (.factcheck, #"{"claims":[{"text":"C","verdict":"corrected","source":"https://d.example","note":"N"}]}"#, { _ = try JSONDecoder().decode(CheckAnswer.self, from: $0) }),
            (.gaps, #"{"items":[{"item":"i","covered":false,"missing":"M","newLesson":\#(lesson),"module":"m"}]}"#, { _ = try JSONDecoder().decode(GapAnswer.self, from: $0) }),
        ]
        for (format, text, decode) in examples {
            let schema = object(try format.schema)
            #expect(fault(object(text), schema, schema) == nil, "\(format)")
            #expect(throws: Never.self, "\(format)") { try decode(Data(text.utf8)) }
        }
        #expect(try !AnswerFormat.sources.schema.contains("sceneItem"), "unused parts are left out, to save allowance")
    }
}

@Suite struct LessonAnswerTests {
    static let notes = SourceNotes(
        sources: [NoteSource(id: "docs", title: "Dockerfile reference", url: URL(string: "https://docs.docker.com/reference/dockerfile/")!, kind: .official, version: nil, checked: "2026-12-30")],
        facts: [], images: [], videos: [], notFound: [],
        saved: [SavedImage(lesson: "gallery-blocks", file: "layers.png", why: "W", credit: "Jo", licence: "CC BY 4.0")])

    func read(_ change: (inout [String: Any]) -> Void = { _ in }) throws -> LessonAnswer {
        var answer = try SchemaTests.asAnswer("gallery-blocks"), lesson = answer["lesson"] as! [String: Any]
        answer["covers"] = ["a"]
        change(&lesson)
        answer["lesson"] = lesson
        return try LessonAnswer(reading: JSONSerialization.data(withJSONObject: answer), id: "gallery-blocks", notes: Self.notes, today: "2027-01-01")
    }

    @Test func whatClaudeIsNotAskedForIsFilledIn() throws {
        let answer = try read()
        #expect(answer.lesson.id == "gallery-blocks" && answer.lesson.formatVersion == 1 && answer.covers == ["a"])
        #expect(answer.lesson.sources.first?.checked == "2026-12-30", "the day it was really read")
        let images = answer.lesson.readingBlocks.compactMap { if case .image(let image) = $0.content { image } else { nil } }
        #expect(images.map(\.credit) == ["Jo"] && images.map(\.licence) == ["CC BY 4.0"])
    }

    /// Claude must not be able to make up a credit, an id or a date by sending one anyway.
    @Test func whatItSendsAnywayIsReplaced() throws {
        let lesson = try read { lesson in
            lesson["id"] = "other"
            lesson["sources"] = [["id": "x", "title": "T", "url": "https://elsewhere.example/", "checked": "1999-01-01"]]
        }.lesson
        #expect(lesson.id == "gallery-blocks" && lesson.sources.first?.checked == "2027-01-01")
    }

    @Test func aPictureWeNeverSavedHasNoCredit() throws {
        let lesson = try read { $0["how"] = [["id": "p", "type": "image", "file": "made-up.png", "alt": "A"]] }.lesson
        guard case .image(let image) = lesson.how[0].content else { Issue.record("no image"); return }
        #expect(image.credit.isEmpty)
    }
}
