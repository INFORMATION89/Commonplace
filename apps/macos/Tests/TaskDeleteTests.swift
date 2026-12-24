import CommonplaceCore
import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

private func day(_ text: String) -> Day { Day(text)! }
private var utc: Calendar { Day.calendar(TimeZone(identifier: "UTC")!) }
private let now = Day("2027-01-06")!.date(minutes: 12 * 60, Day.calendar(TimeZone(identifier: "UTC")!))!

private func removal(_ text: String, line number: Int) -> TaskRemoval? {
    let lines = text.unicodeScalars.split(separator: "\n", omittingEmptySubsequences: false).map { String($0) }
    var old = lines[number - 1]
    if old.unicodeScalars.last == "\r" { old = String(String.UnicodeScalarView(old.unicodeScalars.dropLast())) }
    return NewTask.removing(old, at: number - 1, from: text)
}

private func bytes(_ text: String) -> [UInt8] { Array(text.utf8) }

struct TaskRemovalTests {
    @Test(arguments: [
        ("a\n- [ ] x #task\nb\n", 2, "a\nb\n"),
        ("a\r\n- [ ] x #task\r\nb\r\n", 2, "a\r\nb\r\n"),
        // The last line, with and without a newline.
        ("a\n- [ ] x #task", 2, "a\n"),
        ("- [ ] x #task", 1, ""),
        ("\u{FEFF}---\nid: a\n---\n- [ ] x #task\ncafe\u{301}\n", 4, "\u{FEFF}---\nid: a\n---\ncafe\u{301}\n"),
        ("> - [x] done #task\n> more\n", 1, "> more\n"),
    ])
    func onlyThatLineGoesAndUndoGivesBackTheSameBytes(text: String, line: Int, left: String) throws {
        let found = try #require(removal(text, line: line))
        #expect(bytes(found.text) == bytes(left))
        #expect(found.nested == 0)
        #expect(bytes(try #require(found.restored(in: found.text))) == bytes(text))
    }

    @Test func linesUnderTheTaskGoWithIt() throws {
        let text = "- [ ] x #task\n  note\n\n  - [ ] y #task\n- [ ] z #task\n"
        let found = try #require(removal(text, line: 1))
        #expect(found.nested > 0)
        #expect(found.text == "- [ ] z #task\n")
        #expect(found.restored(in: found.text) == text)
    }

    @Test func aBlankLineBeforeTheNextItemStays() throws {
        let found = try #require(removal("- [ ] x #task\n\n- [ ] z #task\n", line: 1))
        #expect(found.text == "\n- [ ] z #task\n" && found.nested == 0)
    }

    @Test func aLineThatNoLongerReadsAsShownIsLeft() {
        #expect(NewTask.removing("- [ ] x #task", at: 0, from: "- [ ] changed #task\n") == nil)
        #expect(NewTask.removing("- [ ] x #task", at: 3, from: "- [ ] x #task\n") == nil)
    }

    @Test func undoRefusesWhereTheNoteChangedAndAllowsChangesElsewhere() throws {
        let found = try #require(removal("a\nb\n- [ ] x #task\nc\nd\n", line: 3))
        #expect(found.restored(in: "a\nb\nc\nd\nmore\n") == "a\nb\n- [ ] x #task\nc\nd\nmore\n")
        #expect(found.restored(in: "a\nchanged\nd\n") == nil)
    }
}

@MainActor
struct TaskDeleteTests {
    private func listed(_ body: String) async -> (Rig, NoteContent) {
        let rig = Rig()
        let note = rig.note("a", "A", body: body)
        await rig.model.showTasks()
        return (rig, note)
    }

    private func task(_ rig: Rig, _ title: String) -> NoteTask { rig.model.tasks.first { $0.task.title == title }! }

    @Test func deleteTakesOneLineAndUndoPutsItBack() async {
        let (rig, note) = await listed("- [ ] one #task\n- [ ] two #task\n")
        #expect(await rig.model.deleteTask(task(rig, "one"), shown: rig.model.tasks) == .deleted)
        #expect(rig.store.notes["a"]!.text == note.text.replacingOccurrences(of: "- [ ] one #task\n", with: ""))
        #expect(rig.model.tasks.map(\.task.title) == ["two"])
        await rig.model.undoLast()
        #expect(rig.store.notes["a"]!.text == note.text)
        #expect(rig.model.tasks.map(\.task.title) == ["one", "two"])
    }

