import XCTest

/// Reading, answering and finishing a lesson in the real app.
@MainActor final class MainPathTests: XCTestCase {
    func testReadAnswerAndFinish() {
        continueAfterFailure = false
        let folder = FileManager.default.temporaryDirectory.appending(path: "learnings-ui-\(UUID().uuidString)")
        let app = XCUIApplication()
        app.launchArguments = ["--support-dir", folder.path]
        app.launch()

        let row = app.descendants(matching: .any)["lesson-gallery-visuals"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        row.click()
        XCTAssertTrue(waitFor(app.staticTexts["lesson-title"], toRead: "Every visual"))

        // The arrow keys step the visual that is on screen.
        let step = app.staticTexts.matching(identifier: "visual-step").firstMatch
        XCTAssertTrue(step.waitForExistence(timeout: 5))
        let reader = app.scrollViews.containing(.staticText, identifier: "visual-step").firstMatch
        for _ in 0..<15 where !step.isHittable { reader.scroll(byDeltaX: 0, deltaY: -60) }
        app.typeKey(.rightArrow, modifierFlags: [])
        XCTAssertTrue(waitFor(step, toRead: "2 of 4"), "reads \(text(step))")

        // Typing a space in an answer is only a space.
        let field = app.textFields["complete-field"]
        for _ in 0..<80 where !(field.exists && field.isHittable) { reader.scroll(byDeltaX: 0, deltaY: -400) }
        field.click()
        field.typeText("docker run")
        XCTAssertEqual(field.value as? String, "docker run")
        app.typeKey(.leftArrow, modifierFlags: [])
        XCTAssertEqual(text(step), "2 of 4")
        app.typeKey(.return, modifierFlags: [])
        let correct = NSPredicate(format: "value BEGINSWITH 'Correct' OR label BEGINSWITH 'Correct'")
        XCTAssertTrue(app.staticTexts.matching(correct).firstMatch.waitForExistence(timeout: 5))

        let done = app.buttons["mark-done"]
        for _ in 0..<40 where !done.isHittable { reader.scroll(byDeltaX: 0, deltaY: -400) }
        done.click()
        XCTAssertTrue(waitFor(row, toRead: "Every visual, done"), "reads \(text(row))")

        app.terminate()
        app.launch()
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        XCTAssertTrue(waitFor(row, toRead: "Every visual, done"), "after a restart it reads \(text(row))")
    }

    private func text(_ element: XCUIElement) -> String {
        let value = element.value as? String ?? ""
        return value.isEmpty ? element.label : value
    }

    private func waitFor(_ element: XCUIElement, toRead expected: String) -> Bool {
        for _ in 0..<50 {
            if text(element) == expected || element.label == expected { return true }
            RunLoop.current.run(until: .now + 0.1)
        }
        return false
    }
}
