import CommonplaceCore
import Foundation
import XCTest

/// The app's workflows against the real core and a temporary library.
@MainActor
final class NotesModelTests: XCTestCase {
    private var paths = AppPaths(root: URL.temporaryDirectory)

    override func setUp() async throws {
        paths = AppPaths(
            root: URL.temporaryDirectory.appending(
                path: "commonplace-tests/\(UUID().uuidString)", directoryHint: .isDirectory))
    }

    override func tearDown() async throws {
        setLibraryWritable(true)
        try? FileManager.default.removeItem(at: paths.root)
    }

    private func start(autosaveDelay: Duration = .seconds(60)) throws -> NotesModel {
        let model = NotesModel(store: try NoteStore(paths: paths), autosaveDelay: autosaveDelay)
        model.load()
        return model
    }

    private func file(_ name: String) -> URL { paths.library.appending(path: name) }

    private func write(_ name: String, _ text: String) throws {
        try FileManager.default.createDirectory(at: paths.library, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file(name))
    }

    private func text(_ name: String) throws -> String {
        String(decoding: try Data(contentsOf: file(name)), as: UTF8.self)
    }

    private func bytes(_ name: String) throws -> [UInt8] { Array(try Data(contentsOf: file(name))) }

    private func noteFiles() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: paths.library.path(percentEncoded: false))
            .sorted()
    }

    private func type(_ model: NotesModel, _ more: String) { model.edit(model.editorText + more) }

    private func setLibraryWritable(_ writable: Bool) {
        try? FileManager.default.setAttributes(
            [.posixPermissions: writable ? 0o700 : 0o500],
            ofItemAtPath: paths.library.path(percentEncoded: false))
    }

    private func id(_ model: NotesModel, titled title: String) throws -> String {
        try XCTUnwrap(model.notes.first { $0.title == title }?.id)
    }

    func testCreateTypeSaveAndRestartKeepsTheNote() throws {
        let model = try start()
        XCTAssertTrue(model.newNote())
        type(model, "hello\nworld")
        XCTAssertEqual(model.state, .saving)
        XCTAssertEqual(model.save(), .saved)
        XCTAssertEqual(model.stateText, "Saved")
        let written = try text("Untitled.md")
        XCTAssertTrue(written.hasSuffix("---\nhello\nworld"))

        let restarted = try start()
        XCTAssertEqual(restarted.notes.count, 1)
        XCTAssertTrue(restarted.openNote(restarted.notes[0].id))
        XCTAssertEqual(restarted.editorText, written)
        XCTAssertFalse(restarted.hasUnsavedChanges)
    }

    func testTypingIsSavedByItself() async throws {
        let model = try start(autosaveDelay: .milliseconds(10))
        model.newNote()
        type(model, "autosaved")

        for _ in 0..<500 where model.state != .saved {
            try await Task.sleep(for: .milliseconds(10))
        }

        XCTAssertEqual(model.state, .saved)
        XCTAssertTrue(try text("Untitled.md").hasSuffix("autosaved"))
    }

    func testOpeningWritesNothingAndAnEditKeepsEveryOtherByte() throws {
        // A byte-order mark, all three kinds of line break, and a trailing space.
        let body = "one \r\ntwo\rthree\nfour\r\n"
        try write("Mine.md", "\u{FEFF}" + body)
        let original = try bytes("Mine.md")

        let model = try start()
        XCTAssertTrue(model.openNote(try id(model, titled: "Mine")))
        XCTAssertEqual(model.save(), .clean)
        XCTAssertEqual(try bytes("Mine.md"), original)

        type(model, "five")
        XCTAssertEqual(model.save(), .saved)
        let saved = try bytes("Mine.md")
        XCTAssertTrue(saved.starts(with: Array("\u{FEFF}---\r\nid: ".utf8)))
        XCTAssertEqual(saved.suffix(body.utf8.count + 11), ArraySlice("\r\n---\r\n\(body)five".utf8))
        XCTAssertEqual(
            model.editorText, LineEndings.forEditor(String(decoding: saved.dropFirst(3), as: UTF8.self)))
        XCTAssertFalse(model.hasUnsavedChanges)
    }

    func testTwoRapidEditsPreserveMixedBreaksBetweenThem() throws {
        let middle = "\r\n**café**  \n日本語\r👩🏽‍💻\r\n"
        try write("Mixed.md", "\u{FEFF}first" + middle + "last")
        let model = try start()
        model.openNote(try id(model, titled: "Mixed"))
        model.edit(model.editorText.replacingOccurrences(of: "first", with: "one"))
        model.edit(model.editorText.replacingOccurrences(of: "last", with: "two"))
        XCTAssertEqual(model.save(), .saved)
        let result = try bytes("Mixed.md")
        XCTAssertTrue(result.starts(with: [0xEF, 0xBB, 0xBF]))
        XCTAssertTrue(
            result.suffix(("one" + middle + "two").utf8.count).elementsEqual(
                ("one" + middle + "two").utf8))
    }

    func testEmptyLargeAndCanonicallyEquivalentText() throws {
        try write("Empty.md", "")
        let model = try start()
        XCTAssertTrue(model.openNote(try id(model, titled: "Empty")))
        XCTAssertEqual(model.save(), .clean)
        XCTAssertEqual(try bytes("Empty.md"), [])
        let large = String(repeating: "📝 字 **bold**  \n", count: 65536)
        model.edit(large + "é")
        XCTAssertEqual(model.save(), .saved)
        model.edit(String(model.editorText.dropLast()) + "e\u{301}")
        XCTAssertEqual(model.save(), .saved)
        XCTAssertTrue(try text("Empty.md").utf8.elementsEqual(model.editorText.utf8))
        XCTAssertTrue(model.editorText.utf8.suffix(3).elementsEqual("e\u{301}".utf8))
    }

    func testConflictCancelsPendingDeleteAndKeepsBothNotes() throws {
        let model = try start()
        model.newNote()
        type(model, "unsaved edit")
        try write("Untitled.md", "external edit")
        XCTAssertFalse(model.delete())
        XCTAssertEqual(model.state, .conflict)
        XCTAssertEqual(try text("Untitled.md"), "external edit")
        XCTAssertTrue(model.editorText.hasSuffix("unsaved edit"))
        XCTAssertEqual(model.notes.count, 2)
        model.showDeleted()
        XCTAssertTrue(model.deleted.isEmpty)
    }

    func testRecoveryRefusesALinkIntoTheLibrary() throws {
        let model = try start()
        model.newNote()
        type(model, "private")
        try FileManager.default.createSymbolicLink(at: paths.recovered, withDestinationURL: paths.library)
        XCTAssertFalse(model.keepRecoveryCopy())
        XCTAssertEqual(try noteFiles(), ["Untitled.md"])
        XCTAssertTrue(model.hasUnsavedChanges)
    }

    func testSwitchingNotesSavesTheFirstOne() throws {
        let model = try start()
        model.newNote()
        let first = try XCTUnwrap(model.openID)
        type(model, "first text")
        model.newNote()

        XCTAssertTrue(try text("Untitled.md").hasSuffix("first text"))
        XCTAssertEqual(model.notes.count, 2)
        XCTAssertNotEqual(model.openID, first)
        model.openNote(first)
        XCTAssertTrue(model.editorText.hasSuffix("first text"))
    }

    func testRenameKeepsTheTextAndReportsABadName() throws {
        let model = try start()
        model.newNote()
        type(model, "body")
        XCTAssertTrue(model.rename(to: "Plans: 2027"))
        XCTAssertEqual(model.openTitle, "Plans- 2027")
        XCTAssertTrue(try text("Plans- 2027.md").hasSuffix("body"))

        XCTAssertFalse(model.rename(to: "..."))
        XCTAssertEqual(model.notice?.kind, .error)
        XCTAssertEqual(try noteFiles(), ["Plans- 2027.md"])
    }

    func testRenameNeverReplacesAnotherNote() throws {
        try write("First.md", "first")
        try write("Second.md", "second")
        let model = try start()
        model.openNote(try id(model, titled: "Second"))

        for taken in ["First", "first"] {
            XCTAssertFalse(model.rename(to: taken))
            XCTAssertEqual(model.notice?.message, "A note with that name already exists.")
            XCTAssertEqual(try text("First.md"), "first")
            XCTAssertEqual(try text("Second.md"), "second")
        }

        XCTAssertTrue(model.rename(to: "Third"))
        XCTAssertEqual(try text("Third.md"), "second")
        XCTAssertEqual(try noteFiles(), ["First.md", "Third.md"])
    }

    func testAStaleWriteIsRefusedAndShownAsANotice() throws {
        let model = try start()
        model.newNote()
        type(model, "mine")
        try write("Untitled.md", "theirs")

        XCTAssertEqual(model.save(), .conflict)

        XCTAssertEqual(try text("Untitled.md"), "theirs")
        XCTAssertEqual(model.state, .conflict)
        XCTAssertTrue(model.openTitle.hasPrefix("Untitled (conflict "))
        XCTAssertTrue(model.editorText.hasSuffix("mine"))
        XCTAssertEqual(model.notice?.kind, .warning)
        XCTAssertTrue(try XCTUnwrap(model.notice?.message).contains("\(model.openTitle).md"))
        XCTAssertEqual(model.notes.count, 2)
    }

    func testRefreshShowsAnOutsideChangeAndAnOutsideDelete() throws {
        let model = try start()
        model.newNote()
        let edited = try text("Untitled.md") + "from elsewhere"
        try write("Untitled.md", edited)

        model.refresh()
        XCTAssertEqual(model.editorText, edited)

        try FileManager.default.removeItem(at: file("Untitled.md"))
        model.refresh()
        XCTAssertNil(model.openID)
        XCTAssertTrue(model.notes.isEmpty)
        XCTAssertEqual(model.notice?.title, "The open note is gone")
    }

    func testAFailedSaveKeepsTheTextAndCanBeRetried() throws {
        let model = try start()
        model.newNote()
        let note = try XCTUnwrap(model.openID)
        setLibraryWritable(false)
        type(model, "precious")

        XCTAssertEqual(model.save(), .failed)
        XCTAssertEqual(model.state, .failed)
        XCTAssertEqual(model.notice?.kind, .error)
        XCTAssertTrue(model.editorText.hasSuffix("precious"))
        XCTAssertFalse(model.newNote(), "moving on would drop the text")
        XCTAssertFalse(model.delete())
        XCTAssertEqual(model.openID, note)

        setLibraryWritable(true)
        XCTAssertEqual(model.save(), .saved)
        XCTAssertNil(model.notice)
        XCTAssertTrue(try text("Untitled.md").hasSuffix("precious"))
    }

    func testUnsavedTextCanBeKeptOutsideTheLibrary() throws {
        let model = try start()
        model.newNote()
        type(model, "not saved yet")

        XCTAssertTrue(model.keepRecoveryCopy())

        let folder = paths.recovered.path(percentEncoded: false)
        let copies = try FileManager.default.contentsOfDirectory(atPath: folder)
        XCTAssertEqual(copies.count, 1)
        let copy = try Data(contentsOf: paths.recovered.appending(path: copies[0]))
        XCTAssertTrue(String(decoding: copy, as: UTF8.self).hasSuffix("---\nnot saved yet"))
        XCTAssertEqual(try noteFiles(), ["Untitled.md"])
    }

    func testAFailedRecoveryCopyIsReported() throws {
        let model = try start()
        model.newNote()
        type(model, "not saved yet")
        try Data("a file where the folder should be".utf8).write(to: paths.state.appending(path: "recovered"))

        XCTAssertFalse(model.keepRecoveryCopy())

        XCTAssertEqual(model.notice?.title, "Your text could not be kept")
        XCTAssertTrue(model.hasUnsavedChanges)
    }

    func testDeleteRestoreAndPurge() throws {
        let model = try start()
        model.newNote()
        type(model, "keep me")
        XCTAssertTrue(model.delete())
        XCTAssertNil(model.openID)
        XCTAssertTrue(model.notes.isEmpty)
        XCTAssertEqual(try noteFiles(), [])

        model.showDeleted()
        let entry = try XCTUnwrap(model.deleted.first)
        try write("Untitled.md", "someone else's")
        XCTAssertFalse(model.restore(entry.deletionId))
        XCTAssertEqual(model.notice?.title, "The note was not restored")
        XCTAssertEqual(try text("Untitled.md"), "someone else's")
        XCTAssertEqual(model.deleted.count, 1)

        try FileManager.default.removeItem(at: file("Untitled.md"))
        XCTAssertTrue(model.restore(entry.deletionId))
        XCTAssertTrue(try text("Untitled.md").hasSuffix("keep me"))
        XCTAssertTrue(model.deleted.isEmpty)

        model.hideDeleted()
        model.openNote(try id(model, titled: "Untitled"))
        XCTAssertTrue(model.delete())
        model.showDeleted()
        XCTAssertTrue(model.purge(try XCTUnwrap(model.deleted.first).deletionId))
        XCTAssertTrue(model.deleted.isEmpty)
        XCTAssertEqual(try noteFiles(), [])
    }

    func testALeftoverFromAnInterruptedSaveIsSetAsideNotListed() throws {
        try write("Real.md", "real")
        try write(".cp-tmp-leftover", "half written")

        let model = try start()

        XCTAssertEqual(model.notes.map(\.title), ["Real"])
        XCTAssertEqual(try noteFiles(), ["Real.md"])
        let moved = try Data(contentsOf: paths.recovered.appending(path: ".cp-tmp-leftover"))
        XCTAssertEqual(String(decoding: moved, as: UTF8.self), "half written")
    }

    func testNothingPrivateIsWrittenIntoTheLibrary() throws {
        let model = try start()
        model.newNote()
        type(model, "one")
        model.save()
        try CrashLog.write(paths, kind: "TestFailure", stack: ["frame"])

        XCTAssertEqual(try noteFiles(), ["Untitled.md"])
    }
}
