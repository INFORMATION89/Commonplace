import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

// What an action on a task says, and what its Undo puts back.

@MainActor struct TaskNoticeTests {
    private let line = "- [ ] Lime #task"

    private func item(_ text: String, at number: Int = 3) -> NoteTask {
        NoteTask(noteID: "a", title: "Note a", path: "a.md", task: TaskLine(text, number: number)!)
    }

    /// Note "b" open with typing not saved, its file changed outside: opening "a" saves "b" as a copy.
    private func typingInAnotherNote(_ body: String = "- [ ] Lime #task\n") async -> Rig {
        let rig = Rig()
        rig.note("a", body: body)
        rig.note("b", body: "Other\n")
        await rig.model.start()
        await rig.model.openNote("b")
        rig.store.changeOutside("b", text: "---\nid: b\n---\nTheirs\n")
        rig.page.text += "typing\n"
        rig.page.type("")
        return rig
    }

    private func expectWarning(_ rig: Rig) {
        #expect(rig.store.notes.keys.contains("copy-1"))
        #expect(rig.model.notice?.kind != .info)
        #expect(rig.model.notice?.message.contains("separate note") == true)
    }

    @Test func aTickKeepsAWarningItRaisedAndOffersUndo() async {
        let rig = await typingInAnotherNote()
        await rig.model.setTask(item(line), done: true)
        expectWarning(rig)
        #expect(rig.model.notice?.undo != nil)
    }

    @Test func aDateChangeKeepsAWarningItRaisedAndOffersUndo() async {
        let rig = await typingInAnotherNote()
        #expect(await rig.model.schedule(item(line), Schedule(due: Day("2099-02-01"))))
        expectWarning(rig)
        #expect(rig.model.notice?.undo != nil)
    }

    @Test func aRenameKeepsAWarningItRaisedAndOffersUndo() async {
        let rig = Rig()
        rig.note("a", body: line + "\n")
        await rig.model.start()
        rig.store.broken.insert("search")
        #expect(await rig.model.renameTask(item(line), to: "Mortar"))
        #expect(rig.model.notice?.kind == .error)
        #expect(rig.model.notice?.undo != nil)
    }

    @Test func aWarningFromBeforeDoesNotHideTheNewMessage() async {
        let rig = Rig()
        rig.note("a", body: line + "\n")
        await rig.model.start()
        rig.model.notice = Notice(kind: .warning, title: "Earlier", message: "")
        await rig.model.setTask(item(line), done: true)
        #expect(rig.model.notice?.title == "Task completed")
    }

    @Test func anUndoThatCannotRunKeepsAWarningItRaised() async {
        let rig = await typingInAnotherNote()
        rig.model.notice = Notice(
            kind: .info, title: "Task completed", message: "",
            undo: .task(note: "a", before: line, after: "- [x] Gone #task"))
        await rig.model.undoLast()
        expectWarning(rig)
        #expect(rig.model.notice?.message.contains(NotesModel.taskNotFoundNotice.title) == true)
    }

    @Test(arguments: [(true, false), (false, true), (nil, true), (nil, false)] as [(Bool?, Bool)])
    func undoingADateChangeRestoresTheAlertChoice(_ earlier: Bool?, _ chosen: Bool) async {
        let rig = Rig()
        rig.note("a", body: line + "\n")
        await rig.model.start()
        var overrides: [String: Bool] = [:]
        rig.model.taskRewritten = { overrides = TaskAlert.moved(overrides, from: $0, to: $1) }
        func choose(_ choice: Bool?, _ text: String) {
            overrides = TaskAlert.choosing(
                choice, in: overrides, id: TaskAlert.id(note: "a", line: text), path: "a.md", written: "a")
        }
        func choice(_ text: String) -> Bool? {
            overrides[TaskAlert.key(TaskAlert.id(note: "a", line: text), path: "a.md", written: "a")]
        }
        let before = item(line)
        choose(earlier, line)
        let next = Schedule(due: Day("2099-02-01"))
        #expect(await rig.model.schedule(before, next, restoringAlert: { choose(earlier, self.line) }))
        choose(chosen, before.task.line(with: next)!)
        await rig.model.undoLast()
        #expect(choice(line) == earlier)
    }

    @Test func aRenameThatWouldMakeTwinsIsRefused() async {
        let rig = Rig()
        rig.note("a", body: line + "\n- [ ] Sand #task\n")
        await rig.model.start()
        let before = rig.store.notes["a"]?.text
        #expect(await rig.model.renameTask(item(line), to: "Sand") == false)
        #expect(rig.store.notes["a"]?.text == before)
        #expect(rig.model.notice?.message.contains("reads the same") == true)
    }

    @Test func noUndoIsOfferedWhenAnIdenticalCompletedLineExists() async {
        let rig = Rig()
        rig.note("a", body: line + "\n- [x] Lime #task\n")
        await rig.model.start()
        await rig.model.setTask(item(line), done: true)
        #expect(rig.model.notice?.title == "Task completed")
        #expect(rig.model.notice?.undo == nil)
    }
}
