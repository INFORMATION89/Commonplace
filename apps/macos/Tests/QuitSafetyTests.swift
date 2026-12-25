import CommonplaceCore
import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

/// Quitting and the page ending: typing that arrives while a save runs is never dropped.
@MainActor struct QuitSafetyTests {
    @Test func typingInTheMainEditorDuringQuickStickysSaveIsSavedBeforeQuitting() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        var saves = 0
        let result = await rig.model.quit(
            typed: { 0 },
            saveQuickSticky: {
                saves += 1
                if saves == 1 { rig.page.type("late words") }
                return nil
            })
        #expect(result.allowed && saves == 2)
        #expect(rig.store.notes["a"]?.text.hasSuffix("late words") == true)
    }

    @Test func typingThatNeverStopsWaitsOnceThenQuitGoesAhead() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        var saves = 0
        let save: () async -> Notice? = {
            saves += 1
            rig.page.type("x")
            return nil
        }
        let first = await rig.model.quit(typed: { 0 }, saveQuickSticky: save)
        // Only the main editor was typing, so Quick Sticky is not brought forward (no held notice for it).
        #expect(
            !first.allowed && first.held == nil && rig.model.notice?.title == "Still saving what you typed")
        #expect(saves == AppConfig.quitPasses)
        let second = await rig.model.quit(typed: { 0 }, saveQuickSticky: save)
        #expect(second.allowed)
        // The text that was typed is in the note, even for the quit that waited.
        #expect(rig.store.notes["a"]?.text.hasSuffix(String(repeating: "x", count: saves)) == true)
    }

    @Test func aQuietQuitIsOnePass() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        var saves = 0
        let result = await rig.model.quit(
            typed: { 0 },
            saveQuickSticky: {
                saves += 1
                return nil
            })
        #expect(result.allowed && saves == 1)
    }

    @Test func anEditorThatKeepsTypingIsNotOpenedASecondTime() async {
        let rig = Rig()
        rig.note("a")
        rig.note("b")
        await rig.model.openNote("a")
        var free = false
        let reason = Notice(
            kind: .warning, title: "Check what you typed in Quick Sticky", message: "It is in the window.")
        rig.model.claim = { _ in free ? nil : reason }
        await rig.model.openNote("b")
        // The reason Quick Sticky gives is the one told, never a softer one.
        #expect(rig.model.openID == "a" && rig.model.notice == reason)
        free = true
        await rig.model.openNote("b")
        #expect(rig.model.openID == "b")
    }

    @Test func aPageEndingWhileATakeIsInFlightKeepsWhatWasTaken() async {
        let store = FakeStore()
        let page = FakePage()
        let drafts = QuickDraftStore(
            folder: FileManager.default.temporaryDirectory.appending(path: "drafts-\(UUID().uuidString)"))
        let quick = QuickSession(capture: QuickCapture(store: store, drafts: drafts), page: page) { _, _ in
            true
        }
        #expect(await quick.open())
        page.text = "first"
        quick.edited()
        page.holdNextTake = true
        let saving = Task { await quick.save() }
        for _ in 0..<8 { await Task.yield() }
        #expect(page.isHolding)
        // The page dies while the take is out: the typing it never gave is reported.
        #expect(quick.pageStopped())
        page.release()
        _ = await saving.value
        // The next page opens from what is kept, and the session is not left behind.
        #expect(await quick.open())
        #expect(!quick.isBehind)
        #expect(page.text.hasPrefix("first") || page.text.isEmpty)
    }

    @Test func aPageEndingWhileOpeningIsOpenedAgainFromTheDraft() async {
        let store = FakeStore()
        let page = FakePage()
        let drafts = QuickDraftStore(
            folder: FileManager.default.temporaryDirectory.appending(path: "drafts-\(UUID().uuidString)"))
        let quick = QuickSession(capture: QuickCapture(store: store, drafts: drafts), page: page) { _, _ in
            true
        }
        page.holdNextOpen = true
        let opening = Task { await quick.open() }
        for _ in 0..<8 { await Task.yield() }
        #expect(page.isHolding)
        #expect(!quick.pageStopped())
        let stale = quick.session
        page.release()
        _ = await opening.value
        #expect(await quick.open())
        #expect(quick.session != stale && !quick.isBehind)
        #expect(await quick.settle() == .saved)
    }
}

