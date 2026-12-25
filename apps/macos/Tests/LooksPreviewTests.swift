import CommonplaceCore
import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

// The end of a looks preview against whatever else is asked for meanwhile.

@MainActor
struct LooksPreviewTests {
    /// Lets queued work run up to where it has to wait.
    private func settle() async { for _ in 0..<80 { await Task.yield() } }

    /// The page hands a look over and autosave takes it.
    private func look(_ rig: Rig, _ text: String) async {
        rig.page.looks = text
        rig.model.pageLooksChanged(session: rig.page.session!)
        await rig.model.save()
    }

    /// A preview over note "a", with notes "b" and "c" beside it.
    private func previewing() async -> (Rig, Preview) {
        let rig = Rig()
        rig.note("a")
        rig.note("b")
        rig.note("c")
        await rig.model.openNote("a")
        let preview = Preview(rig)
        await preview.held.value
        await look(rig, "preview")
        return (rig, preview)
    }

    /// Ends the preview, with the page's final look arriving only when the returned closure is called.
    private func end(_ preview: Preview, with final: String = "final") -> () -> Void {
        let (stream, arrive) = AsyncStream<Void>.makeStream()
        let rig = preview.rig
        preview.end {
            for await _ in stream {}
            rig.page.looks = final
            if let session = rig.page.session { rig.model.pageLooksChanged(session: session) }
        }
        return { arrive.finish() }
    }

    // MARK: Requests keep their target and their order

    @Test(arguments: ["show", "jump"])
    func aDeleteActsOnTheNoteOpenWhenAsked(_ next: String) async {
        let (rig, preview) = await previewing()
        let arrive = end(preview)
        let delete = Task { await rig.model.deleteOpenNote() }
        await settle()
        let opening = Task {
            if next == "show" { await rig.model.revealNote("b") } else { await rig.model.jumpToNote("b") }
        }
        await settle()
        arrive()
        await delete.value
        await opening.value
        #expect(rig.store.notes["a"] == nil)
        #expect(rig.store.notes["b"] != nil)
        #expect(rig.model.openID == "b")
    }

    @Test(arguments: [false, true])
    func theLastRequestWaitingOnAPreviewWins(_ makesANote: Bool) async {
        let (rig, preview) = await previewing()
        let arrive = end(preview)
        let first = Task { await rig.model.openNote("b") }
        await settle()
        let second = Task {
            if makesANote { await rig.model.newNote() } else { await rig.model.openNote("c") }
        }
        await settle()
        arrive()
        await first.value
        await second.value
        #expect(rig.model.openID != "b")
        #expect(rig.model.openID != "a")
        if !makesANote { #expect(rig.model.openID == "c") }
        #expect(rig.store.looks.text == "final")
    }

    @Test func undoBringsBackWhatWasOfferedWhenItWasAsked() async {
        let rig = Rig()
        rig.note("a")
        rig.note("b")
        rig.note("c")
        await rig.model.openNote("b")
        await rig.model.deleteOpenNote()
        await rig.model.openNote("a")
        let preview = Preview(rig)
        await preview.held.value
        let arrive = end(preview)
        let undo = Task { await rig.model.undoDelete() }
        await settle()
        let delete = Task { await rig.model.deleteNotes(["c"]) }
        await settle()
        arrive()
        await undo.value
        await delete.value
        #expect(rig.store.notes["b"] != nil)
        #expect(rig.store.notes["c"] == nil)
    }

    @Test(arguments: ["show", "delete", "refresh", "restart"])
    func aChoiceStillArrivingIsNotLost(_ request: String) async {
        let (rig, preview) = await previewing()
        let arrive = end(preview)
        if request == "refresh" { rig.store.notes["a"]?.text += "changed outside\n" }
        let asked = Task {
            switch request {
            case "show": await rig.model.revealNote("b")
            case "delete": await rig.model.deleteNotes(["a", "b"])
            case "refresh": await rig.model.refresh()
            default: await rig.model.pageStopped()
            }
        }
        await settle()
        arrive()
        await asked.value
        await rig.model.idle()
        #expect(rig.store.looks.text == "final")
    }

    // MARK: A preview that ends before or after its hold

    @Test func aHoldSlowerThanThePageIsAllowedLeavesNothingHeld() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.page.holdNextTake = true
        let preview = Preview(rig)
        await settle()
        preview.end()
        await Preview.expire(rig)
        rig.page.release()
        await rig.model.idle()
        await look(rig, "later")
        #expect(rig.store.looks.text == "later")
    }

