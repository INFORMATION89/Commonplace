import CommonplaceCore
import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

// An edit to a note's `id:` line: what was kept under the old id goes with the note.

@MainActor struct EditedIDTests {
    /// Note "a" open, pinned and a sticky.
    private func opened() async -> Rig {
        let rig = Rig()
        rig.note("a", body: "Lime\n")
        await rig.model.start()
        await rig.model.openNote("a")
        await rig.model.setSticky("a", true)
        await rig.model.setPinned("a", true)
        return rig
    }

    private func editID(_ rig: Rig) async {
        rig.store.savesUnder = "z"
        rig.page.text = rig.page.text.replacingOccurrences(of: "id: a\n", with: "id: z\n")
        rig.page.type("")
        await rig.model.save()
    }

    @Test func thePageTakesTheNewIDBeforeItsSaveReply() async {
        let rig = await opened()
        rig.page.calls = []
        await editID(rig)
        let calls = rig.page.calls
        #expect(
            (calls.firstIndex(of: "adopt z") ?? .max) < (calls.firstIndex { $0.hasPrefix("saved") } ?? .min))
        #expect(rig.model.openID == "z")
    }

    @Test func theListRowThePinAndTheStickyFollow() async {
        let rig = await opened()
        await editID(rig)
        #expect(rig.model.notes.map(\.meta.id) == ["z"])
        #expect(rig.model.pinned == ["z"])
        #expect(rig.store.library.text.contains("\"z\""))
        #expect(!rig.store.library.text.contains("\"a\""))
    }

    @Test func anEntryAlreadyUnderTheNewIDIsLeftAsItIs() async throws {
        let rig = await opened()
        let theirs = try LibraryDetails.text(rig.store.library.text, tint: "plum", note: "z")
        rig.store.library = LooksFile(text: theirs, hash: FakeStore.hash(theirs))
        await editID(rig)
        #expect(rig.store.library.text == theirs)
    }

    @Test func looksAreAskedForAgainAndWritten() async {
        let rig = await opened()
        // What the page files under the new id once it has it.
        rig.page.afterTake = { [page = rig.page] in
            page.afterTake = nil
            page.looks = "looks under z"
        }
        await editID(rig)
        #expect(rig.store.looks.text == "looks under z")
    }

    @Test(arguments: [true, false]) func aTypedTitleIsStillApplied(_ changesID: Bool) async {
        let rig = await opened()
        rig.page.typedTitle = "Plum"
        if changesID { await editID(rig) } else { await rig.model.save() }
        #expect(rig.model.notes.map(\.meta.title) == ["Plum"])
    }

    @Test func lettersTypedInTheTitleWhileTheSaveRanStay() async {
        let rig = await opened()
        rig.page.typedTitle = "Plum"
        rig.page.afterTake = { [page = rig.page] in
            page.afterTake = nil
            page.typedTitle = "Plum pie"
        }
        await editID(rig)
        #expect(rig.page.typedTitle == "Plum pie")
        await rig.model.save()
        #expect(rig.model.notes.map(\.meta.title) == ["Plum pie"])
    }

    @Test func aPinThatCouldNotMoveIsToldAndTriedAgain() async {
        let rig = await opened()
        rig.store.broken = ["pin", "search"]
        await editID(rig)
        #expect(rig.model.notice?.title == "The note was not pinned again")
        rig.store.broken = []
        await rig.model.showScope(.all)
        #expect(rig.model.pinned == ["z"])
        #expect(rig.model.notice == nil)
    }

    @Test func anOrdinarySaveListsAndReadsNothing() async {
        // Not the sticky: the list reads a changed sticky for the lines that name it.
        let rig = Rig()
        rig.note("a", body: "Lime\n")
        await rig.model.start()
        await rig.model.openNote("a")
        let (reads, listings) = (rig.store.reads, rig.store.listings)
        rig.page.calls = []
        rig.page.type("more\n")
        await rig.model.save()
        #expect(rig.store.reads == reads && rig.store.listings == listings)
        #expect(rig.page.calls.filter { $0 == "take" }.count == 1)
    }
}
