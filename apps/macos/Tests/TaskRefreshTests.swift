import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

// The Tasks list follows what is written while it is on screen.

@MainActor struct TaskRefreshTests {
    /// Note "a" open with Tasks on screen, and note "b" beside it.
    private func shown(_ body: String = "- [ ] Lime #task\n- [ ] Sand #task\n") async -> Rig {
        let rig = Rig()
        rig.note("b", body: "- [ ] Other #task\n")
        rig.note("a", body: body)
        await rig.model.start()
        await rig.model.openNote("a")
        await rig.model.showTasks()
        return rig
    }

    private func open(_ rig: Rig) -> [String] {
        rig.model.tasks.filter { !$0.task.done }.map(\.task.title).sorted()
    }

    /// The page's text becomes `text`, as an edit or Undo makes it, and is saved.
    private func edit(_ rig: Rig, _ change: (String) -> String) async {
        rig.page.text = change(rig.page.text)
        rig.page.type("")
        await rig.model.save()
    }

    @Test func undoAfterCompletingShowsTheTaskAgain() async {
        let rig = await shown()
        let before = rig.page.text
        await edit(rig) { $0.replacingOccurrences(of: "- [ ] Lime", with: "- [x] Lime") }
        #expect(open(rig) == ["Other", "Sand"])
        await edit(rig) { _ in before }
        #expect(open(rig) == ["Lime", "Other", "Sand"])
    }

    @Test func aBoxTickedInTheEditorLeavesTheList() async {
        let rig = await shown()
        await edit(rig) { $0.replacingOccurrences(of: "- [ ] Sand", with: "- [x] Sand") }
        #expect(open(rig) == ["Lime", "Other"])
    }

    @Test func aTaskLineAddedAndRemovedIsFollowedReadingOnlyThatNote() async {
        let rig = await shown()
        let before = rig.page.text
        let reads = rig.store.reads
        await edit(rig) { $0 + "- [ ] Water #task\n" }
        #expect(open(rig) == ["Lime", "Other", "Sand", "Water"])
        #expect(rig.store.reads == reads + 1)
        await edit(rig) { _ in before }
        #expect(open(rig) == ["Lime", "Other", "Sand"])
    }

    @Test func aRenameShowsUnderItsTasks() async {
        let rig = await shown()
        rig.page.typedTitle = "Mortar"
        rig.page.type("")
        await rig.model.save()
        #expect(Set(rig.model.tasks.filter { $0.noteID == "a" }.map(\.title)) == ["Mortar"])
    }

    @Test func aConflictCopyListsItsTasksBesideTheOriginals() async {
        let rig = await shown()
        rig.store.changeOutside("a", text: "---\nid: a\n---\n- [ ] Theirs #task\n")
        await edit(rig) { $0 + "- [ ] Mine #task\n" }
        #expect(open(rig) == ["Lime", "Mine", "Other", "Sand", "Theirs"])
    }

    @Test func aListThatCannotBeReadLeavesTheSaveSuccessful() async {
        let rig = await shown()
        rig.store.broken.insert("search")
        await edit(rig) { $0 + "- [ ] Water #task\n" }
        #expect(rig.store.notes["a"]?.text.contains("Water") == true)
        #expect(rig.model.state != .failed)
        #expect(open(rig) == ["Lime", "Other", "Sand"])
        #expect(rig.model.notice?.title == "Your tasks could not be listed")
    }

    @Test func aQuickStickyWriteShowsInTheList() async throws {
        let rig = await shown()
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let capture = QuickCapture(store: rig.store, drafts: QuickDraftStore(folder: folder))
        capture.wrote = { rig.model.noteWrittenElsewhere($0) }
        try capture.type("- [ ] Stick #task\n")
        try capture.save()
        #expect(open(rig).contains("Stick"))
    }

    private func row(_ rig: Rig, _ title: String) -> NoteTask {
        rig.model.tasks.first { $0.task.title == title }!
    }

    @Test func deletingTheOpenNoteTakesItsTasksAndUndoBringsThemBack() async {
        let rig = await shown()
        await rig.model.deleteOpenNote()
        #expect(open(rig) == ["Other"])
        await rig.model.undoDelete()
        #expect(open(rig) == ["Lime", "Other", "Sand"])
    }

    @Test func deletingANoteFromTheListTakesItsTasksAndRestoreBringsThemBack() async throws {
        let rig = await shown()
        await rig.model.deleteNote("b")
        #expect(open(rig) == ["Lime", "Sand"])
        await rig.model.restore(try #require(rig.store.trash.keys.first), thenOpen: false)
        #expect(open(rig) == ["Lime", "Other", "Sand"])
    }

    @Test func deletingSeveralNotesTakesTheirTasks() async {
        let rig = await shown()
        await rig.model.deleteNotes(["a", "b"])
        #expect(open(rig) == [])
    }

    @Test func aMovedNoteShowsItsNewPlace() async {
        let rig = await shown()
        await rig.model.moveNote("a", to: "Work")
        let paths = rig.model.tasks.filter { $0.noteID == "a" }.map(\.path)
        #expect(!paths.isEmpty && paths.allSatisfy { $0 == rig.store.notes["a"]?.meta.path })
        #expect(paths.first?.hasPrefix("Work/") == true)
    }

    @Test func tickingARowWhoseNoteWasDeletedSaysSoAndChangesNothing() async {
        let rig = await shown()
        let lime = row(rig, "Other")
        rig.store.removeOutside("b")
        let before = rig.store.notes.mapValues(\.text)
        await rig.model.setTask(lime, done: true)
        #expect(rig.store.notes.mapValues(\.text) == before)
        #expect(rig.model.notice?.title == "The note could not be opened")
        #expect(open(rig) == ["Lime", "Sand"])
    }

    @Test func tickingARowWhoseLineChangedSaysSoAndChangesNothing() async {
        let rig = await shown()
        let other = row(rig, "Other")
        rig.store.changeOutside("b", text: "---\nid: b\n---\n- [ ] Else #task\n")
        let before = rig.store.notes.mapValues(\.text)
        await rig.model.setTask(other, done: true)
        #expect(rig.store.notes.mapValues(\.text) == before)
        #expect(rig.model.notice == NotesModel.taskNotFoundNotice)
        #expect(open(rig) == ["Else", "Lime", "Sand"])
    }

    @Test func tickingARowOfTheOpenNoteChangedOutsideMakesNoCopy() async {
        let rig = await shown()
        let lime = row(rig, "Lime")
        rig.store.changeOutside("a", text: "---\nid: a\n---\n- [ ] Theirs #task\n")
        let before = rig.store.notes.mapValues(\.text)
        await rig.model.setTask(lime, done: true)
        #expect(rig.store.notes.mapValues(\.text) == before)
        #expect(rig.model.notice == NotesModel.taskNoteChangedNotice)
        #expect(open(rig) == ["Other", "Theirs"])
        #expect(rig.page.text.contains("Theirs"))
    }
}