@MainActor struct ModelKnowsNotesTests {
    @Test func aNoteIsKnownWhenOpenOrListedNotWhenGone() async {
        let rig = Rig()
        rig.note("a")
        rig.note("b")
        await rig.model.start()
        await rig.model.openNote("a")
        #expect(rig.model.hasNote("a") && rig.model.hasNote("b") && !rig.model.hasNote("zzz"))
        rig.store.removeOutside("b")
        await rig.model.refresh()
        #expect(!rig.model.hasNote("b"))
    }
}

@MainActor struct QuitWaitingTests {
    private func typing(_ rig: Rig) -> () async -> Notice? {
        {
            rig.page.type("x")
            return nil
        }
    }

    @Test func aWaitingQuitEndsOnceTheMainEditorSavedWithNothingOutstanding() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        let save = typing(rig)
        #expect(await !rig.model.quit(typed: { 0 }, saveQuickSticky: save).allowed)
        // Cancelled, and the person writes and pauses: the note is saved with nothing outstanding.
        await rig.model.save()
        #expect(await !rig.model.quit(typed: { 0 }, saveQuickSticky: save).allowed)
        // An immediate second quit during continuous typing still goes ahead.
        #expect(await rig.model.quit(typed: { 0 }, saveQuickSticky: save).allowed)
    }

    @Test func aWaitingQuitIsNotEndedByTheQuitsOwnSaves() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        let save = typing(rig)
        #expect(await !rig.model.quit(typed: { 0 }, saveQuickSticky: save).allowed)
        #expect(await rig.model.quit(typed: { 0 }, saveQuickSticky: save).allowed)
    }

    @Test func quickStickyIsBroughtForwardOnlyWhenItWasTyping() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        var typed = 0
        let quick = await rig.model.quit(
            typed: { typed },
            saveQuickSticky: {
                typed += 1
                return nil
            })
        #expect(!quick.allowed && quick.held != nil)
        // Its own saved state ends the waiting, even though the main editor was quiet.
        rig.model.quickStickyResolved()
        var again = 0
        let next = await rig.model.quit(
            typed: { again },
            saveQuickSticky: {
                again += 1
                return nil
            })
        #expect(!next.allowed)
    }

    @Test func aRefusedBackLeavesTheHistoryWhereItWas() async {
        let rig = Rig()
        rig.note("a")
        rig.note("b")
        await rig.model.start()
        await rig.model.jumpToNote("a")
        await rig.model.jumpToNote("b")
        #expect(rig.model.openID == "b")
        let reason = Notice(
            kind: .warning, title: "Check what you typed in Quick Sticky", message: "It is in the window.")
        rig.model.claim = { _ in reason }
        await rig.model.goBack()
        #expect(rig.model.openID == "b" && rig.model.notice == reason)
        // Nothing was used up: once Quick Sticky lets go, Back still goes to the note before.
        rig.model.claim = { _ in nil }
        await rig.model.goBack()
        #expect(rig.model.openID == "a")
        await rig.model.goForward()
        #expect(rig.model.openID == "b")
    }
    @Test func aRefusedBackLeavesAPendingSearchAlive() async {
        let rig = Rig()
        rig.note("a", "Garden", body: "tomatoes\n")
        rig.note("b", "Kitchen", body: "pesto\n")
        await rig.model.start()
        await rig.model.openNote("a")
        await rig.model.openNote("b")
        rig.model.search("tomatoes")
        rig.model.claim = { _ in Notice(kind: .warning, title: "Held by Quick Sticky", message: "") }
        await rig.model.goBack()
        await rig.clock.advance(AppConfig.searchPause)
        await rig.model.idle()
        #expect(rig.model.openID == "b")
        #expect(rig.model.notes.map(\.meta.id) == ["a"])
    }

}
