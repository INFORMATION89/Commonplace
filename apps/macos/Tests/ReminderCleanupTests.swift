import CommonplaceCore
import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

private func line(_ text: String) -> String { "- [ ] \(text) ⏰ 2099-01-02 09:00\n" }
private func ticked(_ text: String) -> String { "- [x] \(text) ⏰ 2099-01-02 09:00\n" }

/// A library on disk read by the real store and core, and what macOS would be holding after each rebuild.
@MainActor
private final class Mac {
    let paths: AppPaths
    let root: URL
    private(set) var model: NotesModel
    var waiting: [String: AlertCleanup.Request] = [:]
    var choices: [String: Bool] = [:]

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "cleanup-\(UUID().uuidString)")
        paths = try AppPaths(root: root)
        model = NotesModel(store: try NoteStore(paths: paths), page: FakePage(), places: MemoryPlaces())
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    func relaunch() throws {
        model = NotesModel(store: try NoteStore(paths: paths), page: FakePage(), places: MemoryPlaces())
    }

    func url(_ path: String) -> URL { paths.library.appending(path: path) }

    func write(_ path: String, _ text: String) throws {
        try FileManager.default.createDirectory(
            at: url(path).deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url(path))
    }

    func spoil(_ path: String) throws { try Data([0xFF, 0xFE, 0x00, 0xC3]).write(to: url(path)) }

    func permit(_ path: String, _ mode: Int) throws {
        try FileManager.default.setAttributes(
            [.posixPermissions: mode], ofItemAtPath: url(path).path(percentEncoded: false))
    }

    /// The decisions of a rebuild, applied to what is waiting.
    @discardableResult
    func rebuild(allowed: Bool = true, showsContent: Bool = true) throws -> AlertCleanup.Pass {
        let tasks = try model.allTasks()
        let upcoming = TaskAlert.plan(
            tasks, allowed: allowed, overrides: choices, now: Date(), calendar: Day.calendar(), limit: .max)
        let pass = AlertCleanup(unread: model.tasksUnread).pass(
            waiting, upcoming: upcoming, allowed: allowed, overrides: choices, showsContent: showsContent, limit: 64)
        for id in pass.cancel { waiting[id] = nil }
        for id in pass.redact { waiting[id]?.hidden = true }
        for alert in pass.plan {
            waiting[alert.id] = .init(path: TaskAlert.digest(path: alert.item.path), hidden: !showsContent)
        }
        return pass
    }

    /// The id a task's alert has now.
    func alert(_ title: String) throws -> String {
        let item = try #require(try model.allTasks().first { $0.title == title })
        return TaskAlert.id(note: item.noteID, line: item.task.line)
    }

    /// Shown alerts that a rebuild would take away, if everything waiting had been shown.
    func removed() throws -> Set<String> {
        let tasks = try model.allTasks()
        let open = Set(tasks.filter { !$0.task.done }.map { TaskAlert.id(note: $0.noteID, line: $0.task.line) })
        return AlertCleanup(unread: model.tasksUnread).removed(waiting, open: open)
    }
}

@MainActor
struct ReminderCleanupTests {
    @Test func filesThatAreNotNotesDoNotCountAsUnread() throws {
        let mac = try Mac()
        try mac.write("Real.md", line("Real"))
        try mac.write("Binder/Upper.MD", line("Upper"))
        try mac.write(".hidden.md", line("Hidden"))
        try mac.write(".folder/Inside.md", line("Hidden folder"))
        try mac.write("Attachments/File.md", line("Attachment"))
        try mac.write("plain.txt", "text")
        try FileManager.default.createSymbolicLink(at: mac.url("Link.md"), withDestinationURL: mac.url("plain.txt"))
        #expect(try mac.model.allTasks().count == 2)
        #expect(mac.model.tasksUnread == [])
    }

    @Test func anUnreadNoteKeepsItsAlertWhileOthersAreSettled() throws {
        let mac = try Mac()
        for name in ["Locked", "Done", "Deleted"] { try mac.write("\(name).md", line(name)) }
        try mac.rebuild()
        let (locked, done, deleted) = (try mac.alert("Locked"), try mac.alert("Done"), try mac.alert("Deleted"))
        try mac.permit("Locked.md", 0)
        defer { try? mac.permit("Locked.md", 0o600) }
        try mac.write("Done.md", ticked("Done"))
        try FileManager.default.removeItem(at: mac.url("Deleted.md"))

        #expect(try mac.removed() == [done, deleted])
        let pass = try mac.rebuild()
        #expect(pass.cancel == [done, deleted] && pass.kept == [locked])
        #expect(Set(mac.waiting.keys) == [locked])
        #expect(!mac.model.tasksReadWasComplete)
    }

