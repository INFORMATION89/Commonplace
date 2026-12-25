import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

@MainActor struct TaskEditTests {
    private let calendar = Day.calendar(TimeZone(identifier: "America/Toronto")!)
    private func day(_ text: String) -> Day { Day(text)! }
    private func item(_ note: String, _ line: String, _ number: Int = 3, path: String? = nil) -> NoteTask {
        NoteTask(
            noteID: note, title: "Note \(note)", path: path ?? "\(note).md",
            task: TaskLine(line, number: number)!)
    }
    private func text(_ lines: String) -> String { "---\nid: a\n---\n" + lines }

    @Test func aRenameChangesTheWordsAndNoOtherByte() {
        let lines = [
            "  > 1. [x] Old words #task",
            "- [ ] Old words (due 17:00) ⏰ 2099-01-01 09:30 📅 2099-01-02 🔁 every week  ",
            "* [ ]  Old words #task ^abc-1",
            "- [ ] Old words 📅 2099-01-02 ✅ 2099-01-01",
        ]
        for line in lines {
            let renamed = TaskLine(line, number: 0)!.renamed(to: " New\nname ")
            #expect(renamed == line.replacingOccurrences(of: "Old words", with: "New name"))
        }
    }

    @Test func wordsThatWouldReadAsSomethingElseAreRefused() {
        let dated = TaskLine("- [ ] Call 📅 2099-01-02", number: 0)!
        for typed in [
            "", "  \n ", "Call 📅 2099-03-03", "Call ⏰", "Done ✅", "Every 🔁 day", "Call (due 10:00)",
            "Call ^here",
        ] {
            #expect(dated.renamed(to: typed) == nil, "\(typed)")
        }
        // Without the tag among its words this would no longer be a task.
        #expect(TaskLine("- [ ] Ask #task today", number: 0)!.renamed(to: "Ask today") == nil)
        // Markers that cannot be told apart leave the whole line alone.
        #expect(TaskLine("- [ ] Two 📅 2099-01-01 📅 2099-01-02", number: 0)!.renamed(to: "One") == nil)
    }

