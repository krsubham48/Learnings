import Foundation
import LearningsCore
import Testing
@testable import LearningsEngine

/// A syllabus without faults: one lesson per level and three sources.
func goodSyllabus() -> Syllabus {
    let ids = ["boil", "steep", "blend", "trade"]
    func source(_ id: String, _ kind: SourceKind, _ items: [String]) -> SyllabusSource {
        SyllabusSource(id: id, title: id, url: URL(string: "https://\(id).example/")!, kind: kind, version: nil, sections: [SourceSection(title: "All", items: items, skipped: nil)])
    }
    return Syllabus(
        title: "Tea", summary: "All about tea.",
        sources: [source("docs", .official, ids), source("book", .book, ["boil"]), source("exam", .exam, ["steep"])],
        items: zip(ids, LevelID.allCases).map { id, level in
            ChecklistItem(id: id, text: "Can \(id)", level: level, sources: ["docs"] + (id == "boil" ? ["book"] : id == "steep" ? ["exam"] : []))
        },
        modules: zip(ids, LevelID.allCases).map { id, level in
            PlannedModule(id: "m-\(id)", title: id, level: level, lessons: [
                PlannedLesson(id: "l-\(id)", title: id, goal: "Can \(id)", essential: level == .basics, dependsOn: id == "steep" ? ["l-boil"] : id == "blend" ? ["l-steep"] : [], items: [id]),
            ])
        })
}

