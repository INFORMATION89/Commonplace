import CommonplaceCore
import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

// Deleting a selection: one Undo brings the whole batch back.

@MainActor
struct ModelSelectionTests {
    @Test func deletingSeveralNotesOffersOneUndoForAll() async {
        let rig = Rig()
        rig.note("a")
        rig.note("b")
        rig.note("c")
        await rig.model.start()
        await rig.model.deleteNotes(["a", "c"])
        #expect(rig.store.notes["a"] == nil && rig.store.notes["c"] == nil)
        #expect(rig.store.notes["b"] != nil)
        #expect(rig.model.notes.map(\.meta.id) == ["b"])
        guard case .delete(let ids)? = rig.model.notice?.undo else {
            Issue.record("no Undo was offered")
            return
        }
        #expect(ids.count == 2)
        await rig.model.undoDelete()
        #expect(rig.store.notes["a"] != nil && rig.store.notes["c"] != nil)
        #expect(Set(rig.model.notes.map(\.meta.id)) == ["a", "b", "c"])
    }

    @Test func deletingTheOpenNoteInASelectionSavesItsTextFirst() async {
        let rig = Rig()
        rig.note("a")
        rig.note("b")
        await rig.model.start()
        await rig.model.openNote("a")
        rig.page.type("more")
        await rig.model.deleteNotes(["a", "b"])
        // The text typed in the page was saved before the note was closed, and both are gone.
        #expect(rig.store.saves.contains { $0.id == "a" && $0.text.contains("more") })
        #expect(rig.store.notes.isEmpty && rig.model.openID == nil)
        guard case .delete(let ids)? = rig.model.notice?.undo else {
            Issue.record("no Undo was offered")
            return
        }
        #expect(ids.count == 2)
    }

    @Test func restoringOneOfTheBatchLeavesUndoForTheRest() async {
        let rig = Rig()
        rig.note("a")
        rig.note("b")
        await rig.model.start()
        await rig.model.deleteNotes(["a", "b"])
        guard case .delete(let ids)? = rig.model.notice?.undo, let first = ids.first else {
            Issue.record("no Undo was offered")
            return
        }
        await rig.model.restore(first, thenOpen: false)
        guard case .delete(let left)? = rig.model.notice?.undo else {
            Issue.record("restoring one entry cleared the whole Undo")
            return
        }
        #expect(left.count == 1 && left.first != first)
    }

    @Test func aFailedDeleteStillOffersUndoForTheOnesThatWent() async {
        let rig = Rig()
        rig.note("a")
        rig.note("b")
        await rig.model.start()
        rig.store.failing = ["delete"]
        await rig.model.deleteNotes(["a", "b"])
        #expect(rig.store.notes["a"] != nil)
        #expect(rig.store.notes["b"] == nil)
        #expect(rig.model.notice?.kind == .error)
        guard case .delete(let ids)? = rig.model.notice?.undo else {
            Issue.record("no Undo was offered for the note that was deleted")
            return
        }
        #expect(ids.count == 1)
    }
}
