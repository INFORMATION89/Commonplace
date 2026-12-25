import CommonplaceCore
import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

@MainActor struct StickyTests {
    @Test func thePapersAreTheBundledWadaValues() throws {
        let file = URL(filePath: #filePath).appending(path: "../../../../editor/assets/palettes/wada.json")
            .standardized
        let json = try #require(
            try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        let colors = try #require(json["colors"] as? [[String: Any]])
        for paper in Sticky.papers {
            // The palette writes a straight apostrophe and a variant letter.
            let source = paper.name.replacingOccurrences(of: "’", with: "'")
            let hex = colors.first { ($0["name"] as? String)?.hasPrefix(source) == true }?["hex"] as? String
            #expect(hex == String(format: "#%06x", paper.hex), "\(paper.name)")
        }
    }

    @Test func anUntitledStickyIsNamedByItsText() {
        #expect(
            StickyLines.of("---\nid: a\n---\n\n# Packing list\n\n- [ ] Rail pass\n")
                == StickyLines(first: "Packing list", second: "Rail pass"))
        #expect(StickyLines.of("***\n![](a.png)\n") == StickyLines(first: "Image"))
        #expect(StickyLines.of("```\n```\n- [ ] \n") == StickyLines(first: "New Sticky"))
        #expect(
            StickyLines.of("> Ask **Emi**\nAsk **Emi**\nsee [the map](u)")
                == StickyLines(first: "Ask Emi", second: "see the map"))
        #expect(StickyLines.of("https://example.com/a_b\n🎈").first == "https://example.com/a_b")
        #expect(StickyLines.isUntitled("Untitled 3") && !StickyLines.isUntitled("Untitled ideas"))
    }

    @Test func convertingKeepsThePaperAndWhatIsNotUnderstood() throws {
        let before =
            #"{"format":1,"later":true,"stickies":{"n":{"type":"sticky","tint":"wada-new","extra":7}}}"#
        #expect(LibraryDetails(text: before).stickies["n"]?.paper == Sticky.papers[0])
        let plain = try LibraryDetails.text(before, sticky: false, note: "n")
        #expect(LibraryDetails(text: plain).stickies.isEmpty)
        #expect(plain.contains("\"later\"") && plain.contains("\"extra\""))
        #expect(
            LibraryDetails(text: try LibraryDetails.text(plain, sticky: true, note: "n")).stickies["n"]?.tint
                == "wada-new")
        #expect(try LibraryDetails.text(before, sticky: true, note: "n") == before)
    }

    @Test func theInheritedPaperFollowsTheNoteThenTheWiderScopes() {
        let palettes: [String: [UInt32]] = [
            "p": [0x111111, 0x2050a0, 0xf9c1ce], "q": [0xa7d4e4], "grey": [0x202020, 0xf0f0f0],
        ]
        func paper(_ looks: String, _ id: String? = "n") -> UInt32? {
            StickyScheme(looks: looks, palettes: palettes).paper(note: id)
        }
        let looks =
            #"{"format":1,"notes":{"n":{"document":{"palette":"q"}}},"app":{"application":{"palette":"p"}}}"#
        #expect(paper(looks) == 0xa7d4e4)
        // Another note takes the app's, and its lightest colourful one.
        #expect(paper(looks, "other") == 0xf9c1ce)
        #expect(
            paper(#"{"format":1,"app":{"notebook":{"palette":"auto"},"application":{"palette":"p"}}}"#) == nil
        )
        #expect(paper(#"{"format":1,"app":{"application":{"palette":"grey"}}}"#) == nil)
        #expect(
            paper(
                ##"{"format":1,"app":{"application":{"palette":"mine"},"palettes":[{"id":"mine","colors":["#b5b1d8"]}]}}"##
            ) == 0xb5b1d8)
        #expect(paper(#"{"format":2,"app":{"application":{"palette":"p"}}}"#) == nil)
        #expect(paper("") == nil)
    }

    @Test func theRowAndThePageShareOneHueAndUseInheritedGoesBack() async throws {
        let rig = Rig()
        rig.note("a")
        rig.store.looks = LooksFile(text: #"{"format":1,"app":{"application":{"palette":"p"}}}"#, hash: "h")
        await rig.model.start()
        rig.model.setPalettes(["p": [0xa7d4e4]])
        await rig.model.setSticky("a", true)
        await rig.model.openNote("a")
        #expect(rig.model.details.stickies["a"]?.hex == 0xa7d4e4 && rig.page.paper == "#a7d4e4")
        await rig.model.setTint("wada-hermosa-pink", of: "a")
        await waitUntil { rig.page.paper == "#f9c1ce" }
        #expect(rig.page.paper == "#f9c1ce")
        await rig.model.setTint(nil, of: "a")
        await waitUntil { rig.page.paper == "#a7d4e4" }
        #expect(rig.model.details.stickies["a"]?.tint == nil && rig.page.paper == "#a7d4e4")
        await rig.model.setSticky("a", false)
        await waitUntil { rig.page.paper == nil }
        #expect(rig.page.paper == nil && rig.model.openPaper == nil && rig.store.writes == 0)
    }

    @Test func convertingChangesNoNoteAndCanBeUndone() async {
        let rig = Rig()
        let note = rig.note("a", body: "Ask about the pass\n")
        await rig.model.start()
        await rig.model.setSticky("a", true)
        await rig.model.setTint("wada-hermosa-pink", of: "a")
        #expect(rig.model.details.stickies["a"] == Sticky(tint: "wada-hermosa-pink"))
        #expect(rig.model.stickyLines["a"]?.first == "Ask about the pass")
        await rig.model.setSticky("a", false)
        #expect(rig.model.details.stickies.isEmpty)
        await rig.model.undoLast()
        #expect(rig.model.details.stickies["a"]?.tint == "wada-hermosa-pink")
        #expect(rig.store.notes["a"]?.text == note.text && rig.store.writes == 0)
    }

    @Test func aNewItemKeepsTheTypeFilterAndSaysWhereItWent() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.start()
        await rig.model.setTypeFilter(.stickies)
        #expect(rig.model.notes.isEmpty)
        await rig.model.newSticky()
        #expect(
            rig.model.notes.count == 1 && rig.model.typeFilter == .stickies
                && rig.model.countText == "1 sticky")
        #expect(rig.model.notice == nil)
        let focused = rig.model.titleFocus
        await rig.model.newNote()
        let id = rig.model.openID
        #expect(rig.model.typeFilter == .stickies && rig.model.notes.count == 1)
        #expect(id != nil && !rig.model.notes.contains { $0.meta.id == id } && rig.page.id == id)
        #expect(rig.model.titleFocus == focused + 1 && rig.model.notice?.title == "Created in Loose Notes")
        // Loose Notes is no binder or book to go to.
        #expect(rig.model.notice?.reveal == nil)
        await rig.model.setTypeFilter(.all)
        #expect(rig.model.notes.count == 3 && rig.model.openID == id)
    }

    @Test func theColorFilterStaysAndSaysWhyARowLeftOrANewStickyIsHidden() async {
        let rig = Rig()
        await rig.model.start()
        await rig.model.setTypeFilter(.stickies)
        await rig.model.newSticky()
        let id = rig.model.notes[0].meta.id
        await rig.model.setColorFilter(Sticky.papers[0])
        #expect(rig.model.notes.count == 1)
        await rig.model.setTint("wada-hermosa-pink", of: id)
        #expect(rig.model.notes.isEmpty && rig.model.notice?.message == "It is hidden by Pale Lemon Yellow.")
        await rig.model.setColorFilter(Sticky.papers[1])
        #expect(rig.model.notes.count == 1)
        await rig.model.newSticky()
        let hidden = rig.model.openID
        #expect(rig.model.colorFilter == Sticky.papers[1] && rig.model.notes.map(\.meta.id) == [id])
        #expect(hidden != id && rig.page.id == hidden && rig.model.notice?.title == "Created in Loose Notes")
        await rig.model.setTypeFilter(.all)
        #expect(rig.model.colorFilter == nil && rig.model.notes.count == 2)
    }

    @Test func aDamagedFileLeavesTheNewStickyAnOrdinaryNote() async {
        let rig = Rig()
        rig.store.library = LooksFile(text: "{", hash: FakeStore.hash("{"))
        await rig.model.start()
        await rig.model.newSticky()
        #expect(rig.store.createdIn.count == 1 && rig.model.details.stickies.isEmpty)
        #expect(rig.store.library.text == "{" && rig.model.notice != nil)
    }

    @Test func anUnreadableFileNeverStopsTheListsAndIsSaidOnce() async throws {
        let rig = Rig()
        let good = try LibraryDetails.text("", sticky: true, note: "n")
        rig.store.library = LooksFile(text: good, hash: FakeStore.hash(good))
        await rig.model.start()
        rig.store.broken = ["readLibrary"]
        rig.note("later")
        await rig.model.refresh()
        #expect(rig.model.notes.map(\.meta.id).contains("later"))
        #expect(rig.model.details.stickies["n"] != nil && rig.model.notice != nil)
        rig.model.notice = nil
        await rig.model.refresh()
        #expect(rig.model.notice == nil)
    }

    @Test func onlyAnEmptyFileIsNew() {
        #expect(throws: Never.self) { try LibraryDetails(reading: "") }
        for text in [" ", "\n\n", "{"] {
            #expect(throws: LibraryDetails.Unwritable.self) { try LibraryDetails(reading: text) }
            #expect(throws: LibraryDetails.Unwritable.self) {
                try LibraryDetails.text(text, sticky: true, note: "n")
            }
        }
    }
}
