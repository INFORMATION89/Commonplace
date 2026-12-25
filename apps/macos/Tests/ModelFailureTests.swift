import CommonplaceCore
import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

// Automated tests: failures and outside changes, with a stand-in page and library.

@MainActor
struct ModelFailureTests {
    // MARK: Saving fails

    @Test func aFailedSaveKeepsTheNoteOpenAndSaysSo() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.page.type("precious")
        rig.store.failing = ["save"]
        let outcome = await rig.model.save()
        #expect(outcome == .failed)
        #expect(rig.model.state == .failed)
        #expect(rig.model.notice?.kind == .error)
        #expect(rig.model.openID == "a")
        #expect(rig.page.text.hasSuffix("precious"))
        #expect(rig.model.hasUnsavedChanges)
    }

    @Test func aFailedSaveCanBeRetried() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.page.type("again")
        rig.store.failing = ["save"]
        _ = await rig.model.save()
        let outcome = await rig.model.save()
        #expect(outcome == .saved)
        #expect(rig.store.notes["a"]?.text.hasSuffix("again") == true)
        #expect(rig.model.notice == nil)
        #expect(rig.model.state == .saved)
    }

    @Test func leavingIsRefusedWhileTheNoteCannotBeSaved() async {
        let rig = Rig()
        rig.note("a")
        rig.note("b")
        await rig.model.openNote("a")
        rig.page.type("stay")
        rig.store.broken = ["save"]
        await rig.model.openNote("b")
        #expect(rig.model.openID == "a")
        #expect(rig.page.text.hasSuffix("stay"))
    }

    @Test func deletingIsRefusedWhileTheNoteCannotBeSaved() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.page.type("stay")
        rig.store.broken = ["save"]
        await rig.model.deleteOpenNote()
        #expect(rig.store.notes["a"] != nil)
        #expect(rig.model.openID == "a")
    }

    @Test func quittingAfterAFailedSaveKeepsARecoveryCopy() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.page.type("words")
        rig.store.broken = ["save"]
        let allowed = await rig.model.prepareToQuit()
        #expect(allowed)
        #expect(rig.store.recovered.count == 1)
        #expect(rig.store.recovered.first?.hasSuffix("words") == true)
    }

    @Test func quittingIsCancelledWhenEvenTheRecoveryCopyFails() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.page.type("words")
        rig.store.broken = ["save", "keepRecoveryCopy"]
        let allowed = await rig.model.prepareToQuit()
        #expect(!allowed)
        #expect(rig.model.notice?.kind == .error)
        #expect(rig.model.hasUnsavedChanges)
        #expect(rig.page.text.hasSuffix("words"))
    }

    @Test func quittingWithNothingUnsavedWritesNothing() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        let allowed = await rig.model.prepareToQuit()
        #expect(allowed)
        #expect(rig.store.saves.isEmpty)
        #expect(rig.store.recovered.isEmpty)
    }

    @Test func quittingSavesWhatWasTypedFirst() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.page.type("last words")
        let allowed = await rig.model.prepareToQuit()
        #expect(allowed)
        #expect(rig.store.notes["a"]?.text.hasSuffix("last words") == true)
    }

    @Test func anAppKilledBetweenSavesLosesOnlyWhatCameAfterTheLastSave() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.page.type("saved ")
        await rig.model.save()
        rig.page.type("lost")
        // The process is killed here: the library is all that is left.
        let after = Rig()
        after.store.notes = rig.store.notes
        await after.model.openNote("a")
        #expect(after.page.text.hasSuffix("saved "))
        #expect(!after.page.text.contains("lost"))
    }

    // MARK: The page misbehaves

    @Test func anEmptyReplyIsNeverSaved() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.model.pageLooksChanged(session: rig.page.session!)
        rig.page.forgedText = ""
        let outcome = await rig.model.save()
        #expect(outcome == .unanswered)
        #expect(rig.store.saves.isEmpty)
        #expect(rig.store.notes["a"]?.text.hasPrefix("---") == true)
    }

    @Test func aReplyFromBeforeChangesWeKnowAboutIsNeverSaved() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.page.type("one")
        rig.page.type("two")
        rig.page.forgedRevision = 1
        rig.page.forgedText = "---\nid: a\n---\nBody\none"
        let outcome = await rig.model.save()
        #expect(outcome == .unanswered)
        #expect(rig.store.saves.isEmpty)
    }

    @Test func aPageThatStopsAnsweringIsRestartedAndTheNoteReopenedFromDisk() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.page.type("will be missing")
        rig.page.answers = false
        rig.page.revives = true
        let outcome = await rig.model.save()
        #expect(outcome == .unanswered)
        #expect(rig.page.restarts == 1)
        #expect(rig.store.saves.isEmpty)
        #expect(rig.store.notes["a"]?.text.contains("will be missing") == false)
        #expect(rig.model.notice?.message.contains("last moments") == true)
    }

    @Test func aPageProcessThatEndsWhileTypingIsRestartedWithoutSavingAnything() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.page.type("typing")
        rig.page.revives = true
        await rig.model.pageStopped()
        #expect(rig.page.restarts == 1)
        #expect(rig.store.saves.isEmpty)
        #expect(rig.page.openRequests.last?.id == "a")
        #expect(rig.model.openID == "a")
        #expect(rig.model.notice?.kind == .warning)
    }

    @Test func aPageThatNeverAnswersTheOpenLeavesNothingOpen() async {
        let rig = Rig()
        rig.note("a")
        rig.page.answers = false
        await rig.model.openNote("a")
        #expect(rig.model.openID == nil)
        #expect(rig.page.restarts == 1)
        #expect(rig.model.notice?.kind == .error)
    }

    // MARK: Looks never hold up the text

    @Test func looksThatCannotBeReadDoNotStopTheNote() async {
        let rig = Rig()
        rig.note("a")
        rig.store.broken = ["readLooks"]
        await rig.model.openNote("a")
        #expect(rig.model.openID == "a")
        #expect(rig.page.openRequests.last?.looks == "")
        rig.page.type("text")
        await rig.model.save()
        #expect(rig.store.notes["a"]?.text.hasSuffix("text") == true)
    }

    @Test func previewedLooksAreNeverWritten() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.page.looks = "chosen"
        rig.model.pageLooksChanged(session: rig.page.session!)
        await rig.model.holdLooks()
        #expect(rig.store.looks.text == "chosen")
        rig.page.looks = "preview"
        rig.model.pageLooksChanged(session: rig.page.session!)
        await rig.model.save()
        #expect(rig.store.looks.text == "chosen")
        rig.page.looks = "restored"
        rig.model.releaseLooks()
        await rig.model.save()
        #expect(rig.store.looks.text == "restored")
    }

    /// Holds the looks, previews one, and lets an autosave take it from the page.
    private func previewing(_ rig: Rig) async {
        rig.note("a")
        await rig.model.openNote("a")
        rig.page.looks = "chosen"
        rig.model.pageLooksChanged(session: rig.page.session!)
        await rig.model.holdLooks()
        rig.page.looks = "preview"
        rig.model.pageLooksChanged(session: rig.page.session!)
        await rig.model.save()
        #expect(rig.store.looks.text == "chosen")
    }

    private func looksWrites(_ rig: Rig) -> Int { rig.store.log.filter { $0 == "saveLooks" }.count }

    @Test(arguments: ["preview", "restored-after", "other"])
    func theChoiceAfterAPreviewIsWrittenOnce(_ choice: String) async {
        let rig = Rig()
        await previewing(rig)
        // What the page shows when the list closes: the previewed font chosen, the old one put back, or another.
        let final = choice == "restored-after" ? "chosen" : choice
        rig.page.looks = final
        rig.model.releaseLooks()
        await rig.model.save()
        await rig.model.save()
        #expect(rig.store.looks.text == final)
        // Once before the preview and once for what was chosen.
        #expect(looksWrites(rig) == 2)
    }

    @Test func quittingWhilePreviewingWritesNoPreview() async {
        let rig = Rig()
        await previewing(rig)
        #expect(await rig.model.prepareToQuit())
        #expect(rig.store.looks.text == "chosen")
        #expect(looksWrites(rig) == 1)
    }

    @Test(arguments: [false, true])
    func aPreviewIsDroppedWithItsNoteOrPage(_ pageLost: Bool) async {
        let rig = Rig()
        rig.note("b")
        await previewing(rig)
        if pageLost { await rig.model.pageStopped() } else { await rig.model.openNote("b") }
        rig.model.releaseLooks()
        await rig.model.save()
        #expect(rig.store.looks.text == "chosen")
        #expect(looksWrites(rig) == 1)
    }

    @Test func aChoiceStillOwedAtANewHoldIsWritten() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.store.broken = ["save"]
        rig.page.looks = "chosen"
        rig.page.type("text")
        await rig.model.holdLooks()
        rig.store.broken = []
        rig.model.releaseLooks()
        await rig.model.save()
        #expect(rig.store.savedLooks == ["chosen"])
    }

    @Test func aSecondHoldWithoutAReleaseNeverWritesThePreview() async {
        let rig = Rig()
        await previewing(rig)
        await rig.model.holdLooks()
        rig.page.looks = "chosen"
        rig.model.releaseLooks()
        await rig.model.save()
        #expect(rig.store.looks.text == "chosen")
        #expect(!rig.store.savedLooks.contains("preview"))
    }

    /// Ends the preview, with the page's final look arriving only when `arrive` is called.
    private func ending(_ rig: Rig, with final: String) -> () -> Void {
        let (stream, continuation) = AsyncStream<Void>.makeStream()
        rig.model.releaseLooks {
            for await _ in stream {}
            rig.page.looks = final
            rig.model.pageLooksChanged(session: rig.page.session!)
        }
        return { continuation.finish() }
    }

    /// Lets queued work run up to where it has to wait.
    private func settle() async { for _ in 0..<50 { await Task.yield() } }

    @Test func quittingWaitsForThePreviewToEnd() async {
        let rig = Rig()
        await previewing(rig)
        let arrive = ending(rig, with: "final")
        let quit = Task { await rig.model.quit(typed: { 0 }, saveQuickSticky: { nil }) }
        await settle()
        arrive()
        #expect(await quit.value.allowed)
        #expect(rig.store.looks.text == "final")
    }

    @Test func leavingTheNoteWaitsForThePreviewToEnd() async {
        let rig = Rig()
        await previewing(rig)
        rig.note("b")
        let arrive = ending(rig, with: "final")
        let switching = Task { await rig.model.openNote("b") }
        await settle()
        arrive()
        await switching.value
        #expect(rig.model.openID == "b")
        #expect(rig.store.looks.text == "final")
    }

    @Test func aChoiceStillArrivingSurvivesTheNextPreview() async {
        let rig = Rig()
        await previewing(rig)
        let arrive = ending(rig, with: "final")
        let next = Task { await rig.model.holdLooks() }
        await settle()
        arrive()
        await next.value
        rig.page.looks = "another preview"
        rig.model.pageLooksChanged(session: rig.page.session!)
        _ = await rig.model.quit(typed: { 0 }, saveQuickSticky: { nil })
        #expect(rig.store.looks.text == "final")
        #expect(!rig.store.savedLooks.contains("another preview"))
    }

    @Test func quittingTellsThatALookWasNotSavedWithItsText() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.store.broken = ["save"]
        rig.page.looks = "chosen"
        rig.page.type("text")
        rig.model.pageLooksChanged(session: rig.page.session!)
        let quit = await rig.model.quit(typed: { 0 }, saveQuickSticky: { nil })
        #expect(!quit.allowed)
        #expect(rig.model.notice?.title == "Your looks were not saved")
        #expect(rig.model.notice?.message.hasPrefix("The looks you changed") == true)
    }

    @Test func looksThatCannotBeSavedNeverDelayTheText() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.store.broken = ["saveLooks"]
        rig.page.looks = "{\"format\":1}"
        rig.page.type("text")
        let outcome = await rig.model.save()
        #expect(outcome == .saved)
        #expect(rig.store.notes["a"]?.text.hasSuffix("text") == true)
        #expect(rig.model.notice?.title == "Looks could not be saved")
        // And they are tried again with the next save.
        rig.store.broken = []
        rig.page.type("more")
        await rig.model.save()
        #expect(rig.store.looks.text == "{\"format\":1}")
    }

    @Test func looksChangedOutsideAreNotOverwrittenSilently() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.store.looks = LooksFile(
            text: "{\"format\":1,\"theirs\":true}", hash: FakeStore.hash("{\"format\":1,\"theirs\":true}"))
        rig.page.looks = "{\"format\":1}"
        rig.page.type("x")
        await rig.model.save()
        #expect(rig.store.looks.text.contains("theirs"))
        #expect(rig.model.notice?.title == "The looks file changed outside the app")
        #expect(rig.store.notes["a"]?.text.hasSuffix("x") == true)
    }

    // MARK: Outside changes

    @Test func aChangeOutsideIsLoadedWhenNothingIsUnsaved() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.store.changeOutside("a", text: "---\nid: a\n---\nChanged elsewhere\n")
        await rig.model.refresh()
        #expect(rig.page.text.hasSuffix("Changed elsewhere\n"))
        #expect(rig.page.openRequests.count == 2)
        #expect(rig.store.saves.isEmpty)
    }

    @Test func aChangeOutsideIsNeverLoadedOverTypingAndTheTypingGoesToACopyAtOnce() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.page.type("mine")
        rig.store.changeOutside("a", text: "---\nid: a\n---\nTheirs\n")
        await rig.model.refresh()
        // Theirs is untouched; mine is in a copy; the page now holds the copy, with its history.
        #expect(rig.store.notes["a"]?.text == "---\nid: a\n---\nTheirs\n")
        let copy = rig.store.notes.values.first { $0.meta.id.hasPrefix("copy") }
        #expect(copy?.text.hasSuffix("mine") == true)
        #expect(rig.model.openID == copy?.meta.id)
        #expect(rig.page.calls.contains { $0.hasPrefix("adopt copy") })
        #expect(rig.page.openRequests.count == 1)
        #expect(rig.model.state == .conflict)
        #expect(rig.model.notice?.kind == .warning)
    }

    @Test func aNoteRemovedOutsideWhileCleanIsClosedWithAMessage() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.store.removeOutside("a")
        await rig.model.refresh()
        #expect(rig.model.openID == nil)
        #expect(rig.model.notice?.title == "The open note is gone")
        #expect(rig.model.notes.isEmpty)
    }

    @Test func aNoteRemovedOutsideWhileUnsavedKeepsTheTextAndSaysSo() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.page.type("keep me")
        rig.store.removeOutside("a")
        await rig.model.refresh()
        #expect(rig.model.openID == "a")
        let outcome = await rig.model.save()
        #expect(outcome == .failed)
        #expect(rig.page.text.hasSuffix("keep me"))
        let allowed = await rig.model.prepareToQuit()
        #expect(allowed)
        #expect(rig.store.recovered.first?.hasSuffix("keep me") == true)
    }

    @Test func aNoteRenamedOutsideKeepsItsTextAndTakesTheNewTitle() async {
        let rig = Rig()
        rig.note("a", "Before")
        await rig.model.openNote("a")
        rig.store.notes["a"]?.meta.title = "After"
        await rig.model.refresh()
        #expect(rig.page.title == "After")
        #expect(rig.page.openRequests.count == 1)
        #expect(rig.model.openTitle == "After")
    }

    @Test func aListThatCannotBeReadSaysSoWithoutClosingTheNote() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.store.failing = ["search"]
        await rig.model.refresh()
        #expect(rig.model.openID == "a")
        #expect(rig.model.notice?.kind == .error)
    }

    // MARK: Recently Deleted and search

    @Test func aDeletedNoteCanBeRestoredFromTheListOrRemovedForGood() async {
        let rig = Rig()
        rig.note("a", "One")
        rig.note("b", "Two")
        await rig.model.openNote("a")
        await rig.model.deleteOpenNote()
        await rig.model.showDeleted()
        #expect(rig.model.deleted.map(\.title) == ["One"])
        let id = rig.model.deleted[0].deletionId
        await rig.model.restore(id, thenOpen: false)
        #expect(rig.model.deleted.isEmpty)
        #expect(rig.store.notes["a"] != nil)
        await rig.model.hideDeleted()
        await rig.model.openNote("b")
        await rig.model.deleteOpenNote()
        await rig.model.showDeleted()
        await rig.model.purge(rig.model.deleted[0].deletionId)
        #expect(rig.model.deleted.isEmpty)
        #expect(rig.store.trash.isEmpty)
    }

    @Test func searchShowsOnlyNotesWithEveryWordAndEmptyShowsAll() async {
        let rig = Rig()
        rig.note("a", "Garden", body: "tomatoes and basil\n")
        rig.note("b", "Kitchen", body: "basil pesto\n")
        await rig.model.start()
        rig.model.search("basil tomatoes")
        await rig.clock.advance(AppConfig.searchPause)
        await rig.model.idle()
        #expect(rig.model.notes.map(\.meta.id) == ["a"])
        rig.model.search("")
        await rig.model.idle()
        #expect(rig.model.notes.count == 2)
    }

    @Test func aPinnedNoteMovesToThePinnedGroupAndBack() async {
        let rig = Rig()
        rig.note("a", "Garden", body: "tomatoes\n")
        rig.note("b", "Kitchen", body: "basil\n")
        await rig.model.start()
        await rig.model.setPinned("b", true)
        #expect(rig.model.pinned == ["b"])
        #expect(rig.model.groups.first?.kind == .pinned)
        #expect(rig.model.groups.first?.notes.map(\.meta.id) == ["b"])
        await rig.model.setPinned("b", false)
        #expect(rig.model.pinned.isEmpty)
        #expect(rig.model.groups.first?.kind != .pinned)
    }

    @Test func aPinsFileThatCannotBeReadNeverStopsTheListOrANoteOpening() async {
        let rig = Rig()
        rig.note("a", "Garden", body: "tomatoes\n")
        rig.store.broken.insert("pinned")
        await rig.model.start()
        #expect(rig.model.notes.map(\.meta.id) == ["a"])
        #expect(rig.model.pinned.isEmpty)
        await rig.model.openNote("a")
        #expect(rig.model.openID == "a")
        #expect(rig.model.notice == nil)
    }

    @Test func aSearchSupersededByTypingNeverShowsOldResults() async {
        let rig = Rig()
        rig.note("a", "Garden", body: "tomatoes\n")
        rig.note("b", "Kitchen", body: "pesto\n")
        await rig.model.start()
        rig.model.search("tomatoes")
        await rig.clock.advance(AppConfig.searchPause / 2)
        rig.model.search("pesto")
        await rig.clock.advance(AppConfig.searchPause)
        await rig.model.idle()
        #expect(rig.model.notes.map(\.meta.id) == ["b"])
    }
}

/// The hold and the release as the tests above write them.
extension NotesModel {
    fileprivate func holdLooks() async { await beginLooksPreview().held.value }
    fileprivate func releaseLooks() { endLooksPreview(looksPreview ?? 0) {} }
    fileprivate func releaseLooks(after sent: @escaping () async -> Void) {
        endLooksPreview(looksPreview ?? 0, after: sent)
    }
}
