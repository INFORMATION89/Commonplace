import CommonplaceCore
import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

@MainActor struct QuickDraftTests {
    private func setup() -> (FakeStore, QuickDraftStore) {
        let folder = FileManager.default.temporaryDirectory.appending(path: "drafts-\(UUID().uuidString)")
        return (FakeStore(), QuickDraftStore(folder: folder))
    }

    @Test func aCaptureNeverTypedInMakesNothing() throws {
        let (store, drafts) = setup()
        let capture = QuickCapture(store: store, drafts: drafts)
        try capture.type("")
        try capture.save()
        #expect(store.notes.isEmpty && drafts.all().isEmpty)
    }

    @Test func textIsKeptUntilSavedAndRetryReusesTheNote() throws {
        let (store, drafts) = setup()
        let capture = QuickCapture(store: store, drafts: drafts)
        try capture.type("Ask Emi")
        #expect(store.notes.isEmpty && drafts.all().map(\.body) == ["Ask Emi"])
        store.failing = ["save"]
        #expect(throws: (any Error).self) { try capture.save() }
        // After a restart the same text and note come back.
        let restored = QuickCapture(store: store, drafts: drafts, restoring: drafts.all().first)
        try restored.save()
        #expect(store.notes.count == 1 && drafts.all().isEmpty)
        #expect(store.notes.values.first?.text.hasSuffix("---\nAsk Emi") == true)
        try restored.type("")
        try restored.save()
        #expect(store.notes.count == 1)
    }

    @Test func aTitleIsGivenOnceAndALaterRenameElsewhereStays() throws {
        let (store, drafts) = setup()
        let capture = QuickCapture(store: store, drafts: drafts)
        try capture.type("one")
        try capture.set(title: "Mine")
        try capture.save()
        let id = try #require(capture.draft.noteID)
        _ = try store.rename(id, to: "Theirs")
        try capture.type("two")
        try capture.save()
        #expect(store.notes[id]?.meta.title == "Theirs")
        try capture.set(title: "Mine again")
        try capture.save()
        #expect(store.notes[id]?.meta.title == "Mine again")
    }

    @Test func aDraftSetAsideDoesNotBlockANewCapture() {
        var queue = QuickQueue()
        let stuck = QuickDraft(body: "one", noteID: "a")
        #expect(queue.next([stuck], openID: "a")?.key == stuck.key)
        queue.hold(stuck.key)
        #expect(queue.next([stuck], openID: "a") == nil)
        #expect(queue.next([stuck], openID: "b")?.key == stuck.key)
    }

    /// The one gap: a crash after the note was made and before the draft recorded it. Nothing typed is lost; the
    /// first, empty note stays.
    @Test func aCrashWhileMakingTheNoteLeavesAtMostAnEmptyOne() throws {
        let (store, drafts) = setup()
        _ = try store.create(title: nil, folder: "")
        try drafts.keep(QuickDraft(body: "Ask Emi"))
        try QuickCapture(store: store, drafts: drafts, restoring: drafts.all().first).save()
        #expect(store.notes.count == 2)
        #expect(store.notes.values.filter { $0.text.hasSuffix("Ask Emi") }.count == 1)
    }

    @Test func aChangeElsewhereIsNeverOverwritten() throws {
        let (store, drafts) = setup()
        let capture = QuickCapture(store: store, drafts: drafts)
        try capture.type("one")
        try capture.save()
        let id = try #require(capture.draft.noteID)
        store.changeOutside(id, text: "theirs")
        try capture.type("mine")
        try capture.save()
        #expect(store.notes[id]?.text == "theirs" && capture.draft.noteID != id)
        #expect(store.notes.count == 2)
        let copy = try #require(capture.draft.noteID)
        try capture.type("mine again")
        try capture.save()
        #expect(
            store.notes[copy]?.text == "---\nid: \(copy)\n---\nmine again"
                && store.notes[id]?.text == "theirs")
        store.removeOutside(copy)
        try capture.type("mine still")
        #expect(throws: (any Error).self) { try capture.save() }
        try capture.save()
        #expect(store.notes.values.contains { $0.text.hasSuffix("mine still") })
    }
}

@MainActor struct QuickSessionTests {
    private func setup() -> (FakeStore, FakePage, QuickDraftStore) {
        let folder = FileManager.default.temporaryDirectory.appending(path: "drafts-\(UUID().uuidString)")
        return (FakeStore(), FakePage(), QuickDraftStore(folder: folder))
    }

    private func session(
        _ store: FakeStore, _ page: FakePage, _ drafts: QuickDraftStore, restoring: QuickDraft? = nil,
        marks: @escaping (String, String?) -> Void = { _, _ in }
    ) -> QuickSession {
        QuickSession(capture: QuickCapture(store: store, drafts: drafts, restoring: restoring), page: page) {
            marks($0, $1)
            return true
        }
    }

