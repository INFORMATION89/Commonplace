import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

@Suite @MainActor struct TaskRequestTests {
    /// The page gave up on the first request; its late answer changes nothing and says so.
    @Test func aLateAnswerToCompleteChangesNothing() async throws {
        let line = "- [ ] Water 📅 2099-01-01 🔁 every day"
        let rig = Rig()
        rig.note("a", body: line)
        await rig.model.start()
        await rig.model.openNote("a")
        let session = try #require(rig.page.session)

        rig.page.waitingRequest = "2"
        await rig.model.completeFromPage(
            session: session, revision: rig.page.revision, line: 3, text: line, request: "1")
        #expect(rig.page.text.contains(line))
        #expect(rig.model.notice?.title == "That task was not completed")

        await rig.model.completeFromPage(
            session: session, revision: rig.page.revision, line: 3, text: line, request: "2")
        #expect(rig.page.text.contains("📅 2099-01-02"))
    }

    /// Reminders are rebuilt after anything that removes, returns, moves or renames a task's note, or changes its line.
    @Test func everyChangeToATaskAsksForRemindersToBeRebuilt() async throws {
        let line = "- [ ] Call"
        let rig = Rig()
        rig.note("a", body: line)
        var asked = 0
        rig.model.tasksMayHaveChanged = { asked += 1 }
        await rig.model.start()
        await rig.model.openNote("a")
        func expectAsked(_ change: () async throws -> Void) async throws {
            let before = asked
            try await change()
            #expect(asked > before)
        }
        let item = try #require(try rig.model.allTasks().first)
        try await expectAsked { await rig.model.setTask(item, done: true) }
        try await expectAsked { await rig.model.deleteNotes(["a"]) }
        try await expectAsked { await rig.model.undoDelete() }
        try await expectAsked { await rig.model.refresh() }
    }
}