@Suite struct SyllabusTests {
    @Test func theGoodOneHasNoFaults() { #expect(goodSyllabus().issues() == []) }

    struct Case: CustomTestStringConvertible, Sendable {
        var name: String, says: String
        var change: @Sendable (inout Syllabus) -> Void
        init(_ name: String, says: String, _ change: @escaping @Sendable (inout Syllabus) -> Void) { (self.name, self.says, self.change) = (name, says, change) }
        var testDescription: String { name }
    }

    @Test(arguments: [
        Case("unsafe lesson id", says: "small letters, numbers and dashes") { $0.modules[0].lessons[0].id = "../x" },
        Case("unsafe item id", says: "small letters, numbers and dashes") { $0.items[0].id = "A b" },
        Case("the same lesson twice", says: "more than once") { $0.modules[1].lessons[0].id = "l-boil" },
        Case("section dropped silently", says: "'All' of 'book'") { $0.sources[1].sections[0].items = [] },
        Case("section points nowhere", says: "'ghost'") { $0.sources[1].sections[0].items = ["ghost"] },
        Case("source without contents", says: "table of contents") { $0.sources[1].sections = [] },
        Case("item without a source", says: "no source") { $0.items[0].sources = [] },
        Case("item from an unknown source", says: "'ghost'") { $0.items[0].sources = ["ghost"] },
        Case("item nobody teaches", says: "no lesson teaches") { $0.items.append(ChecklistItem(id: "extra", text: "X", level: .core, sources: ["docs"])) },
        Case("two sources", says: "at least 3 sources") { $0.sources.removeLast() },
        Case("nothing official", says: "official") { $0.sources[0].kind = .book },
        Case("not a web address", says: "https") { $0.sources[0].url = URL(string: "file:///etc/hosts")! },
        Case("no expert lessons", says: "expert") { $0.modules.removeLast(); $0.items.removeLast() },
        Case("lesson teaches nothing", says: "1 to 6") { $0.modules[3].lessons[0].items = [] },
        Case("lesson teaches an unknown item", says: "'ghost'") { $0.modules[3].lessons[0].items = ["trade", "ghost"] },
        Case("lesson too long", says: "5 to 10 minutes") { $0.modules[0].lessons[0].minutes = 20 },
        Case("everything essential", says: "half") { s in for m in s.modules.indices { s.modules[m].lessons[0].essential = true } },
        Case("nothing essential", says: "essential") { $0.modules[0].lessons[0].essential = false },
        Case("unknown dependency", says: "'ghost'") { $0.modules[0].lessons[0].dependsOn = ["ghost"] },
        Case("dependency comes later", says: "come before") { $0.modules[0].lessons[0].dependsOn = ["l-blend"] },
        Case("a lesson for every item", says: "too many") { s in
            for n in 0..<24 {
                s.items.append(ChecklistItem(id: "i\(n)", text: "T", level: .core, sources: ["docs"]))
                s.modules[n % 4].lessons.append(PlannedLesson(id: "n\(n)", title: "N", goal: "G", items: ["i\(n)"]))
            }
        },
        Case("module too large", says: "1 to 7 lessons") { s in
            for n in 0..<8 { s.modules[3].lessons.append(PlannedLesson(id: "n\(n)", title: "N", goal: "G", items: ["trade"])) }
        },
    ]) func faultsAreFound(_ item: Case) {
        var syllabus = goodSyllabus()
        item.change(&syllabus)
        let messages = syllabus.issues().map { "\($0.path): \($0.message)" }
        #expect(messages.contains { $0.contains(item.says) }, "\(messages)")
    }

    // MARK: Editing

    @Test func removingALessonCleansUpAfterIt() {
        var syllabus = goodSyllabus()
        syllabus.remove(lesson: "l-steep")
        #expect(syllabus.lessons.map(\.id) == ["l-boil", "l-blend", "l-trade"])
        #expect(syllabus.lessons[1].dependsOn == ["l-boil"], "what it needed is still needed")
        #expect(syllabus.items.filter { $0.leftOut == true }.map(\.id) == ["steep"])
        #expect(syllabus.modules.map(\.id) == ["m-boil", "m-blend", "m-trade"], "an empty module goes too")
        #expect(!syllabus.issues().contains { $0.message.contains("no lesson teaches") })
    }

    @Test func anItemTaughtElsewhereIsNotLeftOut() {
        var syllabus = goodSyllabus()
        syllabus.modules[2].lessons[0].items.append("steep")
        syllabus.remove(lesson: "l-steep")
        #expect(syllabus.items.allSatisfy { $0.leftOut != true })
    }

    @Test func addingALessonPutsItOnTheChecklist() throws {
        var syllabus = goodSyllabus()
        let id = syllabus.add(title: "Iced tea!", goal: "Can make iced tea", to: "m-steep")
        #expect(id == "iced-tea" && syllabus.modules[1].lessons.map(\.id) == ["l-steep", "iced-tea"])
        let item = try #require(syllabus.items.last)
        #expect(item.text == "Can make iced tea" && item.level == .core && syllabus.lessons.first { $0.id == id }?.items == [item.id])
        #expect(syllabus.add(title: "Iced tea", goal: "G", to: "m-steep") == "iced-tea-2")
    }

    @Test func movingALessonDropsDependenciesThatNowComeLater() {
        var syllabus = goodSyllabus()
        syllabus.move(lesson: "l-boil", to: "m-blend", at: 0)
        #expect(syllabus.lessons.map(\.id) == ["l-steep", "l-boil", "l-blend", "l-trade"])
        #expect(syllabus.lessons[0].dependsOn == [])
        syllabus.move(lesson: "l-blend", to: "m-blend", at: 0)
        #expect(syllabus.lessons.map(\.id) == ["l-steep", "l-blend", "l-boil", "l-trade"])
    }

    @Test func topicFileMatchesTheSyllabus() {
        var syllabus = goodSyllabus()
        syllabus.setEssential(true, lesson: "l-blend")
        let topic = syllabus.topic(id: "tea")
        #expect(topic.id == "tea" && topic.title == "Tea" && topic.levels.map(\.id) == LevelID.allCases)
        #expect(topic.lessons.map(\.id) == syllabus.lessons.map(\.id) && topic.lessons[2].essential && topic.lessons[1].dependsOn == ["l-boil"])
    }

    // MARK: Asking Claude

    static func collected() -> Syllabus { var s = goodSyllabus(); s.modules = []; return s }
    static func arranged(_ s: Syllabus = goodSyllabus()) -> String { json(["modules": s.modules]) }

    @Test func aGoodAnswerNeedsOneRun() async throws {
        let claude = FakeClaude([.json(json(Self.collected())), .json(Self.arranged())])
        let steps = steps(claude)
        let syllabus = try await steps.arrange(steps.collect(topic: "Tea", focus: "green tea"))
        #expect(syllabus == goodSyllabus())
        #expect(claude.asked.map(\.step) == ["collect", "arrange"] && claude.asked.map(\.usesWeb) == [true, false] && claude.asked.allSatisfy { $0.model == "opus" })
        #expect(claude.asked[0].prompt.contains("Tea") && claude.asked[0].prompt.contains("green tea") && claude.asked[1].prompt.contains("Can steep"))
        #expect(steps.store.runs().map(\.step) == ["collect", "arrange"] && steps.store.runs()[0].usage == UsageTests.usage(0.1, 0.2))
        #expect(!claude.asked.contains { $0.prompt.contains("{{") || $0.system.contains("{{") }, "a blank was not filled in")
    }

    @Test func onlyTheMissingPartsAreAskedForAgain() async throws {
        var first = Self.collected()
        first.sources[1].sections[0].items = []
        let repair = #"{"title":"Tea","summary":"x","sources":[{"id":"book","title":"book","url":"https://book.example/","kind":"book","sections":[{"title":"All","items":[],"skipped":"Only recipes"}]}],"items":[]}"#
        let claude = FakeClaude([.json(json(first)), .json(repair)])
        let syllabus = try await steps(claude).collect(topic: "Tea", focus: "")
        #expect(claude.asked[1].prompt.contains("'All' of 'book'"))
        #expect(syllabus.sources[1].sections == [SourceSection(title: "All", items: [], skipped: "Only recipes")] && syllabus.sources.count == 3 && syllabus.items.count == 4)
    }

    @Test func faultsGoBackAtMostTwiceAndTheWorkIsKept() async throws {
        var bad = Self.collected()
        bad.items[0].sources = []
        bad.sources[0].sections[0].items.removeFirst()
        bad.sources[1].sections[0] = SourceSection(title: "All", items: [], skipped: "no")
        let folder = temporaryFolder(), claude = FakeClaude(Array(repeating: .json(json(bad)), count: 9))
        let problem = await #expect(throws: StepProblem.self) { try await steps(claude, in: folder).collect(topic: "Tea", focus: "") }
        #expect(claude.asked.count == 3 && problem?.issues.first?.message.contains("no source") == true)
        // Trying again continues from what was found instead of searching everything again.
        let again = FakeClaude([.json(#"{"title":"Tea","summary":"All about tea.","sources":[],"items":[{"id":"boil","text":"Can boil","level":"basics","sources":["docs"]}]}"#)])
        #expect(try await steps(again, in: folder).collect(topic: "Tea", focus: "").items.count == 4)
        #expect(again.asked.count == 1 && again.asked[0].prompt.contains("no source"))
    }

    @Test func anArrangementIsRepairedToo() async throws {
        var bad = goodSyllabus()
        bad.modules[0].lessons[0].dependsOn = ["l-trade"]
        let claude = FakeClaude([.json(Self.arranged(bad)), .json(Self.arranged())])
        #expect(try await steps(claude).arrange(Self.collected()) == goodSyllabus())
        #expect(claude.asked[1].prompt.contains("come before"))
    }

    @Test func levelsAreAlwaysInOrder() async throws {
        var mixed = goodSyllabus()
        mixed.modules.reverse()
        #expect(try await steps(FakeClaude([.json(Self.arranged(mixed))])).arrange(Self.collected()).modules.map(\.level) == LevelID.allCases)
    }

    @Test func otherProblemsPassThrough() async {
        await #expect(throws: ClaudeProblem.signedOut) { try await steps(FakeClaude([.problem(.signedOut)])).collect(topic: "Tea", focus: "") }
        let claude = FakeClaude(Array(repeating: .problem(.noValidAnswer), count: 5))
        await #expect(throws: ClaudeProblem.noValidAnswer) { try await steps(claude).collect(topic: "Tea", focus: "") }
        #expect(claude.asked.count == 3)
    }
}

@Suite struct SafeIDTests {
    @Test(arguments: [
        ("Docker", "docker"), ("C++", "c-plus-plus"), ("C#", "c-sharp"), ("Network Security", "network-security"), ("../x", "x"), ("R&D", "r-and-d"), ("Café ☕️", "cafe"),
        ("🐳", "topic"), ("", "topic"), ("  ", "topic"), (".NET", "net"), ("CI/CD", "ci-cd"),
    ]) func namesBecomeSafe(name: String, id: String) { #expect(name.safeID() == id) }

    @Test(arguments: [String(repeating: "long ", count: 60), String(repeating: "x", count: 300), "机器学习", "Дocker"]) func alwaysSafe(name: String) {
        #expect(name.safeID().isSafeID && name.safeID(taken: [name.safeID()]).isSafeID, "\(name.safeID())")
    }

    @Test func aTakenNameGetsANumber() { #expect("Docker".safeID(taken: ["docker", "docker-2"]) == "docker-3") }
}