    @Test func nothingTypedMakesNothingAndTextIsMarkedOnce() async {
        let (store, page, drafts) = setup()
        var marks: [String?] = []
        let quick = session(store, page, drafts) { marks.append($1) }
        #expect(await quick.open())
        #expect(await quick.save() == .saved)
        await quick.setTint("wada-hermosa-pink")
        #expect(await quick.save() == .saved)
        #expect(store.notes.isEmpty && marks.isEmpty)
        page.text = "Ask Emi"
        #expect(await quick.save() == .saved)
        page.text = "Ask Emi today"
        #expect(await quick.save() == .saved)
        #expect(store.notes.count == 1 && marks == ["wada-hermosa-pink"])
        // The note's own front matter stays, and the page is given only the body.
        #expect(store.notes.values.first?.text.hasSuffix("---\nAsk Emi today") == true)
        #expect(await quick.open())
        #expect(page.text == "Ask Emi today")
    }

    @Test func aSilentPageOrAFailedSaveKeepsTheDraft() async {
        let (store, page, drafts) = setup()
        let quick = session(store, page, drafts)
        #expect(await quick.open())
        page.text = "one"
        store.failing = ["save"]
        #expect(await quick.save() == .failed(titleTaken: false, kept: true))
        #expect(drafts.all().map(\.body) == ["one"])
        page.answers = false
        store.failing = []
        #expect(await quick.save() == .silent(kept: true))
        #expect(store.notes.count == 1)
    }

    @Test func aTypedTitleNamesTheNoteAndATakenOneIsReported() async throws {
        let (store, page, drafts) = setup()
        _ = try store.create(title: "Taken", folder: "")
        let quick = session(store, page, drafts)
        #expect(await quick.open())
        page.text = "body"
        page.typedTitle = "Taken"
        #expect(await quick.save() == .failed(titleTaken: true, kept: true))
        #expect(drafts.all().count == 1)
        page.typedTitle = "Mine"
        #expect(await quick.save() == .saved)
        #expect(store.notes.values.contains { $0.meta.title == "Mine" && $0.text.hasSuffix("body") })
        #expect(store.notes.count == 2 && drafts.all().isEmpty)
    }

    /// A folder that cannot be made: a plain file is in its place.
    private func blocked() throws -> (QuickDraftStore, URL) {
        let folder = FileManager.default.temporaryDirectory.appending(path: "drafts-\(UUID().uuidString)")
        try Data().write(to: folder)
        return (QuickDraftStore(folder: folder), folder)
    }

    @Test func aDraftThatCannotBeWrittenStillReachesTheLibraryAndIsTriedAgain() async throws {
        let (drafts, folder) = try blocked()
        let (store, page) = (FakeStore(), FakePage())
        let quick = session(store, page, drafts)
        #expect(await quick.open())
        page.text = "one"
        #expect(await !quick.take())
        #expect(!quick.capture.isKept)
        // The same text again is tried again rather than taken as kept.
        #expect(await !quick.take())
        #expect(await quick.save() == .saved)
        #expect(quick.capture.isKept && store.notes.values.first?.text.hasSuffix("one") == true)

        // With the library failing too, the text is in neither place: the window stays and quitting waits.
        page.text = "two"
        store.broken = ["save"]
        let lost = await quick.save()
        #expect(lost == .failed(titleTaken: false, kept: false))
        #expect(lost.closing(warned: false) == .stay && lost.closing(warned: true) == .stay)
        #expect(lost.quitNotice != nil && lost.message?.contains("not saved anywhere yet") == true)
        #expect(lost.handOverMessage?.contains("not saved anywhere yet") == true)
        try FileManager.default.removeItem(at: folder)
        let kept = await quick.save()
        #expect(kept == .failed(titleTaken: false, kept: true))
        #expect(drafts.all().map(\.body) == ["two"])
        #expect(kept.closing(warned: false) == .hide && kept.quitNotice == nil)
    }

    @Test func untakenTypingWithASilentPageStaysOnceThenHidesAndHoldsAQuitOnce() async {
        let (store, page, drafts) = setup()
        let quick = session(store, page, drafts)
        #expect(await quick.open())
        quick.edited()
        page.answers = false
        let outcome = await quick.settle()
        #expect(quick.isBehind && outcome == .silent(kept: true) && outcome.message != nil)
        // Closing, or showing another draft: refused once with the message, then allowed.
        #expect(quick.closing(after: outcome, warned: false) == .stay)
        #expect(quick.closing(after: outcome, warned: true) == .hide)
        let notice = quick.forQuit(outcome).quitNotice
        let rig = Rig()
        await rig.model.start()
        #expect(await !rig.model.prepareToQuit(quickSticky: notice))
        #expect(rig.model.notice == notice && notice != nil)
        #expect(await rig.model.prepareToQuit(quickSticky: notice))
    }