    @Test func aNoteWithoutAnIdDoesNotPileUpAlertsAcrossLaunches() throws {
        let mac = try Mac()
        try mac.write("Plain.md", line("Plain"))
        try mac.spoil("Broken.md")
        try mac.rebuild()
        let before = Set(mac.waiting.keys)
        try mac.relaunch()
        try mac.rebuild()
        #expect(before.count == 1 && mac.waiting.count == 1 && Set(mac.waiting.keys) != before)
        try mac.write("Plain.md", ticked("Plain"))
        try mac.relaunch()
        try mac.rebuild()
        #expect(mac.waiting.isEmpty)
    }

    @Test func aCopyWithTheSameIdDoesNotStandInForItsUnreadableOriginal() throws {
        let mac = try Mac()
        let note = "---\nid: 01920000-0000-7000-8000-000000000001\n---\n"
        try mac.write("A.md", note + line("Call"))
        try mac.write("B.md", note + line("Call"))
        try mac.rebuild()
        let original = try mac.alert("A")
        // Only the original's: the copy has its own id while both read.
        mac.waiting = mac.waiting.filter { $0.key == original }
        mac.choices = [original: true]
        try mac.permit("A.md", 0)
        defer { try? mac.permit("A.md", 0o600) }
        try mac.relaunch()
        #expect(try mac.alert("B") == original)
        let kept = mac.waiting[original]
        #expect(try mac.rebuild().kept == [original])
        #expect(mac.waiting[original] == kept)
        try mac.write("B.md", note + ticked("Call"))
        #expect(try mac.rebuild().cancel.isEmpty)
        #expect(mac.waiting[original] == kept)
        #expect(try mac.removed().isEmpty)
        // Choices and snoozes are forgotten only after a complete read.
        #expect(!mac.model.tasksReadWasComplete)
    }

    @Test func anAccentSpelledEitherWayIsTheSamePath() throws {
        #expect(TaskAlert.digest(path: "Caf\u{e9}.md") == TaskAlert.digest(path: "Cafe\u{301}.md"))
        let mac = try Mac()
        try mac.write("Cafe\u{301}.md", line("Accent"))
        try mac.rebuild()
        let ids = Set(mac.waiting.keys)
        try mac.spoil("Cafe\u{301}.md")
        #expect(try mac.rebuild().kept == ids)
    }

