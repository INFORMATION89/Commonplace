import CommonplaceCore
import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

// Note mentions: the target has its id before the page is told to insert, nothing else is written, and an id from a note
// is only ever compared with the notes there are.

@MainActor struct MentionTests {
    private let here = "0192f8a0-0000-7000-8000-000000000001"
    private let target = "0192f8a0-0000-7000-8000-000000000002"

    /// A note open in the editor, and another with or without its id line.
    private func rig(targetHasId: Bool = false) async -> Rig {
        let rig = Rig()
        rig.note(here, "Journal")
        if targetHasId {
            rig.note(target, "Trip")
        } else {
            rig.store.add(target, title: "Trip", text: "Plain\n", hasId: false)
        }
        await rig.model.start()
        await rig.model.openNote(here)
        return rig
    }

    private func choose(_ rig: Rig, session: String? = nil, id: String? = nil) async {
        await rig.model.answerMention(
            .mention(session: session ?? rig.page.session!, request: 3, id: id ?? target))
    }

    @Test func theListLeavesOutTheOpenNoteAndSaysWhereEachNoteIs() async {
        let rig = await rig()
        await rig.model.answerMention(.find(session: rig.page.session!, request: 1, query: ""))
        #expect(rig.page.foundReplies.last == [MentionHit(id: target, title: "Trip", place: "Loose Notes")])
        await rig.model.answerMention(.find(session: rig.page.session!, request: 2, query: "zz"))
        #expect(rig.page.foundReplies.last == [])
        #expect(rig.store.idsWritten.isEmpty && rig.store.saves.isEmpty)
    }

    @Test func theTargetGetsItsIdLineBeforeTheMention() async {
        let rig = await rig()
        await choose(rig)
        #expect(rig.store.notes[target]?.text == "---\nid: \(target)\n---\nPlain\n")
        #expect(rig.page.mentionedReplies.map(\.id) == [target])
        #expect(rig.store.saves.isEmpty)
    }

    @Test func choosingANoteGoesAheadOfAnAutomaticSync() async {
        let rig = await rig()
        var asked = 0
        rig.model.goFirst = { asked += 1 }
        await rig.model.answerMention(.find(session: rig.page.session!, request: 1, query: ""))
        #expect(asked == 0)
        await choose(rig)
        #expect(asked == 1)
    }

    @Test func aTargetThatHasItsIdIsNotWritten() async {
        let rig = await rig(targetHasId: true)
        await choose(rig)
        #expect(rig.store.idsWritten.isEmpty && rig.page.mentionedReplies.count == 1)
    }

    @Test func nothingIsInsertedWhenTheIdCannotBeWritten() async {
        let rig = await rig()
        rig.store.changeOutsideOnNextEnsure = "Theirs\n"
        await choose(rig)
        #expect(rig.page.mentionedReplies.isEmpty)
        #expect(rig.store.notes[target]?.text == "Theirs\n")
        #expect(rig.model.notice?.title == "The note was not mentioned")
    }

    @Test func writesHeldBeforeTheChoiceWriteAndInsertNothing() async {
        let rig = await rig()
        rig.store.gate.hold()
        await choose(rig)
        #expect(rig.page.mentionedReplies.isEmpty && rig.store.idsWritten.isEmpty)
        #expect(rig.model.notice?.title == NotesModel.busyTitle)
    }

    @Test func writesHeldBetweenTheChoiceAndTheIdWriteInsertNothing() async {
        let rig = await rig()
        rig.store.beforeEnsure = { rig.store.gate.hold() }
        await choose(rig)
        #expect(rig.page.mentionedReplies.isEmpty && rig.store.idsWritten.isEmpty)
        #expect(rig.store.notes[target]?.text == "Plain\n")
        #expect(rig.model.notice == NotesModel.busyNotice())
    }

    @Test func aMentionThatArrivesWhileHeldSavesLikeAnyTyping() async {
        let rig = await rig()
        rig.page.duringMention = { rig.store.gate.hold() }
        await choose(rig)
        #expect(rig.page.mentionedReplies.map(\.id) == [target])
        // The page puts it in and reports it, as it does any edit.
        rig.page.type("[Trip](commonplace:note/\(target))")
        await rig.autosave()
        #expect(rig.store.saves.isEmpty)
        await rig.model.releaseWrites()
        #expect(rig.store.saves.last?.text.contains("](commonplace:note/\(target))") == true)
    }

