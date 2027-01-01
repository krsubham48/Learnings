import Foundation
import Testing
@testable import LearningsCore

@Suite struct TopicLibraryTests {
    let root = FileManager.default.temporaryDirectory.appending(path: "learnings-\(UUID().uuidString)")

    func write(_ text: String, _ path: String, in base: URL? = nil) throws {
        let file = (base ?? root).appending(path: path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    func topicJSON(title: String = "T", lessons: [String]) -> String {
        let refs = lessons.map { #"{"id":"\#($0)","title":"\#($0)","minutes":5}"# }.joined(separator: ",")
        return #"{"formatVersion":1,"id":"t","title":"\#(title)","summary":"S","levels":[{"id":"basics","modules":[{"id":"m","title":"M","lessons":[\#(refs)]}]}]}"#
    }

    let lesson = #"{"formatVersion":1,"id":"a","point":"P"}"#

    @Test func damagedLessonDoesNotHideTheOthers() throws {
        try write(topicJSON(lessons: ["a", "b"]), "t/topic.json")
        try write(lesson, "t/lessons/a.json")
        try write("{", "t/lessons/b.json")
        let topic = try #require(TopicLibrary(roots: [root]).load().first)
        guard case .ready(let a) = topic.lessons["a"] else { Issue.record("a should open"); return }
        #expect(a.point == "P")
        guard case .broken(let message) = topic.lessons["b"] else { Issue.record("b should be broken"); return }
        #expect(!message.isEmpty)
    }

    @Test func newerFormatSaysSo() throws {
        try write(topicJSON(lessons: ["a"]), "t/topic.json")
        try write(#"{"formatVersion":2,"somethingNew":true}"#, "t/lessons/a.json")
        let topic = try #require(TopicLibrary(roots: [root]).load().first)
        guard case .broken(let message) = topic.lessons["a"] else { Issue.record("should be broken"); return }
        #expect(message == "This lesson needs a newer version of Learnings.")
    }

    @Test func unwrittenLessonIsMissing() throws {
        try write(topicJSON(lessons: ["a"]), "t/topic.json")
        guard case .missing = try #require(TopicLibrary(roots: [root]).load().first).lessons["a"] else { Issue.record("should be missing"); return }
    }

    @Test func folderWithoutTopicFileIsSkipped() throws {
        try write("x", "notes/readme.txt")
        #expect(TopicLibrary(roots: [root, root.appending(path: "nowhere")]).load().isEmpty)
    }

    @Test func damagedTopicFileIsShownNotHidden() throws {
        try write("{", "docker/topic.json")
        let topic = try #require(TopicLibrary(roots: [root]).load().first)
        #expect(topic.id == "docker" && topic.problem != nil && topic.topic.lessons.isEmpty)
    }

    @Test func laterRootWins() throws {
        let second = root.appending(path: "second"), first = root.appending(path: "first")
        try write(topicJSON(title: "Old", lessons: []), "t/topic.json", in: first)
        try write(topicJSON(title: "New", lessons: []), "t/topic.json", in: second)
        #expect(TopicLibrary(roots: [first, second]).load().map(\.topic.title) == ["New"])
    }

    @Test func incompleteLessonOpensButNeedsAttention() throws {
        try write(topicJSON(lessons: ["a"]), "t/topic.json")
        try write(lesson, "t/lessons/a.json")
        let topic = try #require(TopicLibrary(roots: [root]).load().first)
        guard case .ready = topic.lessons["a"] else { Issue.record("a should open"); return }
        #expect(topic.attention["a"]?.contains { $0.path == "example" && $0.message == "is empty" } == true)
    }

    @Test func soundLessonsNeedNoAttention() {
        #expect(LessonValidatorTests.sample.attention.isEmpty)
    }

    @Test(arguments: [
        ("https://docs.docker.com/", true), ("HTTPS://docs.docker.com/", true), ("http://docs.docker.com/", false),
        ("file:///System/Applications/Calculator.app", false), ("shortcuts://run-shortcut?name=x", false), ("https:", false),
    ]) func onlySecureWebAddressesAreLinks(address: String, isWeb: Bool) throws {
        #expect(try #require(URL(string: address)).isWeb == isWeb)
    }

    @Test(arguments: [("layers.png", true), ("../../../secret.png", false), ("a/b.png", false), (".hidden", false), ("..", false), ("", false)])
    func imagesComeOnlyFromTheMediaFolder(file: String, isAllowed: Bool) {
        let image = ImageBlock(file: file, alt: "A", credit: "C", licence: "L")
        #expect((image.location(in: URL(filePath: "/media")) != nil) == isAllowed)
    }

    /// Lesson ids come from Claude, and an id is used as a file name.
    @Test func unsafeLessonIDsAreNeverRead() throws {
        try write(topicJSON(lessons: ["../../secret"]), "t/topic.json")
        try write(lesson, "secret.json")
        let topic = try #require(TopicLibrary(roots: [root]).load().first)
        guard case .broken(let reason) = topic.lessons["../../secret"] else { Issue.record("it must not open"); return }
        #expect(reason.contains("letters, numbers and dashes"))
    }

    @Test func oneTopicLoadsOnItsOwn() throws {
        try write(topicJSON(lessons: ["a"]), "t/topic.json")
        try write(lesson, "t/lessons/a.json")
        #expect(TopicLibrary(roots: []).load(folder: root.appending(path: "t"))?.id == "t")
        #expect(TopicLibrary(roots: []).load(folder: root.appending(path: "nothing")) == nil)
    }
}
