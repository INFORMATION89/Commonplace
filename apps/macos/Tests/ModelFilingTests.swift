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
        let roles = LibraryRoles(roles: ["Travel": .binder, "Travel/Japan": .book, "../out": .book, ".hidden": .binder])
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
}
