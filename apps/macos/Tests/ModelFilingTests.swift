import CommonplaceCore
import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

// Books with explicit roles, and filing one note.

@MainActor
struct ModelFilingTests {
    private func rigWithTravel() -> Rig {
        let rig = Rig()
        rig.note("root")
        rig.store.add("trip", title: "Packing list", in: "Travel", text: "---\nid: trip\n---\nSocks\n")
        return rig
    }

    @Test func aBookShowsWhileEmptyAndOpensItsNotes() async throws {
        let rig = rigWithTravel()
        rig.store.roles = try LibraryRoles(roles: ["Travel": .binder]).text()
        await rig.model.start()
        await rig.model.createBook(named: "Japan", under: "Travel")
        // No note is filed there yet, and the book is still in the tree.
        #expect(rig.model.binders.contains("Travel/Japan"))
        #expect(rig.model.roles.isBook("Travel/Japan"))
        #expect(rig.model.roles["Travel"] == .binder)

        await rig.model.moveNote("trip", to: "Travel/Japan")
        #expect(rig.model.notes.first { $0.meta.id == "trip" }?.meta.path.hasPrefix("Travel/Japan/") == true)
        await rig.model.showScope(.book("Travel/Japan"))
        #expect(rig.model.notes.map(\.meta.id) == ["trip"])
        #expect(rig.model.placeTitle == "Japan")
        // A book has a destination of its own, and the current one is marked.
        let destinations = rig.model.moveDestinations(for: "trip")
        #expect(destinations.first { $0.path == "Travel/Japan" }?.isCurrent == true)
        #expect(destinations.first { $0.path == "" }?.isCurrent == false)
    }

    @Test func movingTheOpenNoteKeepsItOpenAndUndoBringsItBack() async {
        let rig = rigWithTravel()
        await rig.model.start()
        await rig.model.openNote("trip")
        #expect(rig.model.openID == "trip")
        await rig.model.moveNote("trip", to: "Travel/Japan")
        #expect(rig.model.openID == "trip")
        #expect(rig.model.openPath?.hasPrefix("Travel/Japan/") == true)
        #expect(rig.page.session != nil)
        guard case .move(let id, let to)? = rig.model.notice?.undo else {
            Issue.record("no Undo for the move")
            return
        }
        #expect((id, to) == ("trip", "Travel"))
        await rig.model.undoLast()
        #expect(rig.model.openPath == "Travel/Packing list.md")
    }

    @Test func aMoveNeverReplacesASameNamedNote() async {
        let rig = Rig()
        rig.store.add("mine", title: "Packing list", in: "Travel", text: "---\nid: mine\n---\nMine\n")
        rig.store.add("theirs", title: "Packing list", in: "Work", text: "---\nid: theirs\n---\nTheirs\n")
        await rig.model.start()
        await rig.model.moveNote("mine", to: "Work")
        #expect(rig.store.notes["mine"]?.meta.path == "Travel/Packing list.md")
        #expect(rig.store.notes["theirs"]?.meta.path == "Work/Packing list.md")
        #expect(rig.model.notice?.kind == .error)
    }

    @Test func aFailedMoveLeavesTheNoteWhereItWas() async {
        let rig = rigWithTravel()
        await rig.model.start()
        rig.store.broken.insert("move")
        await rig.model.moveNote("trip", to: "Travel/Japan")
        #expect(rig.store.notes["trip"]?.meta.path == "Travel/Packing list.md")
        #expect(rig.model.notice?.kind == .error)
    }

    @Test func aFailedSaveStopsTheMove() async {
        let rig = rigWithTravel()
        await rig.model.start()
        await rig.model.openNote("trip")
        rig.page.type("Unsaved words")
        rig.store.broken.insert("save")
        await rig.model.moveNote("trip", to: "Travel/Japan")
        #expect(rig.store.notes["trip"]?.meta.path == "Travel/Packing list.md")
        #expect(rig.model.openPath == "Travel/Packing list.md")
    }

    @Test func movingToWhereTheNoteAlreadyIsChangesNothing() async {
        let rig = rigWithTravel()
        await rig.model.start()
        await rig.model.moveNote("trip", to: "Travel")
        #expect(rig.store.log.isEmpty)
        #expect(rig.model.notice == nil)
    }

    @Test func rolesRoundTripAndIgnoreUnsafePaths() throws {
        let roles = LibraryRoles(roles: [
            "Travel": .binder, "Travel/Japan": .book, "../out": .book, ".hidden": .binder,
        ])
        #expect(roles.folders == ["Travel", "Travel/Japan"])
        #expect(try LibraryRoles(text: roles.text()) == roles)
        #expect(roles.paths == ["Travel", "Travel/Japan"])
    }

    @Test func aDamagedRolesFileIsReportedAndTheNotesStillShow() async {
        let rig = rigWithTravel()
        rig.store.roles = "not json"
        await rig.model.start()
        #expect(rig.model.roles.folders.isEmpty)
        #expect(rig.model.notes.map(\.meta.id).sorted() == ["root", "trip"])
        #expect(rig.model.notice?.kind == .error)
    }

