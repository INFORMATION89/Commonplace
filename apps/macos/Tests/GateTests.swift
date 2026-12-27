import CommonplaceCore
import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

private let alpha = "01900000-0000-7000-8000-000000000001"

/// The real store in a temporary folder, with made-up notes.
@MainActor
private struct Held {
    let folder: Folder
    let store: NoteStore
    let page = FakePage()
    let model: NotesModel

    init() throws {
        folder = try Folder()
        store = try NoteStore(paths: folder.paths)
        model = NotesModel(
            store: store, page: page, places: MemoryPlaces(),
            sleep: { _ in try await Task.sleep(for: .seconds(3600)) })
        page.model = model
    }

    func write(_ path: String, _ text: String) throws {
        let file = folder.file(path)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    /// Every file under the Library with its bytes, and every folder.
    func disk() throws -> [String: Data] {
        let root = folder.paths.library.path(percentEncoded: false)
        var found: [String: Data] = [:]
        for path in try FileManager.default.subpathsOfDirectory(atPath: root) {
            found[path] = FileManager.default.contents(atPath: root + "/" + path) ?? Data()
        }
        return found
    }

    func text(_ id: String) throws -> String { try store.read(id).text }
}

@MainActor struct GateTests {
    @Test func typingWaitsOutAHoldAndSavesOnRelease() async throws {
        let held = try Held()
        defer { held.folder.remove() }
        try held.write("Alpha.md", "---\nid: \(alpha)\n---\nold\n")
        await held.model.start()
        await held.model.openNote(alpha)
        await held.model.holdWrites()
        let before = try held.disk()

        held.page.type("typed while held")
        held.page.typedTitle = "Renamed"
        #expect(await held.model.save() == .failed)
        #expect(held.model.hasUnsavedChanges)
        #expect(try held.disk() == before)

        await held.model.releaseWrites()
        #expect(try held.text(alpha).contains("typed while held"))
        #expect(!held.model.hasUnsavedChanges)
        #expect(held.folder.bytes("Renamed.md") != nil)
    }

    @Test func quickStickyTypingWaitsOutAHold() async throws {
        let held = try Held()
        defer { held.folder.remove() }
        let page = FakePage()
        let drafts = QuickDraftStore(folder: held.folder.paths.drafts)
        let quick = QuickSession(capture: QuickCapture(store: held.store, drafts: drafts), page: page) {
            _, _ in
            true
        }
        #expect(await quick.open())
        await held.model.holdWrites()
        let before = try held.disk()

        page.text = "a thought"
        quick.edited()
        #expect(await quick.save() == .busy(kept: true))
        #expect(try held.disk() == before)

        await held.model.releaseWrites()
        #expect(await quick.settle() == .saved)
        let id = try #require(quick.capture.draft.noteID)
        #expect(try held.text(id).contains("a thought"))
    }

    @Test func aFolderMoveAndDeleteAreRefusedWholeWhileHeld() async throws {
        let held = try Held()
        defer { held.folder.remove() }
        try held.write("Work/Alpha.md", "---\nid: \(alpha)\n---\none\n")
        try held.write("Work/Beta.md", "two\n")
        try FileManager.default.createDirectory(
            at: held.folder.file("Home"), withIntermediateDirectories: true)
        await held.model.start()
        let plan = try #require(held.model.folderDeletion("Work"))
        await held.model.holdWrites()
        let before = try held.disk()

        await held.model.moveContainer("Work", toParent: "Home", as: "Work")
        #expect(held.model.notice?.title == NotesModel.busyTitle)
        #expect(await held.model.deleteFolder(plan) == nil)
        #expect(try held.disk() == before)
    }

    @Test func aHoldAskedForDuringAFolderMoveWaitsForIt() async throws {
        let held = try Held()
        defer { held.folder.remove() }
        try held.write("Work/Alpha.md", "---\nid: \(alpha)\n---\none\n")
        try FileManager.default.createDirectory(
            at: held.folder.file("Home"), withIntermediateDirectories: true)
        await held.model.start()
        await held.model.openNote(alpha)
        held.page.holdNextTake = true
        let move = Task { await held.model.moveContainer("Work", toParent: "Home", as: "Work") }
        while !held.page.isHolding { await Task.yield() }
        let hold = Task { await held.model.holdWrites() }
        for _ in 0..<8 { await Task.yield() }
        #expect(!held.store.gate.isHeld)

        held.page.release()
        #expect(await move.value)
        #expect(await hold.value)
        #expect(held.store.gate.isHeld)
        #expect(try held.disk()["Home/Work/Alpha.md"] != nil)
        #expect(try held.disk()["Work"] == nil)
    }

