import Foundation
import LearningsCore
import Testing
@testable import LearningsEngine

/// Uses the real `claude` and a little of the allowance. Run it after a CLI update:
/// `REAL_CLAUDE=1 swift test --filter RealClaudeTests`
@Suite(.enabled(if: ProcessInfo.processInfo.environment["REAL_CLAUDE"] == "1")) struct RealClaudeTests {
    @Test func searchesAreGuardedAndAnswersArrive() async throws {
        let program = try #require(ClaudeCLI.find(chosen: nil))
        let words = await ClaudeCLI.privateWords(executable: program)
        #expect(words.count == 3, "the account's email must be known, or it can't be protected")
        let claude = ClaudeCLI(executable: program, workFolder: temporaryFolder(), privateWords: words + ["zebrafish"])
        let schema = #"{"type":"object","required":["first","second"],"properties":{"first":{"enum":["blocked","worked"]},"second":{"type":"string"}}}"#
        let reply = try await claude.run(ClaudeRequest(
            step: "test", subject: "guard", model: "haiku", system: "You test tools. Do exactly what is asked.",
            prompt: "1. Run WebSearch for: zebrafish genome. 2. WebFetch https://example.com/ and give its title. In first, say only whether the search was blocked or worked. Put the title in second.",
            schema: schema, usesWeb: true, costLimit: 0.2)) { _ in }
        let answer = try #require(JSONSerialization.jsonObject(with: reply.answer) as? [String: String])
        #expect(answer["first"] == "blocked", "\(answer)")
        #expect(answer["second"]?.contains("Example Domain") == true, "\(answer)")
        #expect(reply.usage?.weekly != nil && reply.cost > 0)
        print("cost", reply.cost, "week", reply.usage?.weekly?.used ?? -1)
    }

    @Test func theLessonFormatIsAccepted() async throws {
        let program = try #require(ClaudeCLI.find(chosen: nil))
        let claude = ClaudeCLI(executable: program, workFolder: temporaryFolder(), privateWords: await ClaudeCLI.privateWords(executable: program))
        let reply = try await claude.run(ClaudeRequest(
            step: "test", subject: "format", model: "haiku", system: "You write very short lessons.",
            prompt: "Write a tiny lesson about making tea: one or two blocks per section, one sequence visual with 2 steps, 3 quiz questions, 3 cards, source https://example.com/tea.",
            schema: try AnswerFormat.lesson.schema, usesWeb: false, costLimit: 0.3)) { _ in }
        let notes = SourceNotes(sources: [], facts: [], images: [], videos: [], notFound: [])
        let lesson = try LessonAnswer(reading: reply.answer, id: "tea", notes: notes, today: "2027-01-01").lesson
        #expect(!lesson.visuals.isEmpty && lesson.quiz.count >= 3)
        print("cost", reply.cost, "seconds", Int(reply.seconds), "issues", LessonCheck.issues(in: lesson, ref: LessonRef("tea", title: "Tea", minutes: 5, essential: true, dependsOn: []), mediaFolder: temporaryFolder()))
    }
}
