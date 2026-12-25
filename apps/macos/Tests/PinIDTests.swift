import CommonplaceCore
import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

// Pinning a note whose file has no id line: that one line is written first, only because of the pin, and nothing is pinned
// unless it was.

@MainActor struct PinIDTests {
    private func rigWithPlainNote() async -> Rig {
        let rig = Rig()
        rig.store.add("a", title: "A", text: "Plain\n", hasId: false)
        await rig.model.start()
        return rig
    }

    @Test func aNoteThatIsNotOpenGetsItsIdLineAndIsPinned() async {
        let rig = await rigWithPlainNote()
        await rig.model.setPinned("a", true)
        #expect(rig.store.notes["a"]?.text == "---\nid: a\n---\nPlain\n")
        #expect(rig.store.idsWritten == ["a"])
        #expect(rig.model.pinned == ["a"])
        #expect(rig.store.saves.isEmpty)
    }

    @Test func aNoteThatHasAnIdIsNotWrittenForAPin() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.start()
        await rig.model.setPinned("a", true)
        #expect(rig.store.idsWritten.isEmpty)
        #expect(rig.model.pinned == ["a"])
    }

    @Test func listingOpeningAndStartingWriteNoId() async {
        let rig = await rigWithPlainNote()
        await rig.model.openNote("a")
        #expect(rig.store.idsWritten.isEmpty)
        #expect(rig.store.notes["a"]?.text == "Plain\n")
    }

    @Test func aFileChangedElsewhereIsLeftAloneAndNothingIsPinned() async {
        let rig = await rigWithPlainNote()
        // The core refuses when the file is not the version read: the outside change lands between the read and the write.
        rig.store.changeOutsideOnNextEnsure = "Theirs\n"
        await rig.model.setPinned("a", true)
        #expect(rig.store.notes["a"]?.text == "Theirs\n")
        #expect(rig.model.pinned.isEmpty)
        #expect(rig.model.notice?.title == "The note was not pinned")
    }

    @Test func theOpenNoteIsSavedFirstThenGivenItsLineAndThePageKeepsItsText() async {
        let rig = await rigWithPlainNote()
        await rig.model.openNote("a")
        rig.page.type("x")
        await rig.model.setPinned("a", true)
        #expect(rig.store.saves.map(\.text) == ["Plain\nx"])
        #expect(rig.store.notes["a"]?.text == "---\nid: a\n---\nPlain\nx")
        #expect(rig.page.text == "---\nid: a\n---\nPlain\nx")
        #expect(rig.model.pinned == ["a"])
        #expect(!rig.model.hasUnsavedChanges)
    }

    @Test func anOpenNoteWithNothingTypedGetsTheLineAndThePageIsToldOfIt() async {
        let rig = await rigWithPlainNote()
        await rig.model.openNote("a")
        await rig.model.setPinned("a", true)
        #expect(rig.store.notes["a"]?.text == "---\nid: a\n---\nPlain\n")
        #expect(rig.page.text == "---\nid: a\n---\nPlain\n")
        #expect(rig.page.savedTexts.last! == "---\nid: a\n---\nPlain\n")
        #expect(rig.model.pinned == ["a"])
    }

    @Test func aFailedSaveStopsBeforeAnyIdIsWritten() async {
        let rig = await rigWithPlainNote()
        await rig.model.openNote("a")
        rig.page.type("x")
        rig.store.failing.insert("save")
        await rig.model.setPinned("a", true)
        #expect(rig.store.idsWritten.isEmpty)
        #expect(rig.model.pinned.isEmpty)
        // The save's own message stays.
        #expect(rig.model.notice != nil && rig.model.notice?.title != "The note was not pinned")
    }

    @Test func typingDuringTheSaveStopsTheLineAndThePin() async {
        let rig = await rigWithPlainNote()
        await rig.model.openNote("a")
        rig.page.type("x")
        rig.page.afterTake = { rig.page.type("y") }
        await rig.model.setPinned("a", true)
        #expect(rig.store.idsWritten.isEmpty)
        #expect(rig.model.pinned.isEmpty)
        #expect(rig.page.text.contains("xy"))
    }

    @Test func aPinThatFailsAfterTheLineIsToldAndPinningAgainWorks() async {
        let rig = await rigWithPlainNote()
        rig.store.failing.insert("pin")
        await rig.model.setPinned("a", true)
        #expect(rig.store.idsWritten == ["a"])
        #expect(rig.model.pinned.isEmpty)
        #expect(rig.model.notice?.title == "The note was given its id but not pinned")
        await rig.model.setPinned("a", true)
        #expect(rig.store.idsWritten == ["a"])
        #expect(rig.model.pinned == ["a"])
    }

    @Test func aRefusedFrontMatterPinsNothing() async {
        let rig = await rigWithPlainNote()
        rig.store.refusesID = true
        await rig.model.setPinned("a", true)
        #expect(rig.model.pinned.isEmpty)
        #expect(rig.store.notes["a"]?.text == "Plain\n")
        #expect(rig.model.notice?.title == "The note was not pinned")
    }

    @Test func aSaveThatConflictsKeepsItsOwnMessage() async {
        let rig = await rigWithPlainNote()
        await rig.model.openNote("a")
        rig.page.type("x")
        rig.store.changeOutside("a", text: "Theirs\n")
        await rig.model.setPinned("a", true)
        #expect(rig.store.idsWritten.isEmpty && rig.model.pinned.isEmpty)
        #expect(rig.model.notice != nil && rig.model.notice?.title != "The note was not pinned")
    }

    @Test(arguments: [false, true]) func aCopyOfAnotherNoteIsNotPinned(open: Bool) async {
        let rig = await rigWithPlainNote()
        rig.store.copies = ["a"]
        if open { await rig.model.openNote("a") }
        await rig.model.setPinned("a", true)
        #expect(rig.store.idsWritten.isEmpty && rig.model.pinned.isEmpty)
        #expect(rig.model.notice?.message.contains("copy of another note") == true)
    }

    @Test(arguments: [false, true]) func aNoteTheListIsNotShowingCanBePinned(open: Bool) async {
        let rig = await rigWithPlainNote()
        // Added after the list was read, so the list does not have it.
        rig.store.add("b", title: "B", text: "Plain\n", hasId: false)
        if open { await rig.model.openNote("b") }
        #expect(!rig.model.notes.contains { $0.meta.id == "b" })
        await rig.model.setPinned("b", true)
        #expect(rig.store.idsWritten == ["b"])
        #expect(rig.model.pinned == ["b"])
    }

    @Test func theRememberedTasksNoteIsStillKnownAfterItIsPinned() async {
        let rig = await rigWithPlainNote()
        var remembered: String? = "path:" + rig.store.notes["a"]!.meta.path
        rig.model.tasksNoteID = { remembered }
        rig.model.rememberTasksNote = { remembered = $0 }
        await rig.model.setPinned("a", true)
        #expect(remembered == "a")
    }
}