    /// The real core: a conflict copy that carries its note's `id:` line.
    @Test func aConflictCopyNeitherTakesAMentionNorStandsInForItsNote() async throws {
        let folder = try Folder()
        defer { folder.remove() }
        let store = try NoteStore(paths: folder.paths)
        let page = FakePage()
        let model = NotesModel(
            store: store, page: page, places: MemoryPlaces(),
            sleep: { _ in try await Task.sleep(for: .seconds(3600)) })
        page.model = model
        let text = "---\nid: \(target)\n---\nbody\n"
        let copy = "Trip (conflict 2026-12-26 101500)"
        for (name, text) in [("Journal", "---\nid: \(here)\n---\n"), ("Trip", text), (copy, text)] {
            try Data(text.utf8).write(to: folder.file(name + ".md"))
        }
        // As before a first sync: edits go on, and so does the id write.
        store.holds = { _, _, _ in "Waiting for the first sync." }
        await model.start()
        await model.openNote(here)
        let listed = try store.search("")
        let copied = try #require(listed.first { $0.meta.title == copy })
        #expect(copied.meta.id != target && !copied.meta.hasStableId)

        await model.answerMention(.mention(session: page.session!, request: 1, id: copied.meta.id))
        #expect(page.mentionedReplies.isEmpty)
        #expect(model.notice?.title == "The note was not mentioned")
        #expect(try Data(contentsOf: folder.file(copy + ".md")) == Data(text.utf8))

        await model.answerMention(.open(session: page.session!, id: target))
        #expect(model.openID == target)
    }

    @Test(arguments: [
        ("Call Mum today", "Phone Mum tomorrow", "Phone [Mum](L) tomorrow"),
        ("Call Mum today", "Call Dad today", "Call Dad today"),
        ("Call Mum today", "Call Mums today", "Call [Mum](L)s today"),
        ("Call Mum today", "Call today", "Call today"),
        ("Mum and Mum today", "Mum and Mum tonight", "Mum and [Mum](L) tonight"),
        ("Mum and Mum today", "Dad and Mum today", "Dad and [Mum](L) today"),
        ("Mum xMum", "Mum xMum now", "Mum x[Mum](L) now"),
    ])
    func aRenameKeepsALinkOnlyWhileItsWordsStay(old: String, typed: String, written: String) {
        let link = "[Mum](commonplace:note/\(target))"
        var source = old
        source.replaceSubrange(old.range(of: "Mum", options: .backwards)!, with: link)
        #expect(MentionWords.restored(typed, from: source) == written.replacing("[Mum](L)", with: link))
    }

