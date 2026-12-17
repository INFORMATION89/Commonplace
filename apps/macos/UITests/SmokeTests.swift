import XCTest

/// The real app, driven with real input, on a throwaway library. Run in CI (Xcode is needed).
@MainActor
final class SmokeTests: XCTestCase {
    private let folder = "/private/tmp/commonplace-uitest-\(UUID().uuidString)"

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["COMMONPLACE_DATA_DIR"] = folder
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES"]
        app.launch()
        return app
    }

    // Rows are found by identifier, not by their words: a row reads as one combined element.
    private func rows(_ app: XCUIApplication) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'noteRow.'"))
    }

    private func savedText() -> String {
        let library = URL(filePath: folder).appending(path: "Library")
        let files =
            (try? FileManager.default.contentsOfDirectory(at: library, includingPropertiesForKeys: nil)) ?? []
        return files.compactMap { try? String(contentsOf: $0, encoding: .utf8) }.joined(separator: "\n")
    }

    func testTypedTextSurvivesQuitAndRelaunch() {
        let app = launch()
        XCTAssertTrue(
            app.staticTexts["evaluationLabel"].waitForExistence(timeout: 30),
            "the window must say it is the evaluation library")
        let first = rows(app).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 30), "the starter notes are listed")
        first.click()

        let editor = app.textViews["Note text"]
        XCTAssertTrue(editor.waitForExistence(timeout: 30))
        editor.click()
        app.typeKey(.downArrow, modifierFlags: .command)
        app.typeText("remember the milk")

        app.typeKey("q", modifierFlags: .command)
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 30))
        XCTAssertTrue(savedText().contains("remember the milk"), "the text is in the file after quitting")

        let again = launch()
        let reopened = again.textViews["Note text"]
        // The note that was open comes back by itself, with its text.
        XCTAssertTrue(reopened.waitForExistence(timeout: 30))
        let predicate = NSPredicate(format: "value CONTAINS 'remember the milk'")
        expectation(for: predicate, evaluatedWith: reopened)
        waitForExpectations(timeout: 30)
        XCTAssertGreaterThan(rows(again).count, 0)
        again.terminate()
    }

    func testANewNoteTakesItsTitleAndDeletingOffersUndo() {
        let app = launch()
        XCTAssertTrue(rows(app).firstMatch.waitForExistence(timeout: 30))
        let before = rows(app).count
        app.typeKey("n", modifierFlags: .command)
        let title = app.textViews["Note title"]
        XCTAssertTrue(title.waitForExistence(timeout: 30))
        app.typeText("Garden plans\r")
        app.typeText("tomatoes")
        app.typeKey(.delete, modifierFlags: [.command, .option])
        let undo = app.buttons["undoDelete"]
        XCTAssertTrue(undo.waitForExistence(timeout: 30))
        undo.click()
        XCTAssertTrue(app.textViews["Note text"].waitForExistence(timeout: 30))
        XCTAssertEqual(rows(app).count, before + 1)
        XCTAssertTrue(savedText().contains("tomatoes"))
        app.terminate()
    }
}
