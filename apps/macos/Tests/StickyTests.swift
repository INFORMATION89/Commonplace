import CommonplaceCore
import Foundation
import Testing

@testable import CommonplaceNotes

@MainActor struct StickyTests {
    @Test func thePapersAreTheBundledWadaValues() throws {
        let file = URL(filePath: #filePath).appending(path: "../../../../editor/assets/palettes/wada.json").standardized
        let json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        let colors = try #require(json["colors"] as? [[String: Any]])
        for paper in Sticky.papers {
            // The palette writes a straight apostrophe and a variant letter.
            let source = paper.name.replacingOccurrences(of: "’", with: "'")
            let hex = colors.first { ($0["name"] as? String)?.hasPrefix(source) == true }?["hex"] as? String
            #expect(hex == String(format: "#%06x", paper.hex), "\(paper.name)")
        }
    }

    @Test func anUntitledStickyIsNamedByItsText() {
        #expect(StickyLines.of("---\nid: a\n---\n\n# Packing list\n\n- [ ] Rail pass\n") == StickyLines(first: "Packing list", second: "Rail pass"))
        #expect(StickyLines.of("***\n![](a.png)\n") == StickyLines(first: "Image"))
        #expect(StickyLines.of("```\n```\n- [ ] \n") == StickyLines(first: "New Sticky"))
        #expect(StickyLines.of("> Ask **Emi**\nAsk **Emi**\nsee [the map](u)") == StickyLines(first: "Ask Emi", second: "see the map"))
        #expect(StickyLines.of("https://example.com/a_b\n🎈").first == "https://example.com/a_b")
        #expect(StickyLines.isUntitled("Untitled 3") && !StickyLines.isUntitled("Untitled ideas"))
    }

    @Test func convertingKeepsThePaperAndWhatIsNotUnderstood() throws {
        let before = #"{"format":1,"later":true,"stickies":{"n":{"type":"sticky","tint":"wada-new","extra":7}}}"#
        #expect(LibraryDetails(text: before).stickies["n"]?.paper == Sticky.papers[0])
        let plain = try LibraryDetails.text(before, sticky: false, note: "n")
        #expect(LibraryDetails(text: plain).stickies.isEmpty)
        #expect(plain.contains("\"later\"") && plain.contains("\"extra\""))
        #expect(LibraryDetails(text: try LibraryDetails.text(plain, sticky: true, note: "n")).stickies["n"]?.tint == "wada-new")
        #expect(try LibraryDetails.text(before, sticky: true, note: "n") == before)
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

    @Test func theFilterShowsOneKindAndANewItemIsNeverHidden() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.start()
        await rig.model.setTypeFilter(.stickies)
        #expect(rig.model.notes.isEmpty)
        await rig.model.newSticky()
        #expect(rig.model.notes.count == 1 && rig.model.typeFilter == .stickies && rig.model.countText == "1 sticky")
        await rig.model.newNote()
        #expect(rig.model.typeFilter == .all && rig.model.notes.count == 3)
    }

    @Test func theColorFilterSaysWhyARowLeftAndNeverHidesANewSticky() async {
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
        #expect(rig.model.colorFilter == nil && rig.model.notes.count == 2)
        await rig.model.setColorFilter(Sticky.papers[1])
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
}
