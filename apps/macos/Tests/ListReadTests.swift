import CommonplaceCore
import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

/// The list, the tasks and the reminders read the library once and away from the main thread, and lose nothing by it.
@MainActor struct ListReadTests {
    @Test func oneReadingAfterASyncStillShowsEverything() async throws {
        let rig = Rig()
        rig.note("a", "Open")
        rig.note("b", "Other")
        await rig.model.start()
        await rig.model.openNote("a")
        await rig.model.holdWrites()
        rig.store.changeOutside("a", text: "---\nid: a\n---\nfrom elsewhere\n")
        rig.store.add("c", title: "Arrived", text: "---\nid: c\n---\n- [ ] call\n")
        var reminded = 0
        rig.model.tasksMayHaveChanged = { reminded += 1 }
        let listings = rig.store.listings

        await rig.model.releaseWrites()

        #expect(rig.store.listings == listings + 1)
        #expect(rig.model.notes.map(\.meta.id).contains("c"))
        #expect(rig.page.text.contains("from elsewhere"))
        #expect(reminded == 1)

        await rig.model.showTasks()
        await rig.model.holdWrites()
        rig.store.changeOutside("c", text: "---\nid: c\n---\n- [ ] call back\n")
        await rig.model.releaseWrites()
        #expect(rig.model.tasks.map(\.task.line) == ["- [ ] call back"])
    }

    @Test func remindersReadTheLibraryAgainOnlyWhenMoreThanASaveHappened() async throws {
        let folder = try Folder()
        defer { folder.remove() }
        let store = try NoteStore(paths: folder.paths)
        let library = folder.paths.library
        func write(_ name: String, _ id: String, _ line: String) throws {
            try "---\nid: \(id)\n---\n\(line)\n".write(
                to: library.appending(path: name), atomically: true, encoding: .utf8)
        }
        let a = "01a28700-0000-7000-8000-00000000000a"
        let b = "01a28700-0000-7000-8000-00000000000b"
        try write("A.md", a, "- [ ] first")
        try write("B.md", b, "- [ ] second")
        let page = FakePage()
        let model = NotesModel(store: store, page: page, places: MemoryPlaces())
        page.model = model
        func lines() async throws -> [String] { try await model.reminderTasks().map(\.task.line).sorted() }
        await model.start()
        await model.openNote(a)
        #expect(try await lines() == ["- [ ] first", "- [ ] second"])

        // A plain save: the edit is there without the library being listed again, so an unannounced file is not.
        page.type("- [ ] edited\n")
        await model.save()
        try write("C.md", "01a28700-0000-7000-8000-00000000000c", "- [ ] outside")
        #expect(try await lines() == ["- [ ] edited", "- [ ] first", "- [ ] second"])

        // Coming back to the app reads it again, and a note that cannot be read is named as unread.
        try Data([0xFF, 0xFE, 0x00, 0xC3]).write(to: library.appending(path: "B.md"))
        await model.refresh()
        #expect(try await lines() == ["- [ ] edited", "- [ ] first", "- [ ] outside"])
        #expect(model.tasksUnread == ["B.md"])
    }

    @Test func tasksShowTheNewStateWhenTheSearchChangesDuringTheRead() async throws {
        let rig = Rig()
        rig.note("a", "Note", body: "- [ ] call\n")
        await rig.model.start()
        await rig.model.showTasks()
        rig.store.changeOutside("a", text: "---\nid: a\n---\n- [ ] call back\n")
        // The list read is dropped, so it cannot be what clears the old listing.
        rig.store.duringSearchAway = { rig.model.search("call") }

        await rig.model.refresh()

        #expect(rig.model.tasks.map(\.task.line) == ["- [ ] call back"])
    }

    @Test func aTaskReadThatAWriteOvertookIsDropped() async throws {
        let rig = Rig()
        rig.note("a", "Note", body: "- [ ] call\n")
        await rig.model.start()
        await rig.model.showTasks()
        rig.store.changeOutside("a", text: "---\nid: a\n---\n- [ ] older\n")
        rig.store.duringSearchAway = {
            rig.store.changeOutside("a", text: "---\nid: a\n---\n- [ ] newer\n")
            rig.model.noteWrittenElsewhere("a")
        }

        await rig.model.refresh()

        #expect(rig.model.tasks.map(\.task.line) == ["- [ ] newer"])
        #expect(try await rig.model.reminderTasks().map(\.task.line) == ["- [ ] newer"])
    }

    @Test func openingTasksSeesWhatChangedUnannounced() async {
        let rig = Rig()
        rig.note("a", "Note", body: "- [ ] call\n")
        await rig.model.start()
        await rig.model.showTasks()
        await rig.model.openNote("a")
        rig.store.changeOutside("a", text: "---\nid: a\n---\n- [ ] call back\n")

        await rig.model.showTasks()

        #expect(rig.model.tasks.map(\.task.line) == ["- [ ] call back"])
    }

    @Test func linesAreReadAsTasksWhereverTheBoxIs() {
        let text =
            "[ ] not\n- [ ] one\n  > 2. [x] two\n- [\u{301} ] no\nplain\n* [ ] three\n```\n- [ ] fenced\n```\n"
        #expect(TaskLine.all(in: text).map(\.line) == ["- [ ] one", "  > 2. [x] two", "* [ ] three"])
    }

    @Test func aListReadBeforeAWriteOrANewerSearchIsDropped() async throws {
        let rig = Rig()
        rig.note("a", "First")
        await rig.model.start()

        // Written while being read: the older result is not shown.
        rig.store.duringSearchAway = {
            rig.note("b", "Second")
            rig.model.noteWrittenElsewhere("b")
        }
        await rig.model.refresh()
        #expect(rig.model.notes.map(\.meta.id).sorted() == ["a", "b"])

        // Newer words arrive while being read: the older words' notes never replace the list.
        let shown = rig.model.notes
        rig.store.duringSearchAway = { rig.model.search("Second") }
        await rig.model.searchEverywhere(false)
        #expect(rig.model.notes == shown)
        await rig.clock.advance(AppConfig.searchPause)
        await rig.model.idle()
        #expect(rig.model.notes.map(\.meta.id) == ["b"])
    }
}