    @Test func aPreviewEndedAtOnceLeavesNothingHeld() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        let preview = Preview(rig)
        let held = preview.held
        preview.end { await held.value }
        await settle()
        await Preview.expire(rig)
        await rig.model.idle()
        await look(rig, "later")
        #expect(rig.store.looks.text == "later")
    }

    @Test func onlyTheCurrentPreviewCanBeEnded() async {
        let (rig, old) = await previewing()
        let new = Preview(rig)
        await new.held.value
        old.end()
        await rig.model.idle()
        await look(rig, "still a preview")
        #expect(rig.store.looks.text != "still a preview")
        rig.page.looks = "final"
        new.end()
        await rig.model.save()
        #expect(rig.store.looks.text == "final")
    }

    // MARK: A page that does not confirm the end

    @Test func aCollectedChoiceWaitsForALateConfirmation() async {
        let (rig, preview) = await previewing()
        await look(rig, "choice")
        let (stream, confirm) = AsyncStream<Void>.makeStream()
        preview.end { for await _ in stream {} }
        await settle()
        await Preview.expire(rig)
        await rig.model.idle()
        #expect(rig.model.notice?.title == "Your last look may not be saved")
        #expect(rig.store.savedLooks.isEmpty)
        confirm.finish()
        await settle()
        await rig.model.save()
        #expect(rig.store.looks.text == "choice")
    }

    @Test func nothingIsWrittenWhileThePageMayStillShowThePreview() async {
        let (rig, preview) = await previewing()
        let (stream, confirm) = AsyncStream<Void>.makeStream()
        preview.end { for await _ in stream {} }
        await settle()
        await Preview.expire(rig)
        await rig.model.idle()
        await look(rig, "preview and more")
        #expect(rig.store.savedLooks.isEmpty)
        // Quitting says so once and goes ahead when asked again.
        #expect(await rig.model.prepareToQuit() == false)
        #expect(rig.model.notice?.title == "Your looks were not saved")
        #expect(await rig.model.prepareToQuit())
        // A note given to the page afresh shows the file's looks, so later choices are written again.
        await rig.model.openNote("b")
        await look(rig, "chosen later")
        #expect(rig.store.savedLooks == ["chosen later"])
        confirm.finish()
    }

    // MARK: Failures around a preview

    @Test func aCollectedChoiceSurvivesARefusedOpen() async {
        let (rig, preview) = await previewing()
        rig.page.looks = "choice"
        rig.model.pageLooksChanged(session: rig.page.session!)
        // Typing lands after the leaving save, so the page refuses the open, and the next save fails.
        rig.page.afterTake = {
            rig.page.afterTake = nil
            rig.page.typeQuietly("x")
            rig.store.broken = ["save"]
        }
        await rig.model.openNote("b")
        #expect(rig.model.openID == "a")
        rig.store.broken = []
        preview.end()
        await rig.model.save()
        #expect(rig.store.looks.text == "choice")
    }

    @Test func quittingSaysWhenNeitherTextNorLooksWereSaved() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.store.broken = ["save"]
        rig.page.looks = "chosen"
        rig.page.type("text")
        rig.model.pageLooksChanged(session: rig.page.session!)
        #expect(await rig.model.prepareToQuit() == false)
        #expect(rig.model.notice?.message.contains("neither is the text") == true)
    }
}

// A preview whose end was never confirmed, followed by another one.

@MainActor
struct LatePreviewTests {
    private func settle() async { for _ in 0..<80 { await Task.yield() } }

    private func look(_ rig: Rig, _ text: String) async {
        rig.page.looks = text
        rig.model.pageLooksChanged(session: rig.page.session!)
        await rig.model.save()
    }

    /// Ends a preview the page does not confirm. The returned closure confirms it late.
    private func silent(_ preview: Preview) -> () async -> Void {
        let (stream, confirm) = AsyncStream<Void>.makeStream()
        preview.end { for await _ in stream {} }
        return {
            confirm.finish()
            for _ in 0..<80 { await Task.yield() }
        }
    }

    /// Note "a" with a first preview that timed out, and note "b" beside it.
    private func timedOut() async -> (Rig, () async -> Void) {
        let rig = Rig()
        rig.note("a")
        rig.note("b")
        await rig.model.openNote("a")
        let first = Preview(rig)
        await first.held.value
        await look(rig, "first preview")
        let confirm = silent(first)
        await settle()
        await Preview.expire(rig)
        await rig.model.idle()
        return (rig, confirm)
    }

