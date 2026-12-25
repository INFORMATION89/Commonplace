import CommonplaceCore
import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

// Automated tests, one per defect found driving the real window: each kept someone's work from reaching a file.
// The page is a stand-in that holds the text; messages that are late are made late on purpose.

@MainActor
struct ModelReviewTests {
    @Test func typingThenSwitchingAtOnceKeepsTheText() async {
        let rig = Rig()
        rig.note("a")
        rig.note("b")
        await rig.model.openNote("a")
        rig.page.typeQuietly("typed in the same instant")
        await rig.model.openNote("b")
        #expect(rig.store.notes["a"]?.text.hasSuffix("typed in the same instant") == true)
    }

    @Test func scrollingWithoutEditingIsRememberedAtQuit() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.page.place = Place(head: 9, top: Place.Anchor(from: 4, offset: 12))
        #expect(await rig.model.prepareToQuit())
        #expect(rig.places.value?.place?.head == 9)
    }

    @Test func aTitleMessageDoesNotRenameWhicheverNoteIsOpenWhenItsTurnComes() async {
        let rig = Rig()
        rig.note("a", "Alpha")
        rig.note("b", "Beta")
        await rig.model.openNote("a")
        // The queue is busy saving "a" while the person asks for "b"; then a title message for "a" arrives.
        rig.page.holdNextTake = true
        let saving = Task { await rig.model.save() }
        await waitUntil { rig.page.isHolding }
        let toB = Task { await rig.model.openNote("b") }
        await waitUntil { rig.model.waiting == 1 }
        rig.model.pageTitled(session: "s1")
        await waitUntil { rig.model.waiting == 2 }
        rig.page.release()
        _ = await saving.value
        await toB.value
        await rig.model.idle()
        #expect(rig.store.notes["b"]?.meta.title == "Beta")
    }

    @Test func anOutsideChangeWhileTypingIsInFlightNeverLoadsOverTheTyping() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.page.typeQuietly("my words")
        rig.store.changeOutside("a", text: "---\nid: a\n---\nsomeone else\n")
        await rig.model.refresh()
        let everything = rig.store.notes.values.map(\.text)
        #expect(everything.contains { $0.contains("my words") })
        #expect(rig.page.text.contains("my words"))
    }

    @Test func undoStillRestoresWhenAnotherNoteIsChosenRightAfter() async {
        let rig = Rig()
        rig.note("a")
        rig.note("b")
        rig.note("c")
        await rig.model.openNote("a")
        await rig.model.deleteOpenNote()
        rig.page.holdNextOpen = true
        let first = Task { await rig.model.openNote("b") }
        await waitUntil { rig.page.isHolding }
        let undo = Task { await rig.model.undoDelete() }
        await waitUntil { rig.model.waiting == 1 }
        let later = Task { await rig.model.openNote("c") }
        await waitUntil { rig.model.waiting == 2 }
        rig.page.release()
        await first.value
        await undo.value
        await later.value
        #expect(rig.store.notes["a"] != nil)
    }

    @Test func textKeptFromAFailedSaveSurvivesThePageEnding() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.page.type("do not lose")
        rig.store.broken = ["save"]
        #expect(await rig.model.save() == .failed)
        rig.page.answers = false
        rig.page.revives = true
        await rig.model.pageStopped()
        #expect(rig.store.recovered.contains { $0.hasSuffix("do not lose") })
        #expect(rig.model.notice?.message.contains("recover") == true)
    }

    @Test func quittingWhileThePageIsBusyIsCancelledOnceThenAllowed() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.page.type("maybe lost")
        rig.page.answers = false
        #expect(await rig.model.prepareToQuit() == false)
        #expect(rig.model.notice?.kind == .error)
        #expect(await rig.model.prepareToQuit())
    }

    @Test func quittingOnAnUnexpectedReplyIsCancelledOnceThenAllowed() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.page.type("still in the editor")
        rig.page.forgedRevision = -1
        #expect(await rig.model.prepareToQuit() == false)
        #expect(await rig.model.prepareToQuit())
    }

    @Test func afterAFailedLooksReadNoLooksAreWrittenOverEveryonesLooks() async {
        let rig = Rig()
        rig.note("a")
        rig.store.looks = LooksFile(text: "{\"others\":1}", hash: FakeStore.hash("{\"others\":1}"))
        rig.store.failing = ["readLooks"]
        await rig.model.openNote("a")
        rig.page.looks = "{\"only\":\"this note\"}"
        rig.page.type("x")
        _ = await rig.model.save()
        #expect(rig.store.looks.text == "{\"others\":1}")
    }

    @Test func textIsWrittenBeforeLooks() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.page.looks = "{\"v\":1}"
        rig.page.type("x")
        _ = await rig.model.save()
        #expect(rig.store.log == ["save", "saveLooks"])
    }

    @Test func aTitleTypedThenAnotherNoteClickedKeepsTheTitle() async {
        let rig = Rig()
        rig.note("a", "Old")
        rig.note("b")
        await rig.model.openNote("a")
        rig.page.typedTitle = "Fresh name"
        await rig.model.openNote("b")
        #expect(rig.store.notes["a"]?.meta.title == "Fresh name")
    }

    @Test func aTitleTypedThenQuitKeepsTheTitle() async {
        let rig = Rig()
        rig.note("a", "Old")
        await rig.model.openNote("a")
        rig.page.typedTitle = "Fresh name"
        #expect(await rig.model.prepareToQuit())
        #expect(rig.store.notes["a"]?.meta.title == "Fresh name")
    }

    @Test func typingWhileTheSwitchRunsIsSavedAndTheSwitchRepeated() async {
        let rig = Rig()
        rig.note("a")
        rig.note("b")
        await rig.model.openNote("a")
        rig.page.holdNextOpen = true
        let switching = Task { await rig.model.openNote("b") }
        await waitUntil { rig.page.isHolding }
        // 34 letters arrive while the page is being handed the other note.
        for _ in 0..<34 { rig.page.type("x") }
        rig.page.release()
        await switching.value
        #expect(rig.store.notes["a"]?.text.hasSuffix(String(repeating: "x", count: 34)) == true)
        #expect(rig.model.openID == "b")
    }

    @Test func typingWhileADeleteRunsIsSavedBeforeTheNoteGoes() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.page.afterTake = { [page = rig.page] in
            page.afterTake = nil
            page.type("late")
        }
        await rig.model.deleteOpenNote()
        let deleted = rig.store.trash.values.first?.text
        #expect(deleted?.hasSuffix("late") == true)
    }

    @Test func aSaveUpdatesOneRowAndNeverRereadsTheLibrary() async {
        let rig = Rig()
        rig.note("a", "Alpha")
        rig.note("b", "Beta")
        await rig.model.start()
        await rig.model.openNote("a")
        let listed = rig.store.listings
        rig.page.type("more")
        rig.page.typedTitle = "Alpha two"
        #expect(await rig.model.save() == .saved)
        #expect(rig.store.listings == listed)
        #expect(rig.model.notes.first?.meta.title == "Alpha two")
        #expect(rig.model.notes.count == 2)
    }

    @Test func theSearchWordsAreOneCopyAndANewNoteKeepsThem() async {
        let rig = Rig()
        rig.note("a", "Alpha")
        await rig.model.start()
        rig.model.search("beta")
        await rig.model.idle()
        #expect(rig.model.query == "beta")
        await rig.model.newNote()
        #expect(rig.model.query == "beta")
        #expect(rig.model.openID != nil && rig.model.openID != "a")
        #expect(!rig.model.notes.contains { $0.meta.id == rig.model.openID })
        #expect(rig.model.notice?.title == "Created in Loose Notes")
    }
}
