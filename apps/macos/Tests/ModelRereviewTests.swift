import CommonplaceCore
import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

// Second review: each of these kept someone's work from reaching a file, or told nobody it had not.

@MainActor
struct ModelRereviewTests {
    private func changeLooksOutside(_ rig: Rig, to text: String) {
        rig.store.looks = LooksFile(text: text, hash: FakeStore.hash(text))
    }

    @Test func afterTheLooksFileChangedElsewhereNoLooksAreWrittenUntilItIsReadAgain() async {
        let rig = Rig()
        rig.note("a")
        rig.note("b")
        await rig.model.openNote("a")
        changeLooksOutside(rig, to: "other device")
        rig.page.looks = "mine, first"
        await rig.model.save()
        #expect(rig.model.notice?.message.localizedCaseInsensitiveContains("open another note") == true)
        // The next save must not move the base to the other device's file and write the page's whole file over it.
        rig.page.looks = "mine, second"
        await rig.model.save()
        #expect(rig.store.looks.text == "other device")
        #expect(!rig.store.log.contains("saveLooks"))
        // Opening a note reads the file again: looks are written from there on.
        await rig.model.openNote("b")
        rig.page.looks = "mine, third"
        await rig.model.save()
        #expect(rig.store.looks.text == "mine, third")
    }

    @Test func aRefusedSwitchPutsBackWhatThisNoteKnewOfTheLooksFile() async {
        let rig = Rig()
        rig.note("a")
        rig.note("b")
        await rig.model.openNote("a")
        changeLooksOutside(rig, to: "other device")
        // Typing arrives after the leave's own take, so the page then answers behind; its looks go with the retry.
        rig.page.afterTake = { [page = rig.page] in
            page.afterTake = nil
            page.looks = "mine"
            page.typeQuietly("typed in the same instant")
        }
        // show() reads the new file, then the page says behind: the old note's record must not be the new read's.
        await rig.model.openNote("b")
        #expect(rig.store.looks.text == "other device")
    }

    @Test func looksThatCouldNotBeWrittenSurviveARefusedSwitch() async {
        let rig = Rig()
        rig.note("a")
        rig.note("b")
        await rig.model.openNote("a")
        rig.page.afterTake = { [page = rig.page] in
            page.afterTake = nil
            page.typeQuietly("typed in the same instant")
        }
        // The leave's own write of the looks fails once, then the page answers behind.
        rig.store.failing = ["saveLooks"]
        rig.page.looks = "kept in memory"
        await rig.model.openNote("b")
        #expect(rig.store.looks.text == "kept in memory")
    }

    @Test func autosaveNeverAppliesATitleOnlyTheTitleMessageAndLeavingDo() async {
        let rig = Rig()
        rig.note("a", "Alpha")
        await rig.model.openNote("a")
        rig.page.typedTitle = "Shopping"
        rig.page.type("body")
        await rig.autosave()
        #expect(rig.store.notes["a"]?.meta.title == "Alpha")
        #expect(rig.store.notes["a"]?.text.hasSuffix("body") == true)
        // The person finishes the title: now it is applied.
        rig.model.pageTitled(session: rig.model.openSession!)
        await rig.model.idle()
        #expect(rig.store.notes["a"]?.meta.title == "Shopping")
    }

    @Test func quittingWithATitleThatCouldNotBeWrittenIsCancelledOnceThenAllowed() async {
        let rig = Rig()
        rig.note("a", "Alpha")
        await rig.model.openNote("a")
        rig.store.broken = ["rename"]
        rig.page.typedTitle = "New title"
        #expect(await rig.model.prepareToQuit() == false)
        #expect(rig.model.notice?.message.contains("Quit again") == true)
        #expect(await rig.model.prepareToQuit() == true)
    }

    @Test func quittingWithLooksThatCouldNotBeWrittenIsCancelledOnceThenAllowed() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.store.broken = ["saveLooks"]
        rig.page.looks = "only in memory"
        #expect(await rig.model.prepareToQuit() == false)
        #expect(await rig.model.prepareToQuit() == true)
    }

    @Test func refreshFindingTheNoteGoneDoesNotCloseOverTextTypedSinceTheTake() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.store.removeOutside("a")
        // Typing arrives after refresh's own take, before it closes the page.
        rig.page.afterTake = { [page = rig.page] in
            page.afterTake = nil
            page.typeQuietly("late")
        }
        await rig.model.refresh()
        let kept = rig.page.session != nil || rig.store.recovered.contains { $0.hasSuffix("late") }
        #expect(kept)
    }

    @Test func aRecoveryCopyThatFailedIsStillOwedAfterTheNoteIsReopenedAndSavedClean() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.page.type("do not lose")
        rig.store.broken = ["save", "keepRecoveryCopy"]
        #expect(await rig.model.save() == .failed)
        rig.page.answers = false
        rig.page.revives = true
        await rig.model.pageStopped()
        #expect(rig.model.notice?.title == "Your text could not be kept")
        rig.store.broken = ["keepRecoveryCopy"]
        // The reopened note is saved clean: that is not a save of the lost text.
        await rig.model.save()
        #expect(await rig.model.prepareToQuit() == false)
        rig.store.broken = []
        #expect(await rig.model.prepareToQuit() == true)
        #expect(rig.store.recovered.contains { $0.hasSuffix("do not lose") })
    }
}
