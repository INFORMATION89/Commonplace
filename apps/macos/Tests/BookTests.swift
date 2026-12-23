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
        #expect(rig.model.notice?.title == "Created in Japan" && rig.model.notice?.reveal?.folder == "Travel/Japan")
        #expect(rig.model.notice?.reveal?.note == rig.model.openID)
    }

    /// A rig with a new note in Travel/Japan that Stickies Only hides, and the message's note id.
    private func hiddenNewNote() async throws -> (Rig, String) {
        let rig = Rig()
        await rig.model.start()
        _ = await rig.model.createBook(named: "Japan", under: "Travel", appearance: BookAppearance())
        await rig.model.setTypeFilter(.stickies)
        await rig.model.newNote()
        return (rig, try #require(rig.model.notice?.reveal?.note))
    }

    @Test func showingAHiddenNoteInTheSameBookClearsTheFilterAndBackRestoresIt() async throws {
        let (rig, id) = try await hiddenNewNote()
        let visits = rig.model.backVisits.count
        await rig.model.revealNote(id)
        #expect(rig.model.scope == .book("Travel/Japan") && rig.model.typeFilter == .all)
        #expect(rig.model.notes.map(\.meta.id) == [id] && rig.model.openID == id)
        #expect(rig.model.backVisits.count == visits + 1)
        // Nothing changes the second time, so nothing is recorded.
        await rig.model.revealNote(id)
        #expect(rig.model.backVisits.count == visits + 1)
        await rig.model.goBack()
        #expect(rig.model.typeFilter == .stickies && rig.model.notes.isEmpty)
        await rig.model.goForward()
        #expect(rig.model.typeFilter == .all && rig.model.notes.map(\.meta.id) == [id])
    }

    @Test func showingANoteFromASearchElsewhereComesBackToTheSearch() async throws {
        let (rig, id) = try await hiddenNewNote()
        rig.note("other", body: "findme\n")
        await rig.model.jumpToContainer("")
        rig.model.search("findme")
        await rig.clock.advance(AppConfig.searchPause)
        await rig.model.idle()
        await rig.model.revealNote(id)
        #expect(rig.model.query.isEmpty && rig.model.scope == .book("Travel/Japan"))
        #expect(rig.model.notes.map(\.meta.id) == [id] && rig.model.openID == id)
        await rig.model.goBack()
        #expect(rig.model.query == "findme" && rig.model.scope == .all && rig.model.typeFilter == .stickies)
    }

    @Test func showingADeletedNoteSaysSoAndStaysPut() async throws {
        let (rig, id) = try await hiddenNewNote()
        rig.note("other")
        await rig.model.openNote("other")
        await rig.model.jumpToContainer("")
        rig.store.removeOutside(id)
        let visits = rig.model.backVisits
        await rig.model.revealNote(id)
        #expect(rig.model.scope == .all && rig.model.typeFilter == .stickies && rig.model.openID == "other")
        #expect(rig.model.backVisits == visits && rig.model.notice?.title == "That note is no longer in your library")
    }

    @Test func showingAMovedNoteGoesToWhereItIsNow() async throws {
        let (rig, id) = try await hiddenNewNote()
        rig.store.moveOutside(id, to: "Work/Moved.md")
        await rig.model.revealNote(id)
        #expect(rig.model.scope == .binder("Work") && rig.model.notes.map(\.meta.id) == [id])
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

@MainActor struct BookPairTests {
    @Test func thePairsAreTheBundledWadaValues() throws {
        let file = URL(filePath: #filePath).appending(path: "../../../../editor/assets/palettes/wada.json").standardized
        let json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        let hexes = Set((try #require(json["colors"] as? [[String: Any]])).compactMap { $0["hex"] as? String })
        #expect(BookAppearance.pairs.count == 8)
        for pair in BookAppearance.pairs {
            #expect(hexes.contains(String(format: "#%06x", pair.cover)), "\(pair.name) cover")
            #expect(hexes.contains(String(format: "#%06x", pair.band)), "\(pair.name) band")
        }
    }

    @Test func thePageGetsAPairsCoverAndBandAsHexAndNothingForOtherColors() {
        let colors = BookAppearance(color: "pair-orange").pageColors
        #expect(colors?.cover == "#f37420" && colors?.band == "#12354e")
        for other in [nil, "wada-carmine", "wada-future-name"] { #expect(BookAppearance(color: other).pageColors == nil) }
    }

    @Test func eachPairHasOneUniquePortableName() {
        let ids = BookAppearance.pairs.map(\.id)
        #expect(Set(ids).count == ids.count)
        for id in ids { #expect(id.allSatisfy { $0.isLowercase || $0 == "-" }, "\(id)") }
        // No pair reuses an ink's name: the two kinds of choice can never be mistaken for each other.
        #expect(Set(ids).isDisjoint(with: BookAppearance.inks.map(\.id)))
    }

    @Test func aPairsNameRoundTripsThroughTheFile() throws {
        for pair in BookAppearance.pairs {
            let text = try LibraryDetails.text("", setting: BookAppearance(symbol: "camera", color: pair.id), book: "Travel/Japan")
            let back = LibraryDetails(text: text)["Travel/Japan"]
            #expect(back.pair == pair && back.color == pair.id && back.symbol == "camera")
            // Only the name is kept: no value of the pair is written.
            #expect(!text.contains(String(format: "%06x", pair.cover)))
        }
    }

    @Test func anEarlierInkAndAnUnknownNameSurviveAnotherEditToTheSameFile() throws {
        let before = """
            {"format":1,"books":{"a":{"path":"Travel/Japan","symbol":"book","color":"wada-carmine"},
            "b":{"path":"Work","symbol":"book","color":"wada-future-name","extra":3}}}
            """
        #expect(LibraryDetails(text: before)["Travel/Japan"].ink?.id == "wada-carmine")
        #expect(LibraryDetails(text: before)["Travel/Japan"].pair == nil)
        // Choosing a pair for a third book changes neither of the others.
        let after = try LibraryDetails.text(before, setting: BookAppearance(color: "pair-orange"), book: "Home")
        #expect(LibraryDetails(text: after)["Travel/Japan"].color == "wada-carmine")
        #expect(LibraryDetails(text: after)["Work"].color == "wada-future-name")
        #expect(after.contains("\"extra\""))
        #expect(LibraryDetails(text: after)["Home"].pair?.name == "Orange")
        // Editing the symbol of the ink book keeps its ink; of the unknown one keeps its name.
        let again = try LibraryDetails.text(after, setting: BookAppearance(symbol: "leaf", color: "wada-carmine"), book: "Travel/Japan")
        #expect(LibraryDetails(text: again)["Work"].color == "wada-future-name")
        #expect(LibraryDetails(text: again)["Travel/Japan"] == BookAppearance(symbol: "leaf", color: "wada-carmine"))
    }
}