    @Test(arguments: [
        "not json",
        #"{"Travel": "binder", "Work": "shelf"}"#,
        #"{"Travel": "binder", "../out": "book"}"#,
    ])
    func aRolesFileNotReadWholeIsNeverRewritten(_ file: String) async {
        let rig = rigWithTravel()
        rig.store.roles = file
        await rig.model.start()
        rig.model.dismissNotice()
        await rig.model.createBook(named: "Japan", under: "Travel")
        #expect(rig.store.roles == file)
        #expect(rig.model.notice?.title == "The notebook was not created")
    }

    @Test func aRolesFileUnreadableAtStartKeepsItsRolesWhenABookIsMade() async throws {
        let rig = rigWithTravel()
        rig.store.roles = try LibraryRoles(roles: ["Work": .binder]).text()
        rig.store.broken.insert("readRoles")
        await rig.model.start()
        rig.store.broken.remove("readRoles")
        await rig.model.createBook(named: "Japan", under: "Travel")
        #expect(try LibraryRoles(text: rig.store.roles).folders == ["Travel", "Travel/Japan", "Work"])
    }

    @Test func rolesChangedOnDiskSinceStartAreKept() async throws {
        let rig = rigWithTravel()
        rig.store.roles = try LibraryRoles(roles: ["Travel": .binder]).text()
        await rig.model.start()
        rig.store.roles = try LibraryRoles(roles: ["Travel": .binder, "Work": .binder]).text()
        await rig.model.createBook(named: "Japan", under: "Travel")
        #expect(try LibraryRoles(text: rig.store.roles).folders == ["Travel", "Travel/Japan", "Work"])
        #expect(rig.model.roles["Work"] == .binder)
    }
}

// What a drop is, what Undo may do, and what a move must not hide.
@MainActor
struct ModelFilingSafetyTests {
    private func rig() -> Rig {
        let rig = Rig()
        rig.note("root")
        rig.store.add("trip", title: "Packing list", in: "Travel", text: "---\nid: trip\n---\nSocks\n")
        return rig
    }

    @Test func onlyThisAppsOwnSingleDragIsAMove() {
        let session = NoteDragSession()
        let stale = session.token
        #expect(NoteDrop.decide(session.current, tokens: [stale]) == .foreign)
        session.begin(["trip"])
        #expect(NoteDrop.decide(session.current, tokens: [session.token]) == .move("trip"))
        #expect(NoteDrop.decide(session.current, tokens: ["commonplace-note:trip"]) == .foreign)
        #expect(NoteDrop.decide(session.current, tokens: [session.token, "other"]) == .foreign)
        #expect(NoteDrop.decide(session.current, tokens: []) == .foreign)
        session.end()
        #expect(NoteDrop.decide(session.current, tokens: [stale]) == .foreign)
        #expect(session.token != stale)
        session.begin(["trip"])
        // A token kept from an earlier drag opens nothing.
        #expect(NoteDrop.decide(session.current, tokens: [stale]) == .foreign)
    }

    @Test func aDropOnRecentlyDeletedDeletesTheNotesDraggedNotTheOpenOne() async {
        let session = NoteDragSession()
        let rig = rig()
        await rig.model.start()
        await rig.model.openNote("root")
        session.begin(["trip"])
        #expect(NoteDrop.deleting(session.current, tokens: ["other"]).isEmpty)
        #expect(NoteDrop.deleting(nil, tokens: [session.token]).isEmpty)
        await rig.model.deleteNotes(NoteDrop.deleting(session.current, tokens: [session.token]))
        #expect(rig.store.notes["trip"] == nil)
        #expect(rig.store.notes["root"] != nil)
        #expect(rig.model.openID == "root")
        await rig.model.undoLast()
        #expect(rig.store.notes["trip"] != nil)
    }

    @Test func theChosenFolderIsTheOneTheSidebarShows() async {
        let rig = rig()
        await rig.model.start()
        #expect(rig.model.chosenFolder == nil)
        await rig.model.showScope(.binder("Travel"))
        #expect(rig.model.chosenFolder == "Travel")
        await rig.model.showTasks()
        #expect(rig.model.chosenFolder == nil)
    }

    @Test func severalNotesAreRefusedWhole() async {
        let session = NoteDragSession()
        session.begin(["trip", "root"])
        // However many items the drop hands over, the drag's own count decides.
        #expect(NoteDrop.decide(session.current, tokens: [session.token]) == .several(2))
        #expect(NoteDrop.decide(session.current, tokens: [session.token, session.token]) == .several(2))
        let rig = rig()
        await rig.model.start()
        await rig.model.drop(.several(2), on: "Work")
        #expect(rig.store.log.isEmpty)
        #expect(rig.model.notice?.kind == .warning)
    }

    @Test func undoReturnsANoteTheListNoLongerHolds() async {
        let rig = rig()
        await rig.model.start()
        await rig.model.showScope(.loose)
        // The note leaves the list it was moved from, and Undo still knows its source.
        await rig.model.moveNote("root", to: "Work")
        #expect(rig.model.notes.isEmpty)
        await rig.model.undoLast()
        #expect(rig.store.notes["root"]?.meta.path == "Note root.md")
    }

