import CommonplaceCore
import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

// Moving and renaming binders and books: the folder, its labels, and a move that is interrupted.

@MainActor
struct FolderMoveTests {
    private func rig() throws -> Rig {
        let rig = Rig()
        rig.store.add("trip", title: "Packing list", in: "Travel/Japan", text: "---\nid: trip\n---\nSocks\n")
        rig.store.roles = try LibraryRoles(roles: ["Travel": .binder, "Travel/Japan": .book, "Work": .binder]).text()
        rig.store.library = LooksFile(
            text: #"{"books":{"b1":{"path":"Travel/Japan","symbol":"airplane"}},"order":{"":["Travel","Work"],"Travel":["Japan"]},"binders":{"Travel":{"color":"wada-carmine"}},"format":1,"extra":true}"# + "\n",
            hash: "h")
        return rig
    }

    @Test func theFolderAndEveryLabelFollowIt() async throws {
        let rig = try rig()
        await rig.model.start()
        let moved = await rig.model.moveContainer("Travel/Japan", toParent: "Work", as: "Japan")
        #expect(moved)
        #expect(rig.store.notes["trip"]?.meta.path == "Work/Japan/Packing list.md")
        #expect(rig.model.roles.isBook("Work/Japan"))
        #expect(rig.model.roles["Travel/Japan"] == nil)
        let library = try #require(try JSONSerialization.jsonObject(with: Data(rig.store.library.text.utf8)) as? [String: Any])
        let books = try #require(library["books"] as? [String: [String: Any]])
        #expect(books["b1"]?["path"] as? String == "Work/Japan")
        #expect(books["b1"]?["symbol"] as? String == "airplane")
        #expect((library["order"] as? [String: [String]])?["Travel"] == [])
        #expect(library["extra"] as? Bool == true)
        #expect(rig.store.pendingMove == nil)
        #expect(rig.model.notice?.undo == .folder(path: "Work/Japan", toParent: "Travel", name: "Japan"))
    }

    @Test func renamingKeepsTheParentAndTheOrderAndColorFollow() async throws {
        let rig = try rig()
        await rig.model.start()
        #expect(await rig.model.moveContainer("Travel", toParent: "", as: "Trips"))
        let library = try #require(try JSONSerialization.jsonObject(with: Data(rig.store.library.text.utf8)) as? [String: Any])
        #expect((library["order"] as? [String: [String]])?[""] == ["Trips", "Work"])
        #expect((library["order"] as? [String: [String]])?["Trips"] == ["Japan"])
        #expect(((library["binders"] as? [String: [String: String]])?["Trips"])?["color"] == "wada-carmine")
        #expect(rig.model.roles["Trips"] == .binder)
        #expect(rig.model.roles.isBook("Trips/Japan"))
    }

    @Test func undoMovesItBack() async throws {
        let rig = try rig()
        await rig.model.start()
        await rig.model.moveContainer("Travel/Japan", toParent: "Work", as: "Japan")
        await rig.model.undoLast()
        #expect(rig.store.notes["trip"]?.meta.path == "Travel/Japan/Packing list.md")
        #expect(rig.model.roles.isBook("Travel/Japan"))
    }

    @Test func aTakenNameOrACycleChangesNothing() async throws {
        let rig = try rig()
        rig.store.add("w", title: "W", in: "Work/Japan", text: "---\nid: w\n---\n")
        await rig.model.start()
        #expect(await rig.model.moveContainer("Travel/Japan", toParent: "Work", as: "Japan") == false)
        #expect(await rig.model.moveContainer("Travel", toParent: "Travel/Japan", as: "Travel") == false)
        #expect(rig.store.notes["trip"]?.meta.path == "Travel/Japan/Packing list.md")
        #expect(rig.store.pendingMove == nil)
        #expect(rig.model.roles.isBook("Travel/Japan"))
    }