    @Test func aLineChangedOutsideIsRefused() async {
        let (rig, note) = await listed("- [ ] one #task\n")
        let chosen = task(rig, "one")
        let theirs = note.text.replacingOccurrences(of: "one", with: "uno")
        rig.store.changeOutside("a", text: theirs)
        #expect(await rig.model.deleteTask(chosen, shown: rig.model.tasks) == .refused)
        #expect(rig.store.notes["a"]!.text == theirs && rig.store.notes.count == 1)
        #expect(rig.model.notice != nil)
    }

    @Test func nestedLinesAreAskedAboutFirst() async {
        let (rig, note) = await listed("- [ ] one #task\n  under\n- [ ] two #task\n")
        let chosen = task(rig, "one")
        let shown = rig.model.tasks
        guard case .hasNested(let found) = await rig.model.deleteTask(chosen, shown: shown) else {
            Issue.record("did not ask")
            return
        }
        #expect(rig.store.notes["a"]!.text == note.text)
        #expect(await rig.model.deleteTask(chosen, shown: shown, agreed: found) == .deleted)
        #expect(!rig.store.notes["a"]!.text.contains("under"))
    }

    @Test func typingInTheOpenNoteIsSavedFirstAndKept() async {
        let (rig, note) = await listed("- [ ] one #task\n")
        await rig.model.openNote("a")
        rig.page.type("typed\n")
        await rig.model.showTasks()
        #expect(await rig.model.deleteTask(task(rig, "one"), shown: rig.model.tasks) == .deleted)
        #expect(rig.store.notes["a"]!.text == note.text.replacingOccurrences(of: "- [ ] one #task\n", with: "") + "typed\n")
    }

    @Test func twinsAreRefusedWhenTheNoteNoLongerMatchesTheList() async {
        let (rig, note) = await listed("- [ ] one #task\n- [ ] one #task\n")
        let chosen = rig.model.tasks[1]
        let shown = rig.model.tasks
        let theirs = note.text + "- [ ] three #task\n"
        rig.store.changeOutside("a", text: theirs)
        #expect(await rig.model.deleteTask(chosen, shown: shown) == .refused)
        #expect(rig.store.notes["a"]!.text == theirs)
    }

    @Test func undoRefusesWhenTheNoteChangedThere() async {
        let (rig, _) = await listed("- [ ] one #task\n- [ ] two #task\n")
        #expect(await rig.model.deleteTask(task(rig, "one"), shown: rig.model.tasks) == .deleted)
        let theirs = rig.store.notes["a"]!.text.replacingOccurrences(of: "two", with: "dos")
        rig.store.changeOutside("a", text: theirs)
        await rig.model.undoLast()
        #expect(rig.store.notes["a"]!.text == theirs)
        #expect(rig.model.notice?.title == "The task was not put back")
    }
}

struct TaskOrderTests {
    private func titles(_ order: TaskOrder) -> [String] {
        let tasks = [("b #task 📅 2027-02-01", 1), ("a #task 📅 2027-03-01", 2), ("c #task", 3)].map {
            NoteTask(noteID: "n", title: "Note", path: "Note.md", task: TaskLine("- [ ] \($0.0)", number: $0.1)!)
        }
        return tasks.sorted(by: order.precedes).map(\.task.title)
    }

    @Test func eachSortRunsBothWaysAndUndatedStaysLastByDate() {
        #expect(titles(TaskOrder()) == ["b", "a", "c"])
        #expect(titles(TaskOrder(reversed: true)) == ["a", "b", "c"])
        #expect(titles(TaskOrder(sorting: .title)) == ["a", "b", "c"])
        #expect(titles(TaskOrder(sorting: .title, reversed: true)) == ["c", "b", "a"])
    }

    @Test func theNewRowGetsItsGroupEvenWhenThatIsEmpty() {
        let group = TaskGroup(due: day("2027-01-06"), minutes: nil, now: now, calendar: utc)
        #expect(group == .today)
        let later = NoteTask(noteID: "n", title: "N", path: "N.md", task: TaskLine("- [ ] a #task", number: 1)!)
        let sections = TaskGroup.adding(group, to: [(group: .noDeadline, tasks: [later])])
        #expect(sections.map(\.group) == [.today, .noDeadline])
    }

    @Test func chipWords() {
        let today = day("2027-01-06")
        func words(_ date: String, short: Bool = false) -> String {
            TaskChipText.day(day(date), short: short, today: today, calendar: utc, locale: Locale(identifier: "en_US"))
        }
        #expect(words("2027-01-06") == "Today" && words("2027-01-07") == "Tomorrow" && words("2027-01-05") == "Yesterday")
        #expect(words("2027-01-15") == "January 15" && words("2027-01-15", short: true) == "Jan 15")
        #expect(words("2028-01-15") == "January 15, 2028")
    }
}