    @Test func aNoteOutsideTheListIsUndoneToItsOwnFolder() async {
        let rig = rig()
        await rig.model.start()
        await rig.model.showScope(.loose)
        await rig.model.moveNote("trip", to: "Work")
        guard case .move(_, let from)? = rig.model.notice?.undo else {
            Issue.record("no Undo")
            return
        }
        #expect(from == "Travel")
        await rig.model.undoLast()
        #expect(rig.store.notes["trip"]?.meta.path == "Travel/Packing list.md")
    }

    @Test func anUnreadableSourceStopsTheMove() async {
        let rig = rig()
        await rig.model.start()
        rig.store.broken.insert("read")
        await rig.model.moveNote("trip", to: "Work")
        #expect(rig.store.log.isEmpty)
        #expect(rig.model.notice?.kind == .error)
        #expect(rig.model.notice?.undo == nil)
    }

    @Test func aListFailureAfterTheMoveIsToldAndUndoStays() async {
        let rig = rig()
        await rig.model.start()
        await rig.model.openNote("trip")
        rig.store.broken.insert("search")
        await rig.model.moveNote("trip", to: "Work")
        #expect(rig.model.notice?.kind == .error)
        #expect(rig.model.notice?.message.contains("list could not be refreshed") == true)
        #expect(rig.model.openPath == "Work/Packing list.md")
        #expect(rig.model.notes.first { $0.meta.id == "trip" }?.meta.path == "Work/Packing list.md")
        rig.store.broken.remove("search")
        await rig.model.undoLast()
        #expect(rig.model.openPath == "Travel/Packing list.md")
        #expect(rig.model.openID == "trip")
    }

    @Test func aBlockedUndoCanBeTriedAgain() async {
        let rig = rig()
        await rig.model.start()
        await rig.model.moveNote("trip", to: "Work")
        rig.store.failing.insert("move")
        await rig.model.undoLast()
        #expect(rig.store.notes["trip"]?.meta.path == "Work/Packing list.md")
        #expect(rig.model.notice?.kind == .error)
        #expect(rig.model.notice?.undo != nil)
        await rig.model.undoLast()
        #expect(rig.store.notes["trip"]?.meta.path == "Travel/Packing list.md")
    }

    @Test func aFailedSaveKeepsTheUndoAndTheTypedText() async {
        let rig = rig()
        await rig.model.start()
        await rig.model.openNote("trip")
        await rig.model.moveNote("trip", to: "Work")
        rig.page.type("Unsaved words")
        rig.store.broken.insert("save")
        await rig.model.undoLast()
        #expect(rig.model.openPath == "Work/Packing list.md")
        #expect(rig.page.text.hasSuffix("Unsaved words"))
        #expect(rig.model.notice?.undo != nil)
        rig.store.broken.remove("save")
        await rig.model.undoLast()
        #expect(rig.model.openPath == "Travel/Packing list.md")
        #expect(rig.store.notes["trip"]?.text.hasSuffix("Unsaved words") == true)
    }

    @Test func undoLeavesANoteThatWasMovedSince() async {
        let rig = rig()
        await rig.model.start()
        await rig.model.moveNote("trip", to: "Work")
        rig.store.moveOutside("trip", to: "Elsewhere/Packing list.md")
        await rig.model.undoLast()
        #expect(rig.store.notes["trip"]?.meta.path == "Elsewhere/Packing list.md")
        #expect(rig.model.notice?.kind == .warning)
    }

    @Test func aConflictBeforeTheMoveLeavesBothWhereTheyAre() async {
        let rig = rig()
        await rig.model.start()
        await rig.model.openNote("trip")
        rig.page.type("Mine")
        rig.store.changeOutside("trip", text: "---\nid: trip\n---\nTheirs\n")
        await rig.model.moveNote("trip", to: "Work")
        #expect(rig.store.notes["trip"]?.meta.path == "Travel/Packing list.md")
        #expect(!rig.store.log.contains("move"))
        #expect(rig.model.openID != "trip")
        #expect(rig.model.notice?.kind == .warning)
        #expect(rig.model.notice?.message.contains("Nothing was moved.") == true)
    }

    @Test func bookGroupingGivesWayInsideABookAndReturns() {
        #expect(ListGrouping.book.effective(inBook: true) == .date)
        #expect(ListGrouping.book.effective(inBook: false) == .book)
        #expect(ListGrouping.binder.effective(inBook: true) == .binder)
    }

    @Test func showingABooksFolderShowsTheBook() async {
        let rig = rig()
        await rig.model.start()
        await rig.model.createBook(named: "Japan", under: "Travel")
        await rig.model.jumpToContainer("Travel/Japan")
        #expect(rig.model.scope == .book("Travel/Japan"))
        await rig.model.jumpToContainer("Travel")
        #expect(rig.model.scope == .binder("Travel"))
    }
}