    @Test func aUnreadableLabelFileStopsTheMoveBeforeAnythingMoves() async throws {
        let rig = try rig()
        rig.store.library = LooksFile(text: "{ damaged", hash: "h")
        await rig.model.start()
        #expect(await rig.model.moveContainer("Travel/Japan", toParent: "Work", as: "Japan") == false)
        #expect(rig.store.notes["trip"]?.meta.path == "Travel/Japan/Packing list.md")
    }

    @Test func aFailedFolderMoveLeavesNoRecordAndNothingChanged() async throws {
        let rig = try rig()
        await rig.model.start()
        rig.store.failing.insert("moveFolder")
        #expect(await rig.model.moveContainer("Travel/Japan", toParent: "Work", as: "Japan") == false)
        #expect(rig.store.pendingMove == nil)
        #expect(rig.store.notes["trip"]?.meta.path == "Travel/Japan/Packing list.md")
    }

    @Test func aFailureBetweenTheMoveAndTheLabelsIsFinishedNextLaunch() async throws {
        let rig = try rig()
        await rig.model.start()
        // The folder moves, then the labels cannot be written.
        rig.store.failing.insert("saveRoles")
        #expect(await rig.model.moveContainer("Travel/Japan", toParent: "Work", as: "Japan"))
        #expect(rig.store.pendingMove != nil)
        #expect(rig.model.unfinishedMove != nil)
        #expect(rig.model.notice?.kind == .warning)
        // Next launch: a new model on the same library decides from the folders alone.
        let next = Rig(store: rig.store)
        await next.model.start()
        #expect(rig.store.pendingMove == nil)
        #expect(next.model.roles.isBook("Work/Japan"))
        #expect(next.model.roles["Travel/Japan"] == nil)
    }

    @Test func aRecordForAMoveThatNeverHappenedIsDropped() async throws {
        let rig = try rig()
        rig.store.pendingMove = PendingMove(from: "Travel/Japan", to: "Work/Japan").text()
        await rig.model.start()
        #expect(rig.store.pendingMove == nil)
        #expect(rig.model.roles.isBook("Travel/Japan"))
    }

    @Test func aRecordThatCannotBeDecidedIsKeptAndBlocksMoves() async throws {
        let rig = try rig()
        rig.store.add("w", title: "W", in: "Work/Japan", text: "---\nid: w\n---\n")
        rig.store.pendingMove = PendingMove(from: "Travel/Japan", to: "Work/Japan").text()
        await rig.model.start()
        #expect(rig.store.pendingMove != nil)
        #expect(rig.model.notice?.kind == .warning)
        #expect(await rig.model.moveContainer("Work", toParent: "", as: "Jobs") == false)
        #expect(rig.store.notes["w"]?.meta.path == "Work/Japan/W.md")
    }

    @Test func theOpenNoteInsideIsSavedFirstAndKeepsItsPlaceAfterward() async throws {
        let rig = try rig()
        await rig.model.start()
        await rig.model.openNote("trip")
        rig.page.type("Socks and shoes\n")
        #expect(await rig.model.moveContainer("Travel", toParent: "", as: "Trips"))
        #expect(rig.store.notes["trip"]?.text.contains("Socks and shoes") == true)
        #expect(rig.model.openID == "trip")
        #expect(rig.model.notes.first { $0.meta.id == "trip" }?.meta.path.hasPrefix("Trips/") == true)
    }

    @Test func anEditorThatWillNotLetGoRefusesTheMove() async throws {
        let rig = try rig()
        await rig.model.start()
        rig.model.claim = { _ in Notice(kind: .error, title: "Check what you typed in Quick Sticky", message: "") }
        #expect(await rig.model.moveContainer("Travel", toParent: "", as: "Trips") == false)
        #expect(rig.store.notes["trip"]?.meta.path == "Travel/Japan/Packing list.md")
        #expect(rig.store.pendingMove == nil)
    }

