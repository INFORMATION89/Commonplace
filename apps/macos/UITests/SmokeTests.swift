import XCTest

@MainActor
final class SmokeTests: XCTestCase {
    func testTypedTextSurvivesQuitAndRelaunch() {
        // A throwaway folder: the test never touches real notes.
        let app = XCUIApplication()
        app.launchEnvironment["COMMONPLACE_DATA_DIR"] = "/private/tmp/commonplace-uitest-\(UUID().uuidString)"
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES"]
        app.launch()

        let newNote = app.buttons["newNote"].firstMatch
        XCTAssertTrue(newNote.waitForExistence(timeout: 30))
        newNote.click()

        let editor = app.textViews.firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        editor.click()
        // Below the id lines the new note starts with.
        app.typeKey(.downArrow, modifierFlags: .command)
        app.typeText("temporary")
        app.typeKey("z", modifierFlags: .command)
        XCTAssertFalse((editor.value as? String ?? "").hasSuffix("temporary"))
        app.typeKey("z", modifierFlags: [.shift, .command])
        XCTAssertTrue((editor.value as? String ?? "").hasSuffix("temporary"))
        app.typeKey(.delete, modifierFlags: .command)
        XCTAssertTrue((editor.value as? String ?? "").hasSuffix("---\n"))
        app.typeText("remember the milk")

        app.typeKey("q", modifierFlags: .command)
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 30))
        app.launch()

        // Mac static text reports its words as the value.
        let title = NSPredicate(format: "value == %@ OR label BEGINSWITH %@", "Untitled", "Untitled")
        let row = app.windows.staticTexts.matching(title).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 30))
        row.click()
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        let text = editor.value as? String ?? ""
        XCTAssertTrue(text.hasSuffix("remember the milk"))
        app.terminate()
    }
}
