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
        let result = await rig.model.quit(typed: { 0 }) {
            saves += 1
            if saves == 1 { rig.page.type("late words") }
            return nil
        }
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
        #expect(!first.allowed && first.held?.title == "Still saving what you typed")
        #expect(saves == AppConfig.quitPasses && rig.model.notice == first.held)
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
        let result = await rig.model.quit(typed: { 0 }) {
            saves += 1
            return nil
        }
        #expect(result.allowed && saves == 1)
    }

    @Test func anEditorThatKeepsTypingIsNotOpenedASecondTime() async {
        let rig = Rig()
        rig.note("a")
        rig.note("b")
        await rig.model.openNote("a")
        var free = false
        rig.model.claim = { _ in free }
        await rig.model.openNote("b")
        #expect(rig.model.openID == "a" && rig.model.notice?.title == "Quick Sticky is still saving this note")
        free = true
        await rig.model.openNote("b")
        #expect(rig.model.openID == "b")
    }

    @Test func aPageEndingWhileATakeIsInFlightKeepsWhatWasTaken() async {
        let store = FakeStore()
        let page = FakePage()
        let drafts = QuickDraftStore(
            folder: FileManager.default.temporaryDirectory.appending(path: "drafts-\(UUID().uuidString)"))
        let quick = QuickSession(capture: QuickCapture(store: store, drafts: drafts), page: page) { _, _ in true }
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
        let quick = QuickSession(capture: QuickCapture(store: store, drafts: drafts), page: page) { _, _ in true }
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