    @Test func typingThatOutlastsAWorkingSaveKeepsTheWindowForAnother() async {
        let (store, page, drafts) = setup()
        let quick = session(store, page, drafts)
        #expect(await quick.open())
        page.text = "one"
        page.afterTake = { quick.edited() }
        let outcome = await quick.settle()
        #expect(outcome == .saved && quick.isBehind)
        #expect(quick.closing(after: outcome, warned: false) == .typing)
        #expect(quick.closing(after: outcome, warned: true) == .typing)
        #expect(quick.forQuit(outcome).quitNotice != nil)
        page.afterTake = nil
        let next = await quick.save()
        #expect(!quick.isBehind && quick.closing(after: next, warned: false) == .end)
    }

    @Test func typingInAPageThatOpenedLateIsSavedAndTheWindowCanClose() async {
        let (store, page, drafts) = setup()
        let quick = session(store, page, drafts)
        page.openLate = true
        #expect(await !quick.open())
        page.text = "late"
        quick.edited()
        let outcome = await quick.settle()
        #expect(outcome == .saved && !quick.isBehind && quick.closing(after: outcome, warned: false) == .end)
        #expect(store.notes.values.first?.text.hasSuffix("late") == true)
    }

    @Test func typingWhileOpenIsStillWaitingIsSaved() async {
        let (store, page, drafts) = setup()
        let quick = session(store, page, drafts)
        page.openLate = true
        page.holdNextOpen = true
        let opening = Task { await quick.open() }
        await waitUntil { page.isHolding }
        quick.edited()
        page.release()
        #expect(await !opening.value)
        page.text = "while waiting"
        #expect(await quick.settle() == .saved && !quick.isBehind)
        #expect(store.notes.values.first?.text.hasSuffix("while waiting") == true)
    }

    @Test func aLatePageWithNoTypingStillCloses() async {
        let (store, page, drafts) = setup()
        let quick = session(store, page, drafts)
        page.openLate = true
        #expect(await !quick.open())
        let outcome = await quick.settle()
        #expect(quick.closing(after: outcome, warned: false) == .end && !page.calls.contains("take"))
        #expect(store.notes.isEmpty)
    }

    @Test func aDeadPageLeavesNothingToTake() async {
        let (store, page, drafts) = setup()
        let quick = session(store, page, drafts)
        #expect(await quick.open())
        quick.edited()
        let old = quick.session
        // The typing the page never gave is reported, so the person is told it may be missing.
        #expect(quick.pageStopped())
        #expect(!quick.isBehind && quick.session != old)
        #expect(await quick.settle() == .saved)
        // Nothing was waiting: nothing to tell.
        #expect(!quick.pageStopped())
    }

    @Test func typingWhileTheMainNoteSavesIsCheckedOnceMore() async {
        let rig = Rig()
        await rig.model.start()
        let notice = QuickSession.Outcome.silent(kept: true).quitNotice
        var typed = 0
        var saves = 0
        // Typed during the quit: the second look finds a problem and holds the quit.
        let held = await rig.model.quit(
            typed: { typed },
            saveQuickSticky: {
                saves += 1
                typed += 1
                return saves == 1 ? nil : notice
            })
        #expect(!held.allowed && held.held == notice && saves == 2)
        // Typing that never stops waits once more with its own message, then cannot hold a quit.
        let next = await rig.model.quit(
            typed: { typed },
            saveQuickSticky: {
                saves += 1
                typed += 1
                return notice
            })
        #expect(!next.allowed && saves == 2 + AppConfig.quitPasses)
        let last = await rig.model.quit(
            typed: { typed },
            saveQuickSticky: {
                saves += 1
                typed += 1
                return notice
            })
        #expect(last.allowed)
    }

    @Test func aResolvedQuickStickyProblemLetsTheNextOneHoldAQuit() async {
        let rig = Rig()
        await rig.model.start()
        let first = QuickSession.Outcome.silent(kept: true).quitNotice
        let second = QuickSession.Outcome.failed(titleTaken: false, kept: false).quitNotice
        #expect(await !rig.model.prepareToQuit(quickSticky: first))
        rig.model.quickStickyResolved()
        #expect(await !rig.model.prepareToQuit(quickSticky: second))
        #expect(rig.model.notice == second)
        #expect(await rig.model.prepareToQuit(quickSticky: second))
        // A quit that finds no problem starts over too.
        #expect(await rig.model.prepareToQuit())
        #expect(await !rig.model.prepareToQuit(quickSticky: first))
    }

