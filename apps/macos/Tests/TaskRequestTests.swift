import Foundation
import Testing

@testable import CommonplaceNotes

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
}