    @Test func browsingAndHistoryFollowTheFolder() async throws {
        let rig = try rig()
        await rig.model.start()
        await rig.model.showScope(.book("Travel/Japan"))
        await rig.model.moveContainer("Travel", toParent: "", as: "Trips")
        #expect(rig.model.scope == .book("Trips/Japan"))
    }

    @Test func labelRewritingIsRepeatable() throws {
        let text = #"{"books":{"b":{"path":"A/B"}},"order":{"A":["B","C"]},"format":1}"#
        let once = try LibraryDetails.text(text, folderFrom: "A/B", to: "X/B")
        #expect(try LibraryDetails.text(once, folderFrom: "A/B", to: "X/B") == once)
        #expect(try LibraryDetails.text(#"{"format":1}"#, folderFrom: "A", to: "B") == #"{"format":1}"#)
    }
}

@MainActor
struct SiblingOrderTests {
    private func rig() throws -> Rig {
        let rig = Rig()
        for name in ["Alpha", "Beta", "Gamma"] { rig.store.add(name, title: name, in: name, text: "---\nid: \(name)\n---\n") }
        rig.store.roles = try LibraryRoles(roles: ["Alpha": .binder, "Beta": .binder, "Gamma": .binder]).text()
        return rig
    }

    @Test func untilSavedTheOrderIsAlphabeticalAndMovingUpOrDownSavesIt() async throws {
        let rig = try rig()
        await rig.model.start()
        #expect(rig.model.siblings(in: "") == ["Alpha", "Beta", "Gamma"])
        #expect(!rig.model.canMoveSibling("Alpha", by: -1))
        await rig.model.moveSibling("Gamma", by: -1)
        #expect(rig.model.siblings(in: "") == ["Alpha", "Gamma", "Beta"])
        // A new binder not in the saved list goes after it, not in between.
        rig.store.add("D", title: "D", in: "Aardvark", text: "---\nid: D\n---\n")
        await rig.model.showScope(.all)
        #expect(rig.model.siblings(in: "").prefix(3) == ["Alpha", "Gamma", "Beta"])
    }

    @Test func aFailedSaveLeavesTheOrderAlone() async throws {
        let rig = try rig()
        await rig.model.start()
        rig.store.failing.insert("saveLibrary")
        await rig.model.moveSibling("Beta", by: 1)
        #expect(rig.model.siblings(in: "") == ["Alpha", "Beta", "Gamma"])
        #expect(rig.model.notice?.kind == .error)
    }

    @Test func aBinderColorIsKeptByPathAndAutomaticRemovesIt() async throws {
        let rig = try rig()
        await rig.model.start()
        #expect(await rig.model.setBinderColor("wada-carmine", binder: "Alpha"))
        #expect(rig.model.details.binderColors["Alpha"] == "wada-carmine")
        #expect(await rig.model.setBinderColor(nil, binder: "Alpha"))
        #expect(rig.model.details.binderColors["Alpha"] == nil)
    }
}

struct FolderDropTests {
    @Test func aFolderIsWelcomeOnlyWhereItCouldGo() {
        #expect(FolderDrop.welcomes("A/B", on: "C", destinationIsBook: false))
        #expect(FolderDrop.welcomes("A/B", on: "", destinationIsBook: false))
        // Not onto a book, itself, something inside it, or the place it is in already.
        #expect(!FolderDrop.welcomes("A/B", on: "C", destinationIsBook: true))
        #expect(!FolderDrop.welcomes("A/B", on: "A/B", destinationIsBook: false))
        #expect(!FolderDrop.welcomes("A/B", on: "A/B/C", destinationIsBook: false))
        #expect(!FolderDrop.welcomes("A/B", on: "A", destinationIsBook: false))
        #expect(!FolderDrop.welcomes("A", on: "", destinationIsBook: false))
        #expect(!FolderDrop.welcomes(nil, on: "C", destinationIsBook: false))
    }
}