    @Test func aRenamedNoteReplacesItsAlertsPath() throws {
        let mac = try Mac()
        try mac.write("Old.md", line("Move"))
        try mac.spoil("Broken.md")
        try mac.rebuild()
        try FileManager.default.moveItem(at: mac.url("Old.md"), to: mac.url("New.md"))
        try mac.rebuild()
        #expect(mac.waiting.values.map(\.path) == [TaskAlert.digest(path: "New.md")])
        #expect(
            TaskAlert.stamp(note: "a", path: "Old.md", shown: ["x"])
                != TaskAlert.stamp(note: "a", path: "New.md", shown: ["x"]))
    }

    @Test func allowOffAndHiddenContentReachAnUnreadNotesAlerts() throws {
        let mac = try Mac()
        try mac.write("Chosen.md", line("Chosen"))
        try mac.write("Other.md", line("Other"))
        try mac.rebuild()
        let (chosen, other) = (try mac.alert("Chosen"), try mac.alert("Other"))
        mac.choices = [chosen: true]
        try mac.spoil("Chosen.md")
        try mac.spoil("Other.md")

        let hiding = try mac.rebuild(showsContent: false)
        #expect(hiding.redact == [chosen, other])
        #expect(try mac.rebuild(showsContent: false).redact.isEmpty)
        let off = try mac.rebuild(allowed: false, showsContent: false)
        #expect(off.cancel == [other] && off.kept == [chosen])
    }

    @Test func aCopyIsNotActedOnForItsUnreadableOriginal() throws {
        let mac = try Mac()
        let note = "---\nid: 01920000-0000-7000-8000-000000000002\n---\n"
        try mac.write("A.md", note + line("Call"))
        try mac.write("B.md", note + line("Call"))
        let original = try #require(try mac.model.allTasks().first { $0.path == "A.md" })
        let id = TaskAlert.id(note: original.noteID, line: original.task.line)
        let path = TaskAlert.digest(path: "A.md")
        func answer(_ path: String?) throws -> AlertCleanup.Answer {
            let tasks = try mac.model.allTasks()
            return AlertCleanup(unread: mac.model.tasksUnread).answer(tasks, note: original.noteID, id: id, path: path)
        }
        // The alert's own file.
        #expect(try answer(path) == .act(original))
        // An earlier build's alert, after a complete read.
        #expect(try answer(nil) != .unreadable)

        try mac.permit("A.md", 0)
        defer { try? mac.permit("A.md", 0o600) }
        try mac.relaunch()
        let copy = try #require(try mac.model.allTasks().first { $0.path == "B.md" })
        #expect(copy.noteID == original.noteID)
        #expect(try answer(path) == .unreadable)
        #expect(try answer(nil) == .unreadable)
        // The copy's own alert still works.
        #expect(try answer(TaskAlert.digest(path: "B.md")) == .act(copy))
        // No task found either: the copy is not opened in its place.
        try mac.write("B.md", note + line("Other"))
        #expect(try answer(path) == .unreadable)
    }

    @Test func aRenamedNoteIsStillActedOnAndAFailedListingIsNot() throws {
        let rig = Rig()
        rig.note("a", body: line("Call"))
        let tasks = try rig.model.allTasks()
        let id = TaskAlert.id(note: "a", line: tasks[0].task.line)
        let read = AlertCleanup(unread: [])
        #expect(read.answer(tasks, note: "a", id: id, path: TaskAlert.digest(path: "Old.md")) == .act(tasks[0]))
        #expect(read.answer(tasks, note: "a", id: "task:a:gone", path: TaskAlert.digest(path: "Old.md")) == .act(nil))
        let failed = AlertCleanup(unread: nil)
        #expect(failed.answer(tasks, note: "a", id: id, path: TaskAlert.digest(path: "Old.md")) == .unreadable)
        #expect(failed.answer([], note: "a", id: id, path: TaskAlert.digest(path: tasks[0].path)) == .unreadable)
        #expect(failed.answer(tasks, note: "a", id: id, path: TaskAlert.digest(path: tasks[0].path)) == .act(tasks[0]))
        #expect(failed.answer(tasks, note: "a", id: id, path: nil) == .unreadable)
    }

    @Test func choicesAndSnoozesArePrunedOnlyAfterACompleteRead() throws {
        let mac = try Mac()
        try mac.write("Locked.md", line("Locked"))
        try mac.write("Done.md", line("Done"))
        let (locked, done) = (try mac.alert("Locked"), try mac.alert("Done"))
        let later = Date().addingTimeInterval(3600)
        let snoozed = [locked: later, done: later]
        let choices = [TaskAlert.lineID(locked): true, TaskAlert.lineID(done): false]
        try mac.permit("Locked.md", 0)
        defer { try? mac.permit("Locked.md", 0o600) }
        try mac.write("Done.md", ticked("Done"))
        func remembered() throws -> (snoozed: [String: Date], overrides: [String: Bool]) {
            let tasks = try mac.model.allTasks()
            let open = Set(tasks.filter { !$0.task.done }.map { TaskAlert.id(note: $0.noteID, line: $0.task.line) })
            return AlertCleanup(unread: mac.model.tasksUnread).remembered(
                snoozed: snoozed, overrides: choices, tasks: tasks, open: open, rewritten: [], now: Date())
        }
        let partial = try remembered()
        #expect(partial.snoozed == snoozed && partial.overrides == choices)
        try mac.permit("Locked.md", 0o600)
        try FileManager.default.removeItem(at: mac.url("Done.md"))
        let whole = try remembered()
        #expect(whole.snoozed == [locked: later])
        #expect(whole.overrides == [TaskAlert.lineID(locked): true])
    }

    @Test func keptAlertsTakePlacesOutOfTheLimit() throws {
        let rig = Rig()
        rig.note("a", body: (1...70).map { line("Call \($0)") }.joined())
        let upcoming = TaskAlert.plan(
            try rig.model.allTasks(), allowed: true, now: Date(), calendar: Day.calendar(), limit: .max)
        let waiting: [String: AlertCleanup.Request] = [
            "task:x:1": .init(path: TaskAlert.digest(path: "Locked.md")),
            "task:x:2": .init(path: TaskAlert.digest(path: "Locked.md")),
        ]
        let pass = AlertCleanup(unread: ["Locked.md"]).pass(
            waiting, upcoming: upcoming, allowed: true, overrides: [:], showsContent: true, limit: 64)
        #expect(upcoming.count == 70 && pass.kept.count == 2 && pass.plan.count == 62)
    }

    @Test func aListingThatFailsKeepsWhatIsWaitingAndStillUpdatesWhatIsRead() throws {
        let rig = Rig()
        rig.note("a", body: line("Call"))
        rig.store.broken.insert("noteFiles")
        let tasks = try rig.model.allTasks()
        #expect(tasks.count == 1 && rig.model.tasksUnread == nil && !rig.model.tasksReadWasComplete)
        let upcoming = TaskAlert.plan(tasks, allowed: true, now: Date(), calendar: Day.calendar())
        let id = try #require(upcoming.first?.id)
        let waiting: [String: AlertCleanup.Request] = [
            id: .init(path: TaskAlert.digest(path: tasks[0].path)), "task:gone:0": .init(path: "elsewhere"),
        ]
        let pass = AlertCleanup(unread: nil).pass(
            waiting, upcoming: upcoming, allowed: true, overrides: [:], showsContent: true, limit: 64)
        #expect(pass.plan.map(\.id) == [id] && pass.kept == ["task:gone:0"] && pass.cancel.isEmpty)
    }

    private func answer(_ mac: Mac, _ alert: (note: String, id: String, path: String)) throws -> (AlertCleanup, NoteTask?) {
        let tasks = try mac.model.allTasks()
        let cleanup = AlertCleanup(unread: mac.model.tasksUnread, read: mac.model.tasksNotes)
        guard case .act(let found) = cleanup.answer(tasks, note: alert.note, id: alert.id, path: alert.path) else {
            return (cleanup, nil)
        }
        return (cleanup, found)
    }

    private func alert(_ mac: Mac, in path: String) throws -> (note: String, id: String, path: String) {
        let item = try #require(try mac.model.allTasks().first { $0.path == path })
        return (item.noteID, TaskAlert.id(note: item.noteID, line: item.task.line), TaskAlert.digest(path: path))
    }

    @Test func anAlertFollowsItsFileNotTheCopyThatHoldsItsId() throws {
        let mac = try Mac()
        let note = "---\nid: 01920000-0000-7000-8000-000000000003\n---\n"
        try mac.write("A.md", note + line("Call"))
        let made = try alert(mac, in: "A.md")
        try mac.write("B.md", note + line("Call"))
        try mac.relaunch()
        #expect(try answer(mac, made).1?.path == "A.md")

        // Unreadable, the copy takes the id, then readable again.
        try mac.permit("A.md", 0)
        try mac.relaunch()
        #expect(try answer(mac, made).1 == nil)
        try mac.permit("A.md", 0o600)
        #expect(try answer(mac, made).1?.path == "A.md")

        // Its line gone, the copy is neither acted on nor opened in its place.
        try mac.write("A.md", note + line("Other"))
        let (cleanup, found) = try answer(mac, made)
        #expect(found == nil)
        #expect(cleanup.note(made.note, path: made.path) == mac.model.tasksNotes["A.md"])
    }

    @Test func aNoteWithoutAnIdIsFoundByItsFileAfterARelaunch() throws {
        let mac = try Mac()
        try mac.write("Loose.md", line("Call"))
        let made = try alert(mac, in: "Loose.md")
        try mac.relaunch()
        let found = try #require(try answer(mac, made).1)
        #expect(found.path == "Loose.md")
    }

    @Test func choicesAndSnoozesStayWithTheirFileNotTheCopy() throws {
        let item = try #require(TaskLine("- [ ] Call ⏰ 2099-01-02 09:00", number: 0))
        let original = NoteTask(noteID: "new", title: "A", path: "A.md", task: item)
        let copy = NoteTask(noteID: "old", title: "B", path: "B.md", task: item)
        let (was, now) = (TaskAlert.id(note: "old", line: item.line), TaskAlert.id(note: "new", line: item.line))
        let (a, b) = (TaskAlert.digest(path: "A.md"), TaskAlert.digest(path: "B.md"))
        let homes = [was: a]
        let both = AlertCleanup(unread: [], read: ["A.md": "new", "B.md": "old"])
        #expect(both.following([was: false, was + ":2": true], homes: homes) == [now: false, now + ":2": true])
        #expect(both.homes(both.following(homes, homes: homes), keys: [now], tasks: [original, copy]) == [now: a])

        // While its file cannot be read the choice is kept, and applied to nothing.
        let locked = AlertCleanup(unread: ["A.md"], read: ["B.md": "old"])
        #expect(locked.following([was: false], homes: homes) == [was: false])
        #expect(locked.applicable([was: false], homes: homes).isEmpty)
        #expect(locked.homes(homes, keys: [was], tasks: [copy]) == homes)

        // A renamed file is found again.
        let renamed = AlertCleanup(unread: [], read: ["B.md": "old"])
        #expect(renamed.homes(homes, keys: [was], tasks: [copy]) == [was: b])
        #expect(renamed.applicable([was: false], homes: [was: b]) == [was: false])
    }
}
