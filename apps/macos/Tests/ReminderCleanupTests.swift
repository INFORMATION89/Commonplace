import CommonplaceCore
import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

@MainActor
struct ReminderCleanupTests {
    private func line(_ text: String) -> String { "- [ ] \(text) ⏰ 2099-01-02 09:00\n" }

    /// The real store and core, so that what search leaves out is what the app would meet.
    @Test func anUnreadableNoteKeepsItsAlertsWhileReadAndDeletedNotesAreSettled() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "cleanup-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let paths = try AppPaths(root: root)
        let store = try NoteStore(paths: paths)
        let model = NotesModel(store: store, page: FakePage(), places: MemoryPlaces())
        func url(_ path: String) -> URL { paths.library.appending(path: path) }
        func write(_ path: String, _ text: String) throws {
            try FileManager.default.createDirectory(
                at: url(path).deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: url(path))
        }
        try write("Locked.md", line("Locked"))
        try write("Binder/Binary.MD", line("Binary"))
        try write("Done.md", line("Done"))
        try write("Deleted.md", line("Deleted"))
        // None of these is a note, so none counts as missing.
        try write(".hidden.md", line("Hidden"))
        try write(".folder/Inside.md", line("Hidden folder"))
        try write("Attachments/File.md", line("Attachment"))
        try write("plain.txt", "text")
        try FileManager.default.createSymbolicLink(at: url("Link.md"), withDestinationURL: url("plain.txt"))

        let before = try model.allTasks()
        #expect(model.tasksReadWasComplete)
        #expect(before.count == 4)
        let alerts = Dictionary(uniqueKeysWithValues: before.map {
            ($0.title, (id: TaskAlert.id(note: $0.noteID, line: $0.task.line), note: $0.noteID))
        })
        let waiting: [String: String?] = Dictionary(uniqueKeysWithValues: alerts.values.map { ($0.id, $0.note) })
        let choices = Dictionary(uniqueKeysWithValues: alerts.values.map { ($0.id, true) })
        let snoozes = Dictionary(uniqueKeysWithValues: alerts.values.map { ($0.id, Date.distantFuture) })

        try FileManager.default.setAttributes(
            [.posixPermissions: 0], ofItemAtPath: url("Locked.md").path(percentEncoded: false))
        try Data([0xFF, 0xFE, 0x00, 0xC3]).write(to: url("Binder/Binary.MD"))
        try write("Done.md", "- [x] Done ⏰ 2099-01-02 09:00\n")
        try FileManager.default.removeItem(at: url("Deleted.md"))

        func settle() throws -> (cancelled: Set<String>, choices: Set<String>, snoozes: Set<String>) {
            let tasks = try model.allTasks()
            let open = Set(tasks.filter { !$0.task.done }.map { TaskAlert.id(note: $0.noteID, line: $0.task.line) })
            let cleanup = AlertCleanup(read: model.tasksReadNotes, complete: model.tasksReadWasComplete)
            let cancelled = Set(cleanup.cancelled(waiting, planned: open))
            #expect(Set(cleanup.removed(waiting, open: open)) == cancelled)
            return (
                cancelled, Set(cleanup.overrides(choices, tasks: tasks, keeping: []).keys),
                Set(cleanup.snoozed(snoozes, open: open, keeping: [], now: Date()).keys))
        }
        func ids(_ titles: String...) -> Set<String> { Set(titles.compactMap { alerts[$0]?.id }) }

        let partial = try settle()
        #expect(!model.tasksReadWasComplete)
        // Only the readable note is settled. A deletion cannot be told from an unread note yet.
        #expect(partial.cancelled == ids("Done"))
        #expect(partial.choices.isSuperset(of: ids("Locked", "Binary", "Deleted")))
        #expect(partial.snoozes == ids("Locked", "Binary", "Deleted"))

        try FileManager.default.setAttributes(
            [.posixPermissions: 0o600], ofItemAtPath: url("Locked.md").path(percentEncoded: false))
        try write("Binder/Binary.MD", line("Binary"))
        let whole = try settle()
        #expect(model.tasksReadWasComplete)
        #expect(whole.cancelled == ids("Done", "Deleted"))
        #expect(whole.snoozes == ids("Locked", "Binary"))
        #expect(!whole.choices.contains(alerts["Deleted"]?.id ?? ""))
    }

    @Test func aListingThatFailsLeavesTheReadIncomplete() throws {
        let rig = Rig()
        rig.note("a", body: line("Call"))
        rig.store.broken.insert("noteFiles")
        #expect(try rig.model.allTasks().count == 1)
        #expect(!rig.model.tasksReadWasComplete)
        #expect(rig.model.tasksReadNotes == ["a"])
    }
}
