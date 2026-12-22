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
            "- [ ] [a](u #task)", "- [ ] #task's", "- [ ] #task😀", "- [ ] [ref #task]", "- [ ] $a #task b$", "- [ ] https://x.test/#task", "- [ ] <!-- #task -->", "- [ ] %% #task %%",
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
        for open in ["```\ncode\n", "<!-- a\n", "%% a\n", "$$\nx\n", "<div>\n"] {
            #expect(NewTask.appending("- [ ] b #task", to: open) == nil, "\(open)")
        }
        #expect(NewTask.appending("- [ ] b #task", to: "<div>a</div>\n<!-- b -->\n`%%`\n") != nil)
        #expect(TaskTag.marks(String(repeating: "[", count: 8000) + " #task"))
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

    @Test func typingWhileItIsAddedKeepsBothAndSaysWhere() async {
        let (rig, _) = rig(remembered: "t")
        let note = rig.note("t", "Tasks")
        await rig.model.openNote("t")
        rig.store.duringSave = {
            rig.store.duringSave = nil
            rig.page.type("typed\n")
        }
        #expect(await rig.model.addTask("one") == .added)
        #expect(rig.store.notes["t"]!.text == note.text + "- [ ] one #task\n")
        #expect(rig.store.notes.values.contains { $0.text.contains("typed\n") })
        #expect(rig.model.notice?.title == "The task was added to “Tasks”")
        #expect(rig.model.notice?.message.contains("without the new task") == true)
    }

    @Test func aChangeOutsideWhileTasksIsOpenPutsTheWholeNoteInACopy() async {
        let (rig, _) = rig(remembered: "t")
        let note = rig.note("t", "Tasks")
        await rig.model.openNote("t")
        rig.store.duringSave = {
            rig.store.duringSave = nil
            rig.store.changeOutside("t", text: note.text + "theirs\n")
        }
        #expect(await rig.model.addTask("one") == .addedToCopy)
        #expect(rig.store.notes["t"]!.text == note.text + "theirs\n")
        #expect(rig.store.notes.values.contains { $0.text.hasSuffix("- [ ] one #task\n") })
        #expect(rig.model.notice?.message.hasPrefix("The whole note with your new task") == true)
    }

    @Test func aRenamedTasksNoteIsStillTheOneWrittenTo() async {
        let (rig, _) = rig()
        #expect(await rig.model.addTask("one") == .added)
        let id = rig.store.notes.keys.first!
        rig.store.moveOutside(id, to: "Work/Chores.md")
        #expect(await rig.model.addTask("two") == .added)
        #expect(rig.store.notes.count == 1 && rig.store.notes[id]!.text.hasSuffix("- [ ] two #task\n"))
    }

    @Test func aNoteThatCannotHoldAnIdIsAskedAboutOnce() async {
        let (first, remembered) = rig()
        first.store.add("launch-1", title: "Tasks", text: "a\n", hasId: false)
        #expect(await first.model.addTask("one", using: "launch-1") == .added)
        #expect(remembered() == "path:Tasks.md")
        let (next, _) = rig(remembered: "path:Tasks.md")
        next.store.add("launch-2", title: "Tasks", text: "a\n", hasId: false)
        #expect(await next.model.addTask("two") == .added)
    }

    @Test(arguments: [true, false]) func aLinkOrAFolderNamedTasksStopsTheNote(folder: Bool) async throws {
        let mac = try Mac()
        if folder {
            try mac.write("Tasks.md/inside.md", "x\n")
        } else {
            try mac.write("real.txt", "x\n")
            try FileManager.default.createSymbolicLink(at: mac.url("Tasks.md"), withDestinationURL: mac.url("real.txt"))
        }
        let files = { try FileManager.default.contentsOfDirectory(atPath: mac.paths.library.path(percentEncoded: false)).sorted() }
        let before = try files()
        let library = mac.paths.library
        mac.model.isNameTaken = { NewTask.isTaken($0, in: library) }
        for _ in 0..<2 {
            guard case .notAdded = await mac.model.addTask("one") else { return #expect(Bool(false)) }
        }
        #expect(try files().filter { !$0.hasPrefix(".") } == before.filter { !$0.hasPrefix(".") })
        #expect(try NoteStore(paths: mac.paths).listDeleted().isEmpty)
    }

    /// The real store, with what this Mac remembers kept across relaunches.
    private func wire(_ mac: Mac, _ remembered: Remembered) {
        mac.model.tasksNoteID = { remembered.id }
        mac.model.rememberTasksNote = { remembered.id = $0 }
        let library = mac.paths.library
        mac.model.isNameTaken = { NewTask.isTaken($0, in: library) }
    }

    private final class Remembered { var id: String? }

    private func text(_ mac: Mac, _ path: String) throws -> String {
        try String(contentsOf: mac.url(path), encoding: .utf8)
    }

    @Test(arguments: ["Tasks copy.md", "Backup/Tasks.md"])
    func aDuplicateOfTasksNeverTakesTheTaskSilently(duplicate: String) async throws {
        let mac = try Mac()
        let remembered = Remembered()
        wire(mac, remembered)
        #expect(await mac.model.addTask("one") == .added)
        let before = try text(mac, "Tasks.md")
        try mac.write(duplicate, before)
        for _ in 0..<4 {
            try mac.relaunch()
            wire(mac, remembered)
            let result = await mac.model.addTask("two")
            let copy = try text(mac, duplicate)
            #expect(copy == before)
            // Either Tasks.md kept the id, or the person is asked.
            switch result {
            case .added: return
            case .choose(let named, let earlier):
                #expect(named.path == "Tasks.md" && earlier.path == duplicate)
                #expect(await mac.model.addTask("two", using: named.id) == .added)
                #expect(try text(mac, "Tasks.md").contains("two #task"))
                return
            case .ask(let note):
                #expect(await mac.model.addTask("two", using: note) == .added)
                #expect(try text(mac, "Tasks.md").contains("two #task"))
                return
            default: return #expect(Bool(false), "\(result)")
            }
        }
    }

    @Test func anArchivedTasksNoteBesideANewOneIsAskedAbout() async {
        let (rig, remembered) = rig(remembered: "old")
        rig.store.add("old", title: "Tasks", in: "Archive", text: "a\n")
        #expect(await rig.model.addTask("one") == .added)
        let new = rig.note("new", "Tasks")
        let named = NotesModel.TaskNote(id: "new", path: "Tasks.md")
        let earlier = NotesModel.TaskNote(id: "old", path: "Archive/Tasks.md")
        #expect(await rig.model.addTask("two") == .choose(named: named, earlier: earlier))
        #expect(rig.store.notes["new"]!.text == new.text)
        #expect(await rig.model.addTask("two", using: "new") == .added)
        #expect(remembered() == "new" && rig.store.notes["new"]!.text.hasSuffix("two #task\n"))
        #expect(await rig.model.addTask("three") == .added)
    }

    @Test(arguments: [
        "Dinner at Nopa $$\n", "$$$\n", "Prices: $$$\n", "100%% sure\n", "Use <pre> for code\n",
        "> ```\n> <div>\n> ```\n", "text\n\n    <div>\n", ">     <div>\n", "---\nnote: <!--\n---\n",
        "$$x$$\n", "$$\nx = 1 $$\n", "<DIV>\n  <p>a</p>\n</DIV>\n", "Type `<!--` here\n",
    ])
    func anOrdinaryNoteTakesATask(note: String) {
        #expect(NewTask.appending("- [ ] b #task", to: note) != nil, "\(note)")
    }

    @Test(arguments: [
        "<DIV>\n", "<section>\n", "<table>\n<tr>\n", "<div\n class=\"x\">\n", "> <div>\n", "<div>\n<div></div>\n",
        "%% note\n", "$$\n", "text <!-- open\n",
    ])
    func anOpenBlockRefusesATask(note: String) {
        #expect(NewTask.appending("- [ ] b #task", to: note) == nil, "\(note)")
    }

    @Test func aTagInsideClosingMarksStillCounts() {
        for words in [
            "**Call Ana #task**", "*Call #task*", "~~Call #task~~", "==Call #task==", "Call #task…", "'a #task'",
            "’a #task’", "Call #task<br>", "Change $20 #task to US$30",
        ] {
            #expect(TaskLine("- [ ] " + words, number: 0)!.listed, "\(words)")
        }
    }

    @Test(.timeLimit(.minutes(1))) func longRunsOfBackticksAreQuick() {
        let ticks = "a " + String(repeating: "`", count: 100_000)
        let start = Date()
        #expect(NewTask.appending("- [ ] b #task", to: ticks + "a\n" + String(repeating: "` ", count: 20_000)) != nil)
        #expect(Date().timeIntervalSince(start) < 2)
    }

    @Test func anUnansweredReloadSaysToOpenTheNoteAgain() async {
        let (rig, _) = rig(remembered: "t")
        rig.note("t", "Tasks")
        await rig.model.openNote("t")
        rig.store.duringSave = { rig.page.openLate = true }
        #expect(await rig.model.addTask("one") == .added)
        #expect(rig.model.openID == nil)
        #expect(rig.model.notice?.message == "The editor did not answer. Open the note again to see it.")
    }

    @Test func aConflictRaisedWhileOpeningStaysAndIsAddedTo() async {
        let rig = Rig()
        let note = rig.note("a", "A")
        rig.note("b", "B")
        await rig.model.openNote("a")
        rig.page.type("mine\n")
        rig.store.changeOutside("a", text: note.text + "theirs\n")
        let before = rig.model.notice
        await rig.model.openNote("b")
        let after = rig.model.notice
        #expect(after != nil && after != before)
        let told = AlertCleanup.completeNotice(
            found: nil, written: false, opened: rig.model.openID == "b", before: before, after: after)
        #expect(told?.title == after?.title && told?.message == (after?.message ?? "") + " The task was not completed.")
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
