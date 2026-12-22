import CommonplaceCore
import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

private func listed(_ line: String) -> Bool { TaskLine(line, number: 0)!.listed }

struct TaskTagTests {
    @Test func onlyTheWholeTagOutsideCodeAndLinksMakesATask() {
        for line in ["- [ ] Call #task", "- [x] #task call", "- [ ] a #task, then b", "- [ ] `x` #task", "- [ ] open ` #task"] {
            #expect(listed(line), "\(line)")
        }
        for line in [
            "- [ ] Call", "- [ ] a #tasks", "- [ ] a #task/x", "- [ ] a #task-list", "- [ ] a #taské", "- [ ] a x#task",
            "- [ ] a \\#task", "- [ ] `#task`", "- [ ] ``a ` #task``", "- [ ] [see #task](u)", "- [ ] [[Note #task]]",
            "- [ ] [a](u #task)", "- [ ] https://x.test/#task", "- [ ] <!-- #task -->", "- [ ] %% #task %%",
        ] {
            #expect(!listed(line), "\(line)")
        }
    }

    @Test func theTagIsNotShownInTasks() {
        #expect(TaskLine("- [ ] Call the bank #task", number: 0)!.title == "Call the bank")
        #expect(TaskLine("- [ ] #task", number: 0)!.title == "#task")
    }

    @Test func theNewLineIsAddedAfterEverythingAndNothingElseChanges() {
        #expect(NewTask.line("  Call\nthe bank ") == "- [ ] Call the bank #task")
        #expect(NewTask.line("Call #task") == "- [ ] Call #task")
        #expect(NewTask.line("Pay 📅 2027-01-02") == "- [ ] Pay 📅 2027-01-02")
        #expect(NewTask.line("  \n ") == nil)
        #expect(NewTask.appending("- [ ] b #task", to: "a") == "a\n- [ ] b #task")
        #expect(NewTask.appending("- [ ] b #task", to: "a\r\n") == "a\r\n- [ ] b #task\r\n")
        #expect(NewTask.appending("- [ ] b #task", to: "```\ncode\n") == nil)
    }
}

@MainActor
struct NewTaskTests {
    private func rig(remembered: String? = nil) -> (Rig, () -> String?) {
        let rig = Rig()
        var id = remembered
        rig.model.tasksNoteID = { id }
        rig.model.rememberTasksNote = { id = $0 }
        return (rig, { id })
    }

    @Test func theFirstTaskMakesTheNoteAndTheNextOneUsesIt() async {
        let (rig, remembered) = rig()
        #expect(await rig.model.addTask("one") == .added)
        #expect(await rig.model.addTask("two") == .added)
        let id = remembered()!
        #expect(rig.store.notes.count == 1)
        #expect(rig.store.notes[id]!.text == "---\nid: \(id)\n---\n- [ ] one #task\n- [ ] two #task\n")
    }

    @Test func aReadThatFailsAfterTheSaveStillCountsAsAdded() async {
        let (rig, _) = rig(remembered: "t")
        let note = rig.note("t", "Tasks")
        await rig.model.openNote("t")
        rig.store.duringSave = { rig.store.failing.insert("read") }
        #expect(await rig.model.addTask("one") == .added)
        rig.store.duringSave = nil
        #expect(rig.store.notes["t"]!.text == note.text + "- [ ] one #task\n")
        #expect(rig.model.notice?.title == "The task was added, but the note could not be shown again")
        // Typing in the older text cannot replace the new line.
        rig.page.type("typed\n")
        await rig.model.save()
        #expect(rig.store.notes["t"]!.text == note.text + "- [ ] one #task\n")
    }

    @Test func theCountLeavesPlainCheckboxesOut() async {
        let (rig, _) = rig()
        rig.note("list", "Reading", body: "- [ ] plain\n- [ ] dated 📅 2027-01-02\n- [x] done #task\n")
        await rig.model.showTasks()
        #expect(rig.model.countText == "1 open")
    }

    @Test func aTasksNoteTheAppDidNotSetUpIsAskedAboutFirst() async {
        let (rig, remembered) = rig()
        let note = rig.note("mine", "Tasks")
        #expect(await rig.model.addTask("one") == .ask(note: "mine"))
        #expect(rig.store.notes["mine"]!.text == note.text && remembered() == nil)
        #expect(await rig.model.addTask("one", using: "mine") == .added)
        #expect(rig.store.notes["mine"]!.text == note.text + "- [ ] one #task\n" && remembered() == "mine")
    }

    @Test func typingInTheOpenTasksNoteIsSavedFirstAndKept() async {
        let (rig, _) = rig(remembered: "t")
        let note = rig.note("t", "Tasks")
        await rig.model.openNote("t")
        rig.page.type("typed\n")
        #expect(await rig.model.addTask("one") == .added)
        #expect(rig.store.notes["t"]!.text == note.text + "typed\n- [ ] one #task\n")
        // The page was given the new text, so a later save writes it back unchanged.
        await rig.model.save()
        #expect(rig.store.notes["t"]!.text == note.text + "typed\n- [ ] one #task\n" && rig.store.notes.count == 1)
    }

    @Test func nothingIsAddedWhenTheNoteCannotBeSavedOrRead() async {
        let (rig, _) = rig(remembered: "t")
        let note = rig.note("t", "Tasks")
        await rig.model.openNote("t")
        rig.page.type("typed\n")
        rig.store.failing = ["save"]
        guard case .notAdded = await rig.model.addTask("one") else { return #expect(Bool(false)) }
        rig.store.failing = ["read"]
        guard case .notAdded = await rig.model.addTask("one") else { return #expect(Bool(false)) }
        #expect(rig.store.notes["t"]!.text.contains("one") == false)
    }

    @Test func nothingIsAddedWhileQuickStickyKeepsTheNote() async {
        let (rig, _) = rig(remembered: "t")
        let note = rig.note("t", "Tasks")
        rig.model.claim = { _ in Notice(kind: .error, title: "Quick Sticky still holds it", message: "") }
        #expect(await rig.model.addTask("one") == .notAdded("Quick Sticky still holds it"))
        #expect(rig.store.notes["t"]!.text == note.text)
    }

    @Test func twoClicksAtOnceAddOneTask() async {
        let (rig, remembered) = rig()
        async let first = rig.model.addTask("one")
        async let second = rig.model.addTask("one")
        let results = await [first, second]
        #expect(results.filter { $0 == .added }.count == 1)
        #expect(rig.store.notes[remembered()!]!.text.components(separatedBy: "- [ ] one").count == 2)
    }
}
