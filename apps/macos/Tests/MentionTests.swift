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

    @Test func heldWritesRefuseTheIdWithTheUsualMessage() async {
        let rig = await rig()
        rig.store.gate.hold()
        await choose(rig)
        #expect(rig.page.mentionedReplies.isEmpty && rig.store.idsWritten.isEmpty)
        #expect(rig.model.notice != nil)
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