    private func second(_ rig: Rig) async -> Preview {
        let preview = Preview(rig)
        await preview.held.value
        await look(rig, "second preview")
        return preview
    }

    @Test func aLateAnswerLeavesANewerPreviewHeld() async {
        let (rig, confirm) = await timedOut()
        let newer = await second(rig)
        await confirm()
        await look(rig, "second preview, moved")
        #expect(rig.store.savedLooks.isEmpty)
        rig.page.looks = "final"
        newer.end()
        await rig.model.save()
        #expect(rig.store.looks.text == "final")
    }

    @Test(arguments: ["switch", "quit"])
    func aLateAnswerDoesNotSaveAPreviewThatAlsoTimedOut(_ then: String) async {
        let (rig, confirm) = await timedOut()
        let newer = await second(rig)
        let confirmNewer = silent(newer)
        await settle()
        await Preview.expire(rig)
        await rig.model.idle()
        await confirm()
        await look(rig, "second preview, still shown")
        #expect(rig.store.savedLooks.isEmpty)
        if then == "switch" {
            await rig.model.openNote("b")
            #expect(rig.model.notice?.title.contains("not saved") == true)
        } else {
            #expect(await rig.model.prepareToQuit() == false)
            #expect(rig.model.notice?.title == "Your looks were not saved")
            #expect(await rig.model.prepareToQuit())
        }
        #expect(rig.store.savedLooks.isEmpty)
        _ = confirmNewer
    }

    @Test func aLateAnswerWhileTheNewerEndWaitsDoesNotFinishIt() async {
        let (rig, confirm) = await timedOut()
        let newer = await second(rig)
        let confirmNewer = silent(newer)
        await settle()
        await confirm()
        #expect(rig.store.savedLooks.isEmpty)
        rig.page.looks = "final"
        await confirmNewer()
        await rig.model.idle()
        await rig.model.save()
        #expect(rig.store.savedLooks == ["final"])
    }

    @Test func quitAskedWhileTheNewerEndWaitsSavesNoPreview() async {
        let (rig, confirm) = await timedOut()
        let newer = await second(rig)
        let confirmNewer = silent(newer)
        let quit = Task { await rig.model.prepareToQuit() }
        await settle()
        await confirm()
        await Preview.expire(rig)
        #expect(await quit.value == false)
        #expect(rig.store.savedLooks.isEmpty)
        _ = confirmNewer
    }

    @Test func aLateAnswerDoesNotTouchAPreviewOnAnotherNote() async {
        let (rig, confirm) = await timedOut()
        await rig.model.openNote("b")
        let newer = await second(rig)
        await confirm()
        await look(rig, "second preview, moved")
        #expect(rig.store.savedLooks.isEmpty)
        _ = silent(newer)
    }

    @Test func theTimeToAnswerStartsWhenTheQueueReachesTheEnding() async {
        let rig = Rig()
        rig.note("a")
        rig.note("b")
        await rig.model.openNote("a")
        rig.page.type("typing")
        rig.page.holdNextTake = true
        let save = Task { await rig.model.save() }
        await settle()
        let preview = Preview(rig)
        preview.end {
            await preview.held.value
            rig.page.looks = "chosen"
            rig.model.pageLooksChanged(session: rig.page.session!)
        }
        await settle()
        await Preview.expire(rig)
        await settle()
        rig.page.release()
        _ = await save.value
        await rig.model.openNote("b")
        #expect(rig.store.looks.text == "chosen")
    }

    @Test func aLateAnswerQueuedBeforeTheNewerEndWritesNothing() async {
        let (rig, confirm) = await timedOut()
        let newer = await second(rig)
        rig.page.type("typing")
        rig.page.holdNextTake = true
        let save = Task { await rig.model.save() }
        await settle()
        await confirm()
        let confirmNewer = silent(newer)
        await settle()
        rig.page.release()
        _ = await save.value
        await settle()
        #expect(rig.store.savedLooks.isEmpty)
        await Preview.expire(rig)
        await rig.model.idle()
        #expect(rig.store.savedLooks.isEmpty)
        _ = confirmNewer
    }