    @Test func theEditorAndQuickStickyAreEachToldBeforeAQuitGoesThrough() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.page.type("maybe lost")
        rig.page.answers = false
        let quick = QuickSession.Outcome.silent(kept: true).quitNotice
        #expect(await !rig.model.prepareToQuit(quickSticky: quick))
        #expect(rig.model.notice != quick)
        #expect(await !rig.model.prepareToQuit(quickSticky: quick))
        #expect(rig.model.notice == quick)
        #expect(await rig.model.prepareToQuit(quickSticky: quick))
    }

    @Test func aQuitHeldForQuickStickyDoesNotUseUpTheEditorsWarning() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        let quick = QuickSession.Outcome.silent(kept: true).quitNotice
        #expect(await !rig.model.prepareToQuit(quickSticky: quick))
        rig.page.type("maybe lost")
        rig.page.answers = false
        #expect(await !rig.model.prepareToQuit(quickSticky: quick))
        #expect(rig.model.notice != quick)
        #expect(await rig.model.prepareToQuit(quickSticky: quick))
    }

    @Test func aTakenTitleThenARestartStillMakesOneNote() async throws {
        let (store, page, drafts) = setup()
        _ = try store.create(title: "Taken", folder: "")
        let first = session(store, page, drafts)
        #expect(await first.open())
        page.text = "one"
        page.typedTitle = "Taken"
        #expect(await first.save() == .failed(titleTaken: true, kept: true))
        let again = session(store, FakePage(), drafts, restoring: drafts.all().first)
        try again.capture.type("one two")
        try again.capture.set(title: "Mine")
        try again.capture.save()
        #expect(store.notes.count == 2 && drafts.all().isEmpty)
        #expect(store.notes.values.contains { $0.meta.title == "Mine" && $0.text.hasSuffix("---\none two") })
    }

    @Test func typingDuringTheClosingSaveIsTakenBeforeTheCaptureEnds() async {
        let (store, page, drafts) = setup()
        let quick = session(store, page, drafts)
        #expect(await quick.open())
        page.text = "one"
        page.afterTake = {
            page.afterTake = nil
            page.text = "one two"
            quick.edited()
        }
        #expect(await quick.settle() == .saved)
        #expect(!quick.isBehind && store.notes.values.first?.text.hasSuffix("one two") == true)
    }

    @Test func aRepeatingBoxAdvancesOnceAndARefusedOrStaleAskChangesNothing() async {
        let (store, page, drafts) = setup()
        let quick = session(store, page, drafts)
        #expect(await quick.open())
        let line = "- [ ] Water 📅 2099-01-01 🔁 every week"
        page.text = line
        page.waitingRequest = "1"
        #expect(await quick.complete(revision: 0, line: 0, text: line, request: "1") == .changed)
        let advanced = "- [ ] Water 📅 2099-01-08 🔁 every week"
        #expect(page.text == advanced)
        // The same ask again is stale: the line and the revision have moved on.
        page.waitingRequest = "1"
        #expect(await quick.complete(revision: 0, line: 0, text: line, request: "1") == .refused)
        page.waitingRequest = "1"
        #expect(await quick.complete(revision: 0, line: 0, text: advanced, request: "1") == .refused)
        #expect(page.text == advanced)
        // A repeat the app cannot follow is refused.
        let odd = "- [ ] Water 📅 2099-01-01 🔁 when it rains"
        page.text = odd
        page.waitingRequest = "1"
        #expect(await quick.complete(revision: page.revision, line: 0, text: odd, request: "1") == .refused)
        #expect(page.text == odd)
    }

    @Test func thePaperIsTheChosenOneElseInheritedElseTheDefault() async {
        let rig = Rig()
        rig.store.looks = LooksFile(text: #"{"format":1,"app":{"application":{"palette":"p"}}}"#, hash: "h")
        await rig.model.start()
        let (store, page, drafts) = setup()
        let quick = session(store, page, drafts)
        #expect(await quick.open())
        func show(_ tint: String?) async -> String? {
            let paper = rig.model.stickyPaper(tint: tint, note: nil).css
            quick.show(paper: paper)
            await waitUntil { page.paper == paper }
            return page.paper
        }
        // The scheme's colours are not known yet, so there is nothing to inherit.
        let fallback = await show(nil)
        #expect(fallback == Sticky(tint: nil).css)
        rig.model.setPalettes(["p": [0xa7d4e4]])
        #expect(await show(nil) == "#a7d4e4")
        let chosen = await show("wada-hermosa-pink")
        #expect(chosen != "#a7d4e4" && chosen != fallback)
    }
}
