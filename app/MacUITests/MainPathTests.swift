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

    /// From a topic's name to a finished course, with recorded answers instead of Claude.
    func testAddTopicToPilot() throws {
        continueAfterFailure = false
        let folder = FileManager.default.temporaryDirectory.appending(path: "learnings-ui-\(UUID().uuidString)")
        let recorded = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "Recorded", withExtension: nil))
        let app = XCUIApplication()
        app.launchArguments = ["--support-dir", folder.path, "--fake-claude", recorded.path]
        app.launch()

        let new = app.buttons["new-topic"]
        XCTAssertTrue(new.waitForExistence(timeout: 20))
        new.click()
        let name = app.textFields["topic-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.click()
        name.typeText("Tea")
        app.buttons["add-topic"].click()

        let headline = app.staticTexts["research-headline"]
        XCTAssertTrue(headline.waitForExistence(timeout: 5))
        XCTAssertTrue(waitFor(headline, toRead: "Check the syllabus"), "reads \(text(headline))")
        keepPicture(of: app, "syllabus")
        app.buttons["start-research"].click()
        XCTAssertTrue(waitFor(headline, toRead: "Judge the first lesson"), "reads \(text(headline))")
        keepPicture(of: app, "pilot")

        app.buttons["read-pilot"].click()
        XCTAssertTrue(app.staticTexts["lesson-title"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["report-problem"].waitForExistence(timeout: 5))
        let row = app.descendants(matching: .any)["research-tea"].firstMatch
        row.click()
        XCTAssertTrue(app.buttons["continue-research"].waitForExistence(timeout: 5))
        app.buttons["continue-research"].click()
        XCTAssertTrue(waitFor(row, toRead: "Coverage"), "reads \(text(row))")
        row.click()
        let summary = app.staticTexts["coverage-summary"]
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertTrue(waitFor(summary, toRead: "4 of 4 covered."), "reads \(text(summary))")
        keepPicture(of: app, "coverage")
    }

    /// Research takes days, so a closed window must not end it.
    func testClosingTheWindowKeepsTheAppGoing() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--support-dir", FileManager.default.temporaryDirectory.appending(path: "learnings-ui-\(UUID().uuidString)").path]
        app.launch()
        let new = app.buttons["new-topic"]
        XCTAssertTrue(new.waitForExistence(timeout: 20))
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(new.waitForNonExistence(timeout: 5))
        RunLoop.current.run(until: .now + 1)
        XCTAssertNotEqual(app.state, .notRunning, "it still works in the background")

        // What a click on the Dock icon does.
        let url = try XCTUnwrap(NSRunningApplication.runningApplications(withBundleIdentifier: "io.github.krsubham48.learnings").first?.bundleURL)
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        XCTAssertTrue(new.waitForExistence(timeout: 10), "the window comes back")
    }

    private func keepPicture(of app: XCUIApplication, _ name: String) {
        let picture = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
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