    @Test func aLineIsReplacedOnlyWhereItIsAndAlone() {
        let text = "Intro\r\n- [ ] Call #task\r\n- [ ] Other #task\n"
        #expect(
            NewTask.replacing("- [ ] Call #task", at: 1, with: "- [ ] Ring #task", in: text)
                == "Intro\r\n- [ ] Ring #task\r\n- [ ] Other #task\n")
        #expect(NewTask.replacing("- [ ] Call #task", at: 2, with: "- [ ] Ring #task", in: text) == nil)
        let twins = "- [ ] Call #task\n- [ ] Call #task\n"
        #expect(NewTask.replacing("- [ ] Call #task", at: 0, with: "- [ ] Ring #task", in: twins) == nil)
        // A comment left open would hide the rest of the note.
        #expect(NewTask.replacing("- [ ] Call #task", at: 1, with: "- [ ] Ring <!-- #task", in: text) == nil)
    }

    @Test func aRenameSavesKeepsTheAlertAndCanBeUndone() async {
        let line = "- [ ] Call ⏰ 2099-01-01 09:00"
        let rig = Rig()
        rig.note("a", body: line + "\n- [ ] Stay #task")
        await rig.model.start()
        var rewritten: [[String]] = []
        rig.model.taskRewritten = { rewritten.append([$0, $1]) }
        #expect(await rig.model.renameTask(item("a", line), to: "Ring Mum"))
        #expect(rig.store.notes["a"]?.text == text("- [ ] Ring Mum ⏰ 2099-01-01 09:00\n- [ ] Stay #task"))
        #expect(rig.model.notice?.title == "Task renamed")
        await rig.model.undoLast()
        #expect(rig.store.notes["a"]?.text == text(line + "\n- [ ] Stay #task"))
        #expect(rewritten.count == 2 && rewritten[1] == Array(rewritten[0].reversed()))
    }

    @Test func aRenameKeepsWhatIsTypedInTheOpenNote() async {
        let rig = Rig()
        rig.note("a", body: "- [ ] Call #task")
        await rig.model.start()
        await rig.model.openNote("a")
        rig.page.type("\nmore words")
        #expect(await rig.model.renameTask(item("a", "- [ ] Call #task"), to: "Ring"))
        #expect(rig.store.notes["a"]?.text == text("- [ ] Ring #task\nmore words"))
        #expect(rig.page.text == text("- [ ] Ring #task\nmore words"))
    }

    @Test func aRenameOfAChangedOrTwinLineWritesNothing() async {
        let rig = Rig()
        rig.note("a", body: "- [ ] Changed #task\n- [ ] Twin #task\n- [ ] Twin #task")
        await rig.model.start()
        let before = rig.store.notes["a"]?.text
        #expect(await rig.model.renameTask(item("a", "- [ ] Call #task"), to: "Ring") == false)
        #expect(rig.model.notice == NotesModel.taskNotFoundNotice)
        #expect(await rig.model.renameTask(item("a", "- [ ] Twin #task", 4), to: "Ring") == false)
        #expect(await rig.model.renameTask(item("a", "- [ ] Changed #task"), to: "Call 📅") == false)
        #expect(rig.store.notes["a"]?.text == before && rig.store.saves.isEmpty)
    }

    @Test func theFourViewsDivideTheTasks() {
        let now = day("2026-12-22").date(minutes: 12 * 60, calendar)!
        let tasks = [
            item("t", "- [ ] Loose #task", 0, path: "Tasks.md"),
            item("r", "- [ ] Remembered #task", 0),
            item("o", "- [ ] Elsewhere #task", 0),
            item("o", "- [ ] Late 📅 2026-12-01", 1),
            item("o", "- [ ] Now 📅 2026-12-22", 2),
            item("o", "- [ ] Later 📅 2027-01-01", 3),
            item("o", "- [x] Done before 📅 2026-12-01", 4),
            item("o", "- [x] Done today 📅 2026-12-22", 5),
            item("o", "- [ ] Plain checkbox", 6),
        ]
        func shown(_ view: TaskView) -> Set<String> {
            Set(
                TaskGroup.sections(
                    tasks, view: view, pastReminders: false, now: now, calendar: calendar
                ).flatMap(\.tasks).map(\.task.title))
        }
        // Undated tasks are in All, under No Deadline.
        #expect(shown(.all).isSuperset(of: ["Loose", "Remembered"]))
        // Completed tasks are always there: the list keeps them in their own section.
        #expect(shown(.today) == ["Late", "Now", "Done today"])
        #expect(shown(.upcoming) == ["Later"])
        #expect(
            shown(.all) == [
                "Loose", "Remembered", "Elsewhere", "Late", "Now", "Later", "Done before", "Done today",
            ])
    }

    @Test func aDatedNewTaskNeedsNoTag() async {
        let due = Schedule(
            due: day("2099-01-02"), dueMinutes: 600, reminder: Moment(day: day("2099-01-01"), minutes: 540))
        #expect(NewTask.line("Call", due) == "- [ ] Call (due 10:00) ⏰ 2099-01-01 09:00 📅 2099-01-02")
        #expect(NewTask.line("Call", Schedule()) == "- [ ] Call #task")
        #expect(NewTask.line("Call 📅 2099-01-01", due) == nil)
        #expect(NewTask.line("  ", due) == nil)
    }

    @Test func aTaskCanGoToAPickedNote() async {
        let rig = Rig()
        rig.note("a", body: "Words")
        await rig.model.start()
        let result = await rig.model.addTask("Call", schedule: Schedule(due: day("2099-01-02")), to: "a")
        #expect(result == .added)
        #expect(rig.store.notes["a"]?.text == text("Words\n- [ ] Call 📅 2099-01-02"))
        #expect(
            await rig.model.addTask("Call", to: "gone")
                == .notAdded("That note is no longer there, so nothing was added."))
    }

    @Test func aTickedTaskCanBeUndone() async {
        let line = "- [ ] Call #task"
        let rig = Rig()
        rig.note("a", body: line)
        await rig.model.start()
        await rig.model.setTask(item("a", line), done: true)
        #expect(rig.model.notice?.title == "Task completed")
        await rig.model.undoLast()
        #expect(rig.store.notes["a"]?.text == text(line))
        #expect(rig.model.notice == nil)
    }

    @Test func changedDatesCanBeUndone() async {
        let line = "- [ ] Call 📅 2099-01-02"
        let rig = Rig()
        rig.note("a", body: line)
        await rig.model.start()
        #expect(await rig.model.schedule(item("a", line), Schedule()))
        #expect(rig.store.notes["a"]?.text == text("- [ ] Call #task"))
        #expect(rig.model.notice?.title == "Task dates changed")
        await rig.model.undoLast()
        #expect(rig.store.notes["a"]?.text == text(line))
    }
}