    @Test func owedPinsAndUnsavedLooksSurviveAHold() async throws {
        let store = FakeStore()
        let page = FakePage()
        let model = NotesModel(store: store, page: page, places: MemoryPlaces()) { _ in
            try await Task.sleep(for: .seconds(3600))
        }
        page.model = model
        store.add("a", title: "A", text: "---\nid: a\n---\na\n")
        store.add("b", title: "B", text: "---\nid: b\n---\nb\n")
        store.pins = ["a"]
        await model.start()
        await model.openNote("a")
        // The id line changes and the pin cannot follow yet: the app owes it.
        store.broken.insert("pin")
        store.savesUnder = "c"
        page.type("x")
        _ = await model.save()
        #expect(!store.pins.contains("c"))
        store.broken.remove("pin")
        await model.holdWrites()
        await model.refresh()
        #expect(!store.pins.contains("c"))
        page.looks = "looks"
        _ = await model.save()
        // Opening another note must not throw the waiting looks away.
        await model.openNote("b")
        #expect(store.savedLooks.isEmpty)
        await model.releaseWrites()
        #expect(store.savedLooks.last == "looks")
        #expect(store.pins.contains("c"))
    }

    @Test func quittingWhileHeldKeepsTheText() async throws {
        let held = try Held()
        defer { held.folder.remove() }
        try held.write("Alpha.md", "---\nid: \(alpha)\n---\nold\n")
        await held.model.start()
        await held.model.openNote(alpha)
        await held.model.holdWrites()
        let before = try held.disk()
        held.page.type("typed before quitting")

        // The first quit says the words are not in the note and stays; the second goes.
        #expect(!(await held.model.prepareToQuit()))
        #expect(held.model.notice?.title == NotesModel.busyTitle)
        #expect(await held.model.prepareToQuit())
        #expect(try held.disk() == before)
        let kept = try FileManager.default.contentsOfDirectory(
            at: held.folder.paths.recovered, includingPropertiesForKeys: nil)
        #expect(
            try kept.contains {
                try String(contentsOf: $0, encoding: .utf8).contains("typed before quitting")
            })
    }

    @Test func aRefusedUndoWaitsForTheReleaseAndIsOfferedAgain() async throws {
        let held = try Held()
        defer { held.folder.remove() }
        try held.write("Alpha.md", "---\nid: \(alpha)\n---\none\n")
        await held.model.start()
        await held.model.deleteNotes([alpha])
        await held.model.holdWrites()
        await held.model.undoDelete()
        let refused = try #require(held.model.notice)
        #expect(refused.title == NotesModel.busyTitle)

        // With no time to wait, an ordinary message goes at once; this one stays.
        let messages = MessageCenter(sleep: { _ in })
        messages.show(refused)
        for _ in 0..<8 { await Task.yield() }
        #expect(messages.current == refused)

        await held.model.releaseWrites()
        #expect(held.model.notice?.undo == refused.undo)
        await held.model.undoDelete()
        #expect(held.folder.bytes("Alpha.md") != nil)
    }

    @Test func aHoldSavesWhatWasTypedFirstAndIsNotTakenWhenThatFails() async throws {
        let store = FakeStore()
        let page = FakePage()
        let model = NotesModel(store: store, page: page, places: MemoryPlaces()) { _ in
            try await Task.sleep(for: .seconds(3600))
        }
        page.model = model
        store.add("a", title: "A", text: "---\nid: a\n---\na\n")
        await model.start()
        await model.openNote("a")

        page.type("typed")
        store.broken.insert("save")
        #expect(!(await model.holdWrites()))
        #expect(!store.gate.isHeld)
        store.broken.remove("save")
        #expect(await model.holdWrites())
        #expect(try store.read("a").text.contains("typed"))
        #expect(!model.hasUnsavedChanges)

        await model.releaseWrites()
        model.saveBeforeHold = { false }
        #expect(!(await model.holdWrites()))
        #expect(!store.gate.isHeld)
    }

    @Test func textTypedBeforeAPageCrashDuringAHoldReachesItsNote() async throws {
        let held = try Held()
        defer { held.folder.remove() }
        try held.write("Alpha.md", "---\nid: \(alpha)\n---\nold\n")
        await held.model.start()
        await held.model.openNote(alpha)
        await held.model.holdWrites()
        held.page.type("typed before the crash")
        _ = await held.model.save()
        await held.model.pageStopped()
        let kept = try FileManager.default.contentsOfDirectory(
            at: held.folder.paths.recovered, includingPropertiesForKeys: nil)
        #expect(!kept.isEmpty)

        await held.model.releaseWrites()
        #expect(try held.text(alpha).contains("typed before the crash"))
    }
}
