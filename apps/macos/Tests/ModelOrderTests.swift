import CommonplaceCore
import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

// Automated tests of the notes model with a stand-in page and library and a clock
// that only moves when told. No real input, no real files, no waiting.

@MainActor
struct ModelOrderTests {
    @Test func openingANoteWritesNothingAndShowsItsExactText() async {
        let rig = Rig()
        let text = "---\nid: a\n---\nHello\r\nWorld\n"
        rig.store.add("a", title: "A", text: text)
        await rig.model.openNote("a")
        #expect(rig.page.text == text)
        #expect(rig.model.openID == "a")
        #expect(rig.store.saves.isEmpty)
        #expect(rig.model.state == .saved)
    }

    @Test func typingSavesAfterThePauseNotBefore() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.page.type("x")
        #expect(rig.model.state == .saving)
        #expect(rig.store.saves.isEmpty)
        await rig.clock.advance(AppConfig.autosavePause - .milliseconds(1))
        await rig.model.idle()
        #expect(rig.store.saves.isEmpty)
        await rig.autosave()
        #expect(rig.store.saves.count == 1)
        #expect(rig.store.notes["a"]?.text.hasSuffix("Body\nx") == true)
        #expect(rig.model.state == .saved)
    }

    @Test func keepingTypingStillSavesAtTheLongestWait() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        // Typing every half pause never lets the pause run out.
        var waited = Duration.zero
        while waited < AppConfig.autosaveLongest {
            rig.page.type("x")
            await rig.clock.advance(AppConfig.autosavePause / 2)
            waited += AppConfig.autosavePause / 2
        }
        await rig.model.idle()
        #expect(!rig.store.saves.isEmpty)
    }

    @Test func textIdenticalToTheFileIsNotWritten() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.page.type("x")
        rig.page.text.removeLast()
        rig.page.revision += 1
        rig.model.pageChanged(session: rig.page.session!, revision: rig.page.revision)
        await rig.autosave()
        #expect(rig.store.saves.isEmpty)
        #expect(rig.model.state == .saved)
    }

    @Test func typingWhileASaveRunsKeepsTheNoteUnsavedAndSavesAgain() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.page.type("one")
        rig.store.duringSave = { [page = rig.page] in
            page.type(" two")
        }
        await rig.model.save()
        rig.store.duringSave = nil
        // The first save wrote what was taken, not what came after.
        #expect(rig.store.saves.first?.text.hasSuffix("Body\none") == true)
        #expect(rig.model.hasUnsavedChanges)
        #expect(rig.model.state == .saving)
        await rig.autosave()
        #expect(rig.store.notes["a"]?.text.hasSuffix("Body\none two") == true)
        #expect(!rig.model.hasUnsavedChanges)
    }

    @Test func aMessageFromAnOldSessionChangesNothing() async {
        let rig = Rig()
        rig.note("a")
        rig.note("b")
        await rig.model.openNote("a")
        let old = rig.page.session!
        await rig.model.openNote("b")
        rig.model.pageChanged(session: old, revision: 5)
        rig.model.pageLooksChanged(session: old)
        rig.model.pageTitled(session: old)
        await rig.model.idle()
        #expect(!rig.model.hasUnsavedChanges)
        #expect(rig.store.notes["b"]?.meta.title == "Note b")
        #expect(rig.store.notes["a"]?.meta.title == "Note a")
        #expect(rig.clock.sleeping == 0)
    }

    @Test func aRepeatedOrEarlierRevisionIsIgnored() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.page.type("x")
        rig.page.type("y")
        let session = rig.page.session!
        rig.model.pageChanged(session: session, revision: 1)
        rig.model.pageChanged(session: session, revision: 2)
        await rig.autosave()
        #expect(rig.store.saves.count == 1)
    }

    @Test func leavingANoteSavesItFirst() async {
        let rig = Rig()
        rig.note("a")
        rig.note("b")
        await rig.model.openNote("a")
        rig.page.type("kept")
        await rig.model.openNote("b")
        #expect(rig.store.notes["a"]?.text.hasSuffix("kept") == true)
        #expect(rig.model.openID == "b")
        #expect(rig.page.calls.firstIndex(of: "saved 1")! < rig.page.calls.lastIndex(of: "open b")!)
    }

    @Test func switchingRapidlyAThenBThenCThenAEndsOnAAndLosesNothing() async {
        let rig = Rig()
        for id in ["a", "b", "c"] { rig.note(id) }
        await rig.model.openNote("a")
        rig.page.type("-a")
        // The open of B is under way when C and then A are asked for: C is replaced by A while it waits.
        rig.page.holdNextOpen = true
        let first = Task { await rig.model.openNote("b") }
        while rig.page.held == nil { await Task.yield() }
        let second = Task { await rig.model.openNote("c") }
        let third = Task { await rig.model.openNote("a") }
        for _ in 0..<10 { await Task.yield() }
        rig.page.release()
        _ = await (first.value, second.value, third.value)
        #expect(rig.model.openID == "a")
        #expect(rig.page.openRequests.map(\.id) == ["a", "b", "a"])
        // What was typed in A was saved when A was left, and is there when A comes back.
        #expect(rig.store.notes["a"]?.text.hasSuffix("-a") == true)
        #expect(rig.page.text.hasSuffix("-a"))
    }

    @Test func textTypedInOneNoteNeverLandsInAnother() async {
        let rig = Rig()
        for id in ["a", "b", "c"] { rig.note(id) }
        for id in ["a", "b", "c", "a", "c", "b"] {
            await rig.model.openNote(id)
            rig.page.type("[\(id)]")
        }
        await rig.model.save()
        for id in ["a", "b", "c"] {
            let text = rig.store.notes[id]!.text
            for other in ["a", "b", "c"] where other != id { #expect(!text.contains("[\(other)]")) }
            #expect(text.contains("[\(id)]"))
        }
    }

    @Test func renameThenSwitchAtOnceKeepsBoth() async {
        let rig = Rig()
        rig.note("a", "Old")
        rig.note("b")
        await rig.model.openNote("a")
        rig.page.type("typed")
        rig.page.typedTitle = "New"
        await rig.model.openNote("b")
        #expect(rig.store.notes["a"]?.meta.title == "New")
        #expect(rig.store.notes["a"]?.text.hasSuffix("typed") == true)
        #expect(rig.model.openID == "b")
    }

    @Test func aTitleFromThePageRenamesThroughTheQueue() async {
        let rig = Rig()
        rig.note("a", "Old")
        await rig.model.start()
        await rig.model.openNote("a")
        rig.page.typedTitle = "Brand new"
        rig.model.pageTitled(session: rig.page.session!)
        await rig.model.idle()
        #expect(rig.store.notes["a"]?.meta.title == "Brand new")
        #expect(rig.page.title == "Brand new")
        #expect(rig.model.notes.first?.meta.title == "Brand new")
    }

    @Test func aRenameThatFailsKeepsTheTypedTitleAndTheNoteOpen() async {
        let rig = Rig()
        rig.note("a", "Old")
        rig.note("b", "Taken")
        await rig.model.openNote("a")
        rig.page.typedTitle = "Taken"
        #expect(await rig.model.save() == .failed)
        #expect(rig.page.typedTitle == "Taken")
        #expect(rig.model.notice?.kind == .error)
        await rig.model.openNote("b")
        #expect(rig.model.openID == "a")
    }

    @Test func deletingActsAtOnceAndUndoBringsBackTheTypedText() async {
        let rig = Rig()
        rig.note("a", "Doomed")
        await rig.model.openNote("a")
        rig.page.type("unsaved words")
        await rig.model.deleteOpenNote()
        #expect(rig.store.notes["a"] == nil)
        #expect(rig.model.openID == nil)
        #expect(rig.model.notes.isEmpty)
        guard case .delete? = rig.model.notice?.undo else {
            Issue.record("no Undo offered")
            return
        }
        await rig.model.undoDelete()
        #expect(rig.model.openID == "a")
        #expect(rig.page.text.hasSuffix("unsaved words"))
        #expect(rig.store.notes["a"]?.text.hasSuffix("unsaved words") == true)
        #expect(rig.model.notice?.undo == nil)
    }

    @Test func theUndoMessageStaysWhileThePointerIsOverItAndGoesAfterIt() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        await rig.model.deleteOpenNote()
        rig.model.holdNotice(true)
        await rig.clock.advance(AppConfig.undoMessage * 3)
        #expect(rig.model.notice?.undo != nil)
        // Leaving starts the full time again, not what was left of it.
        rig.model.holdNotice(false)
        await rig.clock.advance(AppConfig.undoMessage - .seconds(1))
        #expect(rig.model.notice?.undo != nil)
        await rig.clock.advance(.seconds(1))
        #expect(rig.model.notice == nil)
    }

    @Test func oneMessageAtATimeTheNewestReplacesAndEachKindHasItsOwnTime() async {
        let rig = Rig()
        let messages = rig.model.messages
        messages.show(Notice(kind: .error, title: "A problem", message: ""))
        await rig.clock.advance(AppConfig.briefMessage)
        #expect(messages.current?.title == "A problem")
        // A newer message replaces it, and its time starts from then.
        messages.show(Notice(kind: .info, title: "Brief", message: ""))
        #expect(messages.current?.title == "Brief")
        await rig.clock.advance(AppConfig.briefMessage - .milliseconds(1))
        #expect(messages.current != nil)
        await rig.clock.advance(.milliseconds(1))
        #expect(messages.current == nil)
        // The replaced message's own timer does not take the newer one away.
        messages.show(Notice(kind: .warning, title: "Again", message: ""))
        await rig.clock.advance(AppConfig.problemMessage)
        #expect(messages.current == nil)
    }

    @Test func theUndoMessageGoesAwayByItself() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        await rig.model.deleteOpenNote()
        #expect(rig.model.notice?.undo != nil)
        await rig.clock.advance(AppConfig.undoMessage)
        #expect(rig.model.notice == nil)
    }

    @Test func aNewNoteTakesTheTitleAndSavesWhatWasOpen() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.page.type("before")
        await rig.model.newNote()
        #expect(rig.store.notes["a"]?.text.hasSuffix("before") == true)
        #expect(rig.model.openID == "new-1")
        #expect(rig.page.titleFocuses == 1)
        #expect(rig.model.notes.count == 2)
    }

    @Test func undoNeverCrossesNotesBecauseEachOpenIsANewSession() async {
        let rig = Rig()
        rig.note("a")
        rig.note("b")
        await rig.model.openNote("a")
        let first = rig.page.session
        await rig.model.openNote("b")
        #expect(rig.page.session != first)
        #expect(rig.page.openRequests.map(\.session).count == Set(rig.page.openRequests.map(\.session)).count)
    }

    @Test func theIdLineTheCoreAddsIsHandedBackToThePage() async {
        let rig = Rig()
        rig.store.addsIdLine = true
        rig.store.add("a", title: "A", text: "Plain\n", hasId: false)
        await rig.model.openNote("a")
        rig.page.type("x")
        await rig.model.save()
        #expect(rig.store.notes["a"]?.text == "---\nid: a\n---\nPlain\nx")
        #expect(rig.page.savedTexts.last! == "---\nid: a\n---\nPlain\nx")
        // Typed nothing more: the page is clean.
        #expect(!rig.model.hasUnsavedChanges)
    }

    @Test func noTextIsSentBackWhenTheCoreChangedNothing() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.page.type("x")
        await rig.model.save()
        #expect(rig.page.savedTexts == [nil])
    }

    @Test func aLooksChangeAloneIsSavedWithoutRewritingTheNote() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.page.looks = "{\"format\":1}"
        rig.model.pageLooksChanged(session: rig.page.session!)
        await rig.autosave()
        #expect(rig.store.looks.text == "{\"format\":1}")
        #expect(rig.store.saves.isEmpty)
    }

    @Test func theLastNoteAndPlaceComeBackAtLaunch() async {
        let rig = Rig()
        rig.note("a")
        rig.note("b")
        await rig.model.openNote("b")
        rig.page.place = Place(head: 42, top: .init(from: 10, offset: 5))
        rig.page.type("x")
        await rig.model.save()
        let again = Rig()
        again.store.notes = rig.store.notes
        again.places.value = rig.places.value
        await again.model.start()
        #expect(again.model.openID == "b")
        #expect(again.page.openRequests.last?.place == Place(head: 42, top: .init(from: 10, offset: 5)))
    }

    @Test func aNoteThatIsGoneIsNotReopenedAtLaunch() async {
        let rig = Rig()
        rig.note("a")
        rig.places.value = LastPlace(id: "missing", place: nil)
        await rig.model.start()
        #expect(rig.model.openID == nil)
        #expect(rig.model.notes.count == 1)
    }

    @Test func attachmentsAreKeptThroughTheQueueAndAnswered() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.model.pageAttach(
            AttachRequest(session: rig.page.session!, request: 7, name: "pic.png", data: Data([1, 2, 3])))
        await rig.model.idle()
        #expect(rig.store.attachments["pic.png"] == Data([1, 2, 3]))
        #expect(rig.page.attachedReplies.first?.request == 7)
        #expect(rig.page.attachedReplies.first?.link == "attachments/pic.png")
    }

    @Test func anAttachmentForAnOldSessionIsNeverKept() async {
        let rig = Rig()
        rig.note("a")
        rig.note("b")
        await rig.model.openNote("a")
        let old = rig.page.session!
        await rig.model.openNote("b")
        rig.model.pageAttach(AttachRequest(session: old, request: 1, name: "late.png", data: Data([9])))
        await rig.model.idle()
        #expect(rig.store.attachments.isEmpty)
    }

    @Test func aFailedAttachmentSaysWhyAndInsertsNoLink() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.openNote("a")
        rig.store.failing = ["addAttachment"]
        rig.model.pageAttach(
            AttachRequest(session: rig.page.session!, request: 2, name: "bad.png", data: Data([1])))
        await rig.model.idle()
        #expect(rig.page.attachedReplies.first?.link == nil)
        #expect(rig.page.attachedReplies.first?.message?.isEmpty == false)
    }
}
