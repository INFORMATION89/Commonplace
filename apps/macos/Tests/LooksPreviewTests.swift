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
