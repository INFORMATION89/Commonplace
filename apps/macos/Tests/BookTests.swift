import CommonplaceCore
import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

@MainActor struct BookTests {
    @Test func theInksAreTheBundledWadaValues() throws {
        let file = URL(filePath: #filePath).appending(path: "../../../../editor/assets/palettes/wada.json").standardized
        let json = try #require(
            try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        let colors = try #require(json["colors"] as? [[String: Any]])
        for ink in BookAppearance.inks {
            let hex = colors.first { $0["name"] as? String == ink.name }?["hex"] as? String
            #expect(hex == String(format: "#%06x", ink.hex), "\(ink.name)")
        }
    }

    @Test func changingOneBookKeepsWhatIsNotUnderstood() throws {
        let before = """
            {"format":1,"later":true,"books":{"a":{"path":"Travel/Japan","symbol":"sakura","extra":7}},
            "stickies":{"n":{"type":"sticky"}}}
            """
        #expect(LibraryDetails(text: before)["Travel/Japan"].systemName == "book.pages")
        let after = try LibraryDetails.text(
            before, setting: BookAppearance(symbol: "sakura", color: "wada-carmine"), book: "Travel/Japan")
        #expect(after.contains("\"later\"") && after.contains("\"extra\"") && after.contains("\"stickies\""))
        #expect(LibraryDetails(text: after)["Travel/Japan"] == BookAppearance(symbol: "sakura", color: "wada-carmine"))
        // Nothing to change, nothing rewritten.
        #expect(try LibraryDetails.text(before, setting: BookAppearance(symbol: "sakura"), book: "Travel/Japan") == before)
        #expect(try LibraryDetails.text("", setting: BookAppearance(), book: "Work") == "")
    }

    @Test func aDamagedOrNewerFileIsNeverRewritten() async {
        for text in ["{", "{\"format\":2,\"books\":{}}"] {
            let rig = Rig()
            rig.store.library = LooksFile(text: text, hash: FakeStore.hash(text))
            await rig.model.start()
            #expect(await !rig.model.setAppearance(BookAppearance(symbol: "star"), book: "Work"))
            #expect(rig.store.library.text == text)
        }
    }

    @Test func aBookKeepsItsSymbolAndColorAndTakesNewNotes() async {
        let rig = Rig()
        await rig.model.start()
        let look = BookAppearance(symbol: "leaf", color: "wada-sea-green")
        let made = await rig.model.createBook(named: "Japan", under: "Travel", appearance: look)
        #expect(made == "Travel/Japan" && rig.model.details["Travel/Japan"] == look)
        await rig.model.newNote()
        // The empty book has no folder yet: it is made, then the note goes inside.
        #expect(rig.store.folders == ["Travel/Japan"] && rig.store.createdIn == ["Travel/Japan"])
        #expect(rig.model.scope == .book("Travel/Japan"))
    }

    @Test func aHiddenNewNoteOffersTheWayToItsBook() async {
        let rig = Rig()
        await rig.model.start()
        _ = await rig.model.createBook(named: "Japan", under: "Travel", appearance: BookAppearance())
        await rig.model.setTypeFilter(.stickies)
        await rig.model.newNote()
        #expect(rig.model.notice?.title == "Created in Japan" && rig.model.notice?.showPlace == "Travel/Japan")
    }

    @Test func aPlaceThatIsGoneTakesNoNoteAndNothingGoesElsewhere() async {
        let rig = Rig()
        await rig.model.start()
        rig.store.failing = ["create"]
        await rig.model.newNote(in: "Gone")
        #expect(rig.store.createdIn.isEmpty && rig.store.folders.isEmpty && rig.model.notice != nil)
    }

    @Test func anExistingBookIsOfferedOnlyOnAnExactNameInThatPlace() async {
        let rig = Rig()
        await rig.model.start()
        #expect(await rig.model.createBook(named: "Japan", under: "Travel") == "Travel/Japan")
        let roles = rig.model.roles
        #expect(roles.book(named: "japan", under: "Travel") == "Travel/Japan")
        #expect(roles.book(named: "Japan", under: "") == nil)
        #expect(roles.book(named: "Jap", under: "Travel") == nil)
        // A binder of the same name is not a book to open.
        #expect(roles.book(named: "Travel", under: "") == nil)
        #expect(roles.book(named: "a/b", under: "Travel") == nil)
    }
}