    @Test func aLateAnswerThatSavesTheLookTakesTheWarningDown() async {
        let (rig, confirm) = await timedOut()
        #expect(rig.model.notice?.title == "Your last look may not be saved")
        await confirm()
        await rig.model.idle()
        #expect(rig.store.savedLooks == ["first preview"])
        #expect(rig.model.notice == nil)
    }

    @Test func endingsWaitingInLineShareTheTimeThePageHas() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        var confirms: [() async -> Void] = []
        for _ in 0..<3 {
            let preview = Preview(rig)
            confirms.append(silent(preview))
        }
        var allowed: Bool?
        let quit = Task { allowed = await rig.model.prepareToQuit() }
        await settle()
        await Preview.expire(rig)
        await settle()
        #expect(allowed != nil)
        // An old build waits for each in turn: let it finish.
        while allowed == nil {
            await Preview.expire(rig)
            await settle()
        }
        await quit.value
        _ = confirms
    }

    // MARK: The person is told what was dropped

    @Test(arguments: ["switch", "restart", "delete", "refresh"])
    func aDroppedLookIsSaidOnce(_ route: String) async {
        let (rig, confirm) = await timedOut()
        switch route {
        case "switch": await rig.model.openNote("b")
        case "restart": await rig.model.pageStopped()
        case "delete": await rig.model.deleteOpenNote()
        default:
            rig.store.notes["a"] = nil
            await rig.model.refresh()
        }
        await rig.model.idle()
        let shown = rig.model.notice
        let said = (shown?.title ?? "") + " " + (shown?.message ?? "")
        #expect(said.contains("not saved"))
        // A warning says why, too.
        #expect(shown?.message.isEmpty == false)
        if route == "delete" { #expect(shown?.undo != nil) }
        rig.model.dismissNotice()
        await rig.model.openNote("b")
        await rig.model.pageStopped()
        #expect(rig.model.notice?.message.contains("look") != true)
        await confirm()
    }
}

// Which font list's preview is current. No window is needed.

struct FontPreviewsTests {
    private let body = FontPreviews.Target(scope: "document", role: "body", session: "one")

    @Test func aListOnTheSameRowAndNoteCarriesThePreviewOn() {
        var previews = FontPreviews()
        let first = previews.begin(body, font: "original", own: true).preview
        let sent1 = previews.change(first.id)
        #expect(sent1)
        let second = previews.begin(body, font: "previewed", own: false)
        #expect(second.replaced == nil)
        #expect(second.preview.font == "original")
        #expect(second.preview.own && second.preview.changed)
        // The older list can no longer send or end anything.
        let sent2 = previews.change(first.id)
        #expect(!sent2)
        let ended3 = previews.end(first.id)
        #expect(!ended3)
        let ended4 = previews.end(second.preview.id)
        #expect(ended4)
    }

    @Test(arguments: [
        ("application", "body", "one"), ("document", "heading", "one"), ("document", "body", "two"),
    ])
    func aListSomewhereElsePutsTheOlderOneBack(_ scope: String, _ role: String, _ session: String) {
        var previews = FontPreviews()
        let first = previews.begin(body, font: "original", own: true).preview
        _ = previews.change(first.id)
        let second = previews.begin(
            .init(scope: scope, role: role, session: session), font: "theirs", own: false)
        #expect(second.replaced?.id == first.id)
        #expect(second.replaced?.font == "original" && second.replaced?.changed == true)
        #expect(second.preview.font == "theirs" && !second.preview.own && !second.preview.changed)
    }

    @Test(arguments: ["body", "heading"])
    func aListTakingOverDropsWhatTheOlderOneStillHadWaiting(_ role: String) {
        var previews = FontPreviews()
        let first = previews.begin(body, font: "original", own: true).preview
        previews.pending["\(first.id)/document/body/family"] = ["value": "hovered"]
        _ = previews.begin(.init(scope: "document", role: role, session: "one"), font: "theirs", own: false)
        #expect(previews.pending.isEmpty)
    }

    @Test func aPreviewNeedsNoLibrary() {
        var previews = FontPreviews()
        let preview = previews.begin(
            .init(scope: "document", role: "body", session: nil), font: "f", own: false
        ).preview
        let sent5 = previews.change(preview.id)
        #expect(sent5)
        let ended6 = previews.end(preview.id)
        #expect(ended6)
        let sent7 = previews.change(nil)
        #expect(!sent7)
        let ended8 = previews.end(preview.id)
        #expect(!ended8)
    }
}