    // `{…}` is a mention of one note and `<…>` of another with the same kind of words.
    @Test(arguments: [
        ("和{Ana}见面", "和{Ana}见面吧", "和{Ana}见面吧"),
        ("{Ana}s brother", "Ana's sister", "{Ana}'s sister"),
        ("{Ana}s brother", "Anas sister", "{Ana}s sister"),
        ("Ask {Ana} about Ana", "Ask Bo about Ana and Ana", "Ask Bo about Ana and Ana"),
        ("Ask {Ana} about Ana", "Ask about Ana", "Ask about Ana"),
        ("{Ana} Ana", "Ana", "Ana"),
        ("{Ana} and <Ana>", "{Ana} with <Ana>", "{Ana} with <Ana>"),
        ("{Ana} and <Ana>", "{Ana} and <Ana> today", "{Ana} and <Ana> today"),
        ("{Ana} and <Ana>", "Ana", "Ana"),
        ("{Ana}", "{Ana}", "{Ana}"),
        ("{Ana}", "Call Ana now", "Call {Ana} now"),
        ("{Ana}", "Anastasia", "{Ana}stasia"),
        ("{Ana}", "Bo", "Bo"),
        ("Call {Ana}", "Call A Ana", "Call A {Ana}"),
        ("👍🏽 {Zoë} ok", "👍 Zoë ok", "👍 {Zoë} ok"),
    ])
    func aRenameNeverMovesALinkToOtherWords(old: String, typed: String, written: String) {
        let other = "0192f8a0-0000-7000-8000-000000000002"
        let linked = { (text: String) in
            text.replacing(#/\{([^}]*)\}/#) { "[\($0.output.1)](commonplace:note/\(self.target))" }
                .replacing(#/<([^>]*)>/#) { "[\($0.output.1)](commonplace:note/\(other))" }
        }
        // The typed text is what the field holds: words only.
        let plain = typed.filter { !"{}<>".contains($0) }
        #expect(MentionWords.restored(plain, from: linked(old)) == linked(written))
    }

    @Test func renamingATaskShowsItsWordsAndNeverWritesHalfAnAddress() throws {
        let link = "[Mum &#128197;](commonplace:note/\(target))"
        let task = try #require(TaskLine.all(in: "- [ ] Call \(link) 📅 2027-01-05\n").first)
        #expect(task.editableTitle == "Call Mum 📅")
        #expect(task.renamed(to: "Ring Mum 📅") == "- [ ] Ring \(link) 📅 2027-01-05")
        #expect(task.renamed(to: "Ring Dad") == "- [ ] Ring Dad 📅 2027-01-05")
    }

    @Test func aNoteNoLongerOpenGetsNothingAndNothingIsWritten() async {
        let rig = await rig()
        await choose(rig, session: "s0")
        #expect(rig.page.mentionedReplies.isEmpty && rig.store.idsWritten.isEmpty)
    }

    @Test(arguments: ["../Journal", "Trip", "", "0192f8a0-0000-7000-8000-000000000009"])
    func onlyAKnownNotesIdIsTaken(id: String) async {
        let rig = await rig()
        await choose(rig, id: id)
        await rig.model.answerMention(.open(session: rig.page.session!, id: id))
        #expect(rig.page.mentionedReplies.isEmpty && rig.store.idsWritten.isEmpty)
        #expect(rig.model.openID == here)
    }

    @Test func aRenameChangesWhatIsShownAndNoMentionsFile() async throws {
        let rig = await rig(targetHasId: true)
        await rig.model.answerMention(.titles(session: rig.page.session!, ids: [target]))
        #expect(rig.page.titleReplies.last == [target: "Trip"])
        let before = rig.store.notes[here]?.text
        _ = try rig.store.rename(target, to: "Lisbon")
        await rig.model.tellMentionTitles()
        #expect(rig.page.titleReplies.last == [target: "Lisbon"])
        #expect(rig.store.notes[here]?.text == before && rig.store.saves.isEmpty)
    }

    @Test func openingAMentionGoesThereAndBackReturns() async {
        let rig = await rig()
        await rig.model.answerMention(.open(session: rig.page.session!, id: target))
        #expect(rig.model.openID == target && rig.model.canGoBack)
        #expect(rig.store.idsWritten.isEmpty)
    }

    @Test func anOldNameOpensOnlyWhenOneNoteHasIt() async {
        let rig = await rig()
        rig.store.add("0192f8a0-0000-7000-8000-000000000003", title: "trip", text: "Other\n", hasId: false)
        await rig.model.answerMention(.openNamed(session: rig.page.session!, name: "Trip"))
        #expect(rig.model.openID == here)
        #expect(rig.model.notice?.title.hasPrefix("More than one note") == true)
        await rig.model.answerMention(.openNamed(session: rig.page.session!, name: "journal "))
        #expect(rig.model.openID == here)
    }

    @Test func rowsShowAMentionsWordsAndNeverItsAddress() {
        let link = "](commonplace:note/\(target))"
        #expect(MentionWords.shown("See [A \\[b\\] &#128197; c" + link + " soon") == "See A [b] 📅 c soon")
        #expect(MentionWords.shown("See [Trip](commonplace:note/0192f8") == "See Trip")
        #expect(MentionWords.shown("[web](https://example.com)") == "[web](https://example.com)")
    }

    @Test func aTaskWithAMentionKeepsItsDateAndCompletes() async throws {
        let line = "- [ ] Call [Mum &#128197; 2001-01-01](commonplace:note/\(target)) 📅 2027-01-05"
        let task = try #require(TaskLine.all(in: line + "\n").first)
        #expect(task.title == "Call Mum 📅 2001-01-01")
        #expect(task.due == Day("2027-01-05"))
        let done = try #require(task.checked(true))
        #expect(done.contains("](commonplace:note/\(target)) 📅 2027-01-05"))
    }
}
