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
        rig.store.roles = try LibraryRoles(roles: ["Travel": .binder, "Travel/Japan": .book, "Work": .binder])
            .text()
        rig.store.library = LooksFile(
            text:
                #"{"books":{"b1":{"path":"Travel/Japan","symbol":"airplane"}},"order":{"":["Travel","Work"],"Travel":["Japan"]},"binders":{"Travel":{"color":"wada-carmine"}},"format":1,"extra":true}"#
                + "\n",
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
        let library = try #require(
            try JSONSerialization.jsonObject(with: Data(rig.store.library.text.utf8)) as? [String: Any])
        let books = try #require(library["books"] as? [String: [String: Any]])
        #expect(books["b1"]?["path"] as? String == "Work/Japan")
        #expect(books["b1"]?["symbol"] as? String == "airplane")
        // The old list is left as it is: a name with no folder is ignored, and Undo finds its place again.
        #expect((library["order"] as? [String: [String]])?["Travel"] == ["Japan"])
        #expect(library["extra"] as? Bool == true)
        #expect(rig.store.pendingMove == nil)
        #expect(rig.model.notice?.undo == .folder(path: "Work/Japan", toParent: "Travel", name: "Japan"))
    }

    @Test func renamingKeepsTheParentAndTheOrderAndColorFollow() async throws {
        let rig = try rig()
        await rig.model.start()
        #expect(await rig.model.moveContainer("Travel", toParent: "", as: "Trips"))
        let library = try #require(
            try JSONSerialization.jsonObject(with: Data(rig.store.library.text.utf8)) as? [String: Any])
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
        rig.model.claim = { _ in
            Notice(kind: .error, title: "Check what you typed in Quick Sticky", message: "")
        }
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
        for name in ["Alpha", "Beta", "Gamma"] {
            rig.store.add(name, title: name, in: name, text: "---\nid: \(name)\n---\n")
        }
        rig.store.roles = try LibraryRoles(roles: ["Alpha": .binder, "Beta": .binder, "Gamma": .binder])
            .text()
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

@MainActor
struct FolderMoveSafetyTests {
    private func rig() throws -> Rig {
        let rig = Rig()
        rig.store.add("trip", title: "Packing list", in: "Travel/Japan", text: "---\nid: trip\n---\nSocks\n")
        rig.store.roles = try LibraryRoles(roles: ["Travel": .binder, "Travel/Japan": .book]).text()
        return rig
    }

    @Test func aLibraryThatCannotBeListedRefusesTheMove() async throws {
        let rig = try rig()
        await rig.model.start()
        rig.store.failing.insert("search")
        #expect(await rig.model.moveContainer("Travel", toParent: "", as: "Trips") == false)
        #expect(rig.store.notes["trip"]?.meta.path == "Travel/Japan/Packing list.md")
        #expect(rig.store.pendingMove == nil)
    }

    @Test func aStaleLabelAtTheDestinationNeverBeatsTheFolderThatArrived() throws {
        let text =
            #"{"books":{"old":{"path":"Work/Japan","symbol":"star"},"new":{"path":"Travel/Japan","symbol":"airplane"}},"binders":{"Work/Japan":{"color":"wada-olive-green"},"Travel/Japan":{"color":"wada-carmine"}},"order":{"Work/Japan":["Stale"],"Travel/Japan":["Fresh"]},"format":1}"#
        for _ in 0..<20 {
            let moved = try LibraryDetails.text(text, folderFrom: "Travel/Japan", to: "Work/Japan")
            let details = LibraryDetails(text: moved)
            #expect(details["Work/Japan"].symbol == "airplane")
            #expect(details.binderColors["Work/Japan"] == "wada-carmine")
            #expect(details.order["Work/Japan"] == ["Fresh"])
            // Repeating it changes nothing.
            #expect(try LibraryDetails.text(moved, folderFrom: "Travel/Japan", to: "Work/Japan") == moved)
        }
    }

    @Test func aStaleRoleAtTheDestinationNeverBeatsTheFolderThatArrived() throws {
        let roles = LibraryRoles(roles: ["Travel/Japan": .book, "Work/Japan": .binder, "Work": .binder])
        for _ in 0..<20 {
            #expect(roles.following(from: "Travel/Japan", to: "Work/Japan").isBook("Work/Japan"))
        }
    }

    @Test func anUnreadableOrUnsafeRecordIsKeptBlocksMovesAndCanBeForgotten() async throws {
        for record in ["not json", PendingMove(from: "../x", to: "Y").text()] {
            let rig = try rig()
            rig.store.pendingMove = record
            await rig.model.start()
            #expect(rig.store.pendingMove == record)
            #expect(rig.model.hasUnfinishedMove)
            #expect(await rig.model.moveContainer("Travel", toParent: "", as: "Trips") == false)
            await rig.model.forgetUnfinishedMove()
            #expect(rig.store.pendingMove == nil)
            #expect(!rig.model.hasUnfinishedMove)
            #expect(await rig.model.moveContainer("Travel", toParent: "", as: "Trips"))
        }
    }

    @Test func aRecordThatCannotBeRemovedIsNotReportedFinished() async throws {
        let rig = try rig()
        await rig.model.start()
        rig.store.failing.insert("savePendingMove")
        // The record is written first (that call fails), so nothing moves.
        #expect(await rig.model.moveContainer("Travel", toParent: "", as: "Trips") == false)
        #expect(rig.store.notes["trip"]?.meta.path == "Travel/Japan/Packing list.md")
    }

    @Test func aChangeOfCapitalsIsFinishedNextLaunchNotLeftUnclear() async throws {
        let rig = Rig()
        rig.store.add("a", title: "A", in: "work", text: "---\nid: a\n---\n")
        rig.store.roles = try LibraryRoles(roles: ["work": .binder]).text()
        await rig.model.start()
        rig.store.failing.insert("saveRoles")
        #expect(await rig.model.moveContainer("work", toParent: "", as: "Work"))
        let next = Rig(store: rig.store)
        await next.model.start()
        #expect(rig.store.pendingMove == nil)
        #expect(next.model.roles["Work"] == .binder)
    }

    @Test func aRolesFileChangedMeanwhileIsAppliedAgainNotOverwritten() async throws {
        let rig = try rig()
        await rig.model.start()
        // Another program adds a binder after the app last read the file.
        rig.store.roles = try LibraryRoles(roles: [
            "Travel": .binder, "Travel/Japan": .book, "Extra": .binder,
        ]).text()
        #expect(await rig.model.moveContainer("Travel", toParent: "", as: "Trips"))
        #expect(rig.model.roles["Extra"] == .binder)
        #expect(rig.model.roles["Trips"] == .binder)
    }
}

@MainActor
struct FolderMoveReviewTests {
    private func rig() throws -> Rig {
        let rig = Rig()
        rig.store.add("trip", title: "Packing list", in: "Travel/Japan", text: "---\nid: trip\n---\nSocks\n")
        rig.store.roles = try LibraryRoles(roles: ["Travel": .binder, "Travel/Japan": .book]).text()
        return rig
    }

    @Test func aListingThatFailsIsNeitherYesNorNo() async throws {
        let rig = try rig()
        await rig.model.start()
        rig.store.parentsFailing = [""]
        #expect(await rig.model.moveContainer("Travel", toParent: "", as: "Trips") == false)
        #expect(rig.store.notes["trip"]?.meta.path == "Travel/Japan/Packing list.md")
        #expect(rig.store.pendingMove == nil)
    }

    @Test func aRecordIsKeptWhenTheListingFailsAtLaunch() async throws {
        let rig = try rig()
        rig.store.pendingMove = PendingMove(from: "Travel/Japan", to: "Work/Japan").text()
        rig.store.parentsFailing = ["Travel"]
        await rig.model.start()
        #expect(rig.store.pendingMove != nil)
        #expect(rig.model.hasUnfinishedMove)
        #expect(rig.model.roles.isBook("Travel/Japan"))
    }

    @Test func anEmptyBinderThatIsOnlyARoleCanBeRenamedMovedIntoAndNotReplaced() async throws {
        let rig = try rig()
        rig.store.roles = try LibraryRoles(roles: [
            "Travel": .binder, "Travel/Japan": .book, "Empty": .binder, "Other": .binder,
        ]).text()
        await rig.model.start()
        // As the source: renamed though no folder exists yet.
        #expect(await rig.model.moveContainer("Empty", toParent: "", as: "Void"))
        #expect(rig.model.roles["Void"] == .binder)
        // As the parent: a folder moves into it.
        #expect(await rig.model.moveContainer("Travel/Japan", toParent: "Other", as: "Japan"))
        #expect(rig.store.notes["trip"]?.meta.path == "Other/Japan/Packing list.md")
        // As the destination: a name held only by a role is taken, and nothing is replaced.
        rig.store.roles = try LibraryRoles(roles: [
            "Other": .binder, "Other/Japan": .book, "Ghost": .binder, "Travel": .binder,
        ]).text()
        await rig.model.start()
        #expect(await rig.model.moveContainer("Travel", toParent: "", as: "Ghost") == false)
        #expect(rig.model.roles["Ghost"] == .binder)
    }

    @Test func labelsLeftAtAFreeDestinationAreClearedBeforeTheFolderMoves() throws {
        let text =
            #"{"books":{"old":{"path":"Work/Japan","symbol":"star"},"keep":{"path":"Work","symbol":"x"}},"binders":{"Work/Japan":{"color":"wada-olive-green"},"Work":{"color":"c"}},"order":{"Work/Japan":["Stale"],"Work":["Japan"]},"format":1}"#
        let cleared = LibraryDetails(text: try LibraryDetails.text(text, clearingBelow: "Work/Japan"))
        #expect(cleared.binderColors["Work/Japan"] == nil)
        #expect(cleared.order["Work/Japan"] == nil)
        #expect(cleared["Work/Japan"] == BookAppearance())
        // What is not at or below the place stays.
        #expect(cleared.binderColors["Work"] == "c")
        #expect(cleared.order["Work"] == ["Japan"])
        #expect(cleared["Work"] != BookAppearance())
    }

    @Test func aCrashAfterTheMoveCannotBringStaleLabelsBackOntoTheArrivedFolder() async throws {
        let rig = try rig()
        rig.store.library = LooksFile(
            text: #"{"binders":{"Work/Japan":{"color":"stale"}},"order":{"Work/Japan":["Old"]},"format":1}"#
                + "\n", hash: "h")
        rig.store.add("w", title: "W", in: "Work", text: "---\nid: w\n---\n")
        await rig.model.start()
        rig.store.failing.insert("saveRoles")  // the labels step after the move fails: the record is kept
        #expect(await rig.model.moveContainer("Travel/Japan", toParent: "Work", as: "Japan"))
        #expect(rig.model.hasUnfinishedMove)
        // The stale labels were removed before the folder moved, so finishing later finds none to keep.
        let text = rig.store.library.text
        #expect(!text.contains("stale"))
        #expect(!text.contains("Old"))
        rig.store.failing.remove("saveRoles")
        await rig.model.finishUnfinishedMove()
        #expect(rig.model.roles.isBook("Work/Japan"))
        #expect(rig.model.details.binderColors["Work/Japan"] == nil)
    }

    @Test func aRenameKeepsItsPlaceAndNeverListsANameTwice() throws {
        let text = #"{"order":{"":["New","Old","B"]},"format":1}"#
        let moved = try LibraryDetails.text(text, folderFrom: "Old", to: "New")
        #expect(LibraryDetails(text: moved).order[""] == ["New", "B"])
    }

    @Test func undoPutsAFolderBackInItsPlaceInLine() async throws {
        let rig = try rig()
        rig.store.add("w", title: "W", in: "Work", text: "---\nid: w\n---\n")
        rig.store.library = LooksFile(
            text: #"{"order":{"Travel":["A","Japan","Z"]},"format":1}"# + "\n", hash: "h")
        rig.store.add("a", title: "A", in: "Travel/A", text: "---\nid: a\n---\n")
        await rig.model.start()
        #expect(await rig.model.moveContainer("Travel/Japan", toParent: "Work", as: "Japan"))
        await rig.model.undoLast()
        #expect(rig.model.details.order["Travel"] == ["A", "Japan", "Z"])
        #expect(rig.model.siblings(in: "Travel").prefix(2) == ["A", "Japan"])
    }

    @Test func finishingAnywayWritesTheLabelsOfAMoveWhoseFolderMoved() async throws {
        let rig = try rig()
        await rig.model.start()
        rig.store.failing.insert("saveRoles")
        #expect(await rig.model.moveContainer("Travel/Japan", toParent: "Travel", as: "Nippon"))
        #expect(rig.model.hasUnfinishedMove)
        await rig.model.finishUnfinishedMove()
        #expect(rig.model.roles.isBook("Travel/Nippon"))
        #expect(rig.store.pendingMove == nil)
        #expect(!rig.model.hasUnfinishedMove)
    }

    @Test func forgettingNeedsARecordAndClearsTheFlag() async throws {
        let rig = try rig()
        await rig.model.start()
        #expect(!rig.model.hasUnfinishedMove)
        rig.store.pendingMove = "not json"
        await rig.model.start()
        #expect(rig.model.hasUnfinishedMove)
        await rig.model.forgetUnfinishedMove()
        #expect(!rig.model.hasUnfinishedMove)
    }

    @Test func aFolderDragHasItsOwnTypeSoANoteTargetNeverReadsItAsANote() {
        #expect(FolderDragSession.type != NoteDragSession.type)
    }
}

@MainActor
struct FinishAnywayTests {
    private func rig() throws -> Rig {
        let rig = Rig()
        rig.store.add("trip", title: "Packing list", in: "Travel/Japan", text: "---\nid: trip\n---\nSocks\n")
        rig.store.roles = try LibraryRoles(roles: ["Travel": .binder, "Travel/Japan": .book]).text()
        return rig
    }

    private func rigWithRecord(to: String, exists: Bool) throws -> Rig {
        let rig = Rig()
        rig.store.add(
            "trip", title: "Packing list", in: exists ? to : "Travel/Japan",
            text: "---\nid: trip\n---\nSocks\n")
        rig.store.roles = try LibraryRoles(roles: ["Travel": .binder, "Travel/Japan": .book]).text()
        rig.store.pendingMove = PendingMove(from: "Travel/Japan", to: to).text()
        return rig
    }

    @Test func finishesOnlyWhenTheDestinationIsThere() async throws {
        let moved = try rigWithRecord(to: "Travel/Nippon", exists: true)
        await moved.model.finishUnfinishedMove()
        #expect(moved.store.pendingMove == nil)
        #expect(moved.model.roles.isBook("Travel/Nippon"))
    }

    @Test func aFolderThatNeverMovedKeepsTheRecordAndChangesNothing() async throws {
        let rig = try rigWithRecord(to: "Travel/Nippon", exists: false)
        let before = rig.store.roles
        await rig.model.finishUnfinishedMove()
        #expect(rig.store.pendingMove != nil)
        #expect(rig.store.roles == before)
    }

    @Test func aListingThatFailsKeepsTheRecordAndChangesNothing() async throws {
        let rig = try rigWithRecord(to: "Travel/Nippon", exists: true)
        let before = rig.store.roles
        rig.store.parentsFailing = ["Travel"]
        await rig.model.finishUnfinishedMove()
        #expect(rig.store.pendingMove != nil)
        #expect(rig.store.roles == before)
    }

    @Test func bothFoldersThereAreFinishedOnlyOnPurposeAndBothStayOnDisk() async throws {
        let rig = try rigWithRecord(to: "Travel/Nippon", exists: true)
        rig.store.add("other", title: "Old", in: "Travel/Japan", text: "---\nid: other\n---\n")
        let before = rig.store.roles
        #expect(
            rig.model.unfinishedMoveWithBothFolders()
                == PendingMove(from: "Travel/Japan", to: "Travel/Nippon"))
        // Without the person's say-so nothing changes.
        await rig.model.finishUnfinishedMove()
        #expect(rig.store.roles == before)
        #expect(rig.store.pendingMove != nil)
        // With it, the labels move to the new folder, and neither folder nor note is touched.
        await rig.model.finishUnfinishedMove(replacingLabelsAtOldPlace: true)
        #expect(rig.store.pendingMove == nil)
        #expect(rig.model.roles.isBook("Travel/Nippon"))
        #expect(rig.model.roles["Travel/Japan"] == nil)
        #expect(rig.store.folderState("Travel/Japan") == .yes)
        #expect(rig.store.folderState("Travel/Nippon") == .yes)
        #expect(rig.store.notes["trip"] != nil && rig.store.notes["other"] != nil)
    }

    @Test func aKeptRecordIsFinishedBeforeANewBinderIsMadeAndItsOldNameIsRefusedUntilThen() async throws {
        let rig = try rig()
        // The book has an entry, so following it is a real change that can fail.
        rig.store.library = LooksFile(
            text: #"{"books":{"b":{"path":"Travel/Japan","symbol":"star"}},"format":1}"# + "\n", hash: "h")
        await rig.model.start()
        rig.store.broken.insert("saveLibrary")
        #expect(await rig.model.moveContainer("Travel/Japan", toParent: "Travel", as: "Trips"))
        #expect(rig.model.hasUnfinishedMove)
        // The labels still cannot be written: the old name cannot be given to something new.
        let made = await rig.model.createBinder(named: "Japan", under: "Travel")
        #expect(made == nil)
        #expect(rig.model.roles.isBook("Travel/Trips") || rig.store.pendingMove != nil)
        #expect(rig.model.roles["Travel/Japan"] != .binder)
        // Once it can be written the record is finished and the name is free again.
        rig.store.broken.remove("saveLibrary")
        #expect(await rig.model.createBinder(named: "Japan", under: "Travel") == "Travel/Japan")
        #expect(rig.model.roles.isBook("Travel/Trips"))
        #expect(rig.model.roles["Travel/Japan"] == .binder)
        #expect(rig.store.pendingMove == nil)
    }

    @Test func aNameHeldByAnEmptyBinderIsTakenWhateverItsCapitals() async throws {
        let rig = try rig()
        rig.store.roles = try LibraryRoles(roles: [
            "Travel": .binder, "Travel/Japan": .book, "Ghost": .binder,
        ]).text()
        await rig.model.start()
        #expect(await rig.model.moveContainer("Travel", toParent: "", as: "ghost") == false)
        // The capitals of a folder's own name can still be changed.
        #expect(await rig.model.moveContainer("Travel", toParent: "", as: "TRAVEL"))
    }

    @Test func aChangeOfCapitalsOntoASeparateFolderIsRefusedAndNothingIsWritten() async throws {
        let rig = try self.rig()
        rig.store.add("t", title: "T", in: "TRAVEL", text: "---\nid: t\n---\n")
        rig.store.library = LooksFile(
            text: #"{"binders":{"TRAVEL":{"color":"keep"}},"order":{"TRAVEL":["X"]},"format":1}"# + "\n",
            hash: "h")
        let libraryBefore = rig.store.library.text
        let rolesBefore = rig.store.roles
        await rig.model.start()
        #expect(await rig.model.moveContainer("Travel", toParent: "", as: "TRAVEL") == false)
        #expect(rig.store.library.text == libraryBefore)
        #expect(rig.store.roles == rolesBefore)
        #expect(rig.store.pendingMove == nil)
        // A stored role of another folder at the new spelling refuses too, though no folder is there.
        let other = try self.rig()
        other.store.roles = try LibraryRoles(roles: [
            "Travel": .binder, "Travel/Japan": .book, "TRAVEL/Spare": .book,
        ]).text()
        let before = other.store.roles
        await other.model.start()
        #expect(await other.model.moveContainer("Travel", toParent: "", as: "TRAVEL") == false)
        #expect(other.store.roles == before)
        #expect(other.store.pendingMove == nil)
    }

    @Test func aRecordWhoseOldFolderCannotBeCheckedSaysSoAndChangesNothing() async throws {
        let rig = try rigWithRecord(to: "Work/Japan", exists: true)
        let before = rig.store.roles
        rig.store.parentsFailing = ["Travel"]
        await rig.model.finishUnfinishedMove()
        #expect(rig.model.notice?.message.contains("could not be checked") == true)
        #expect(rig.store.roles == before)
        #expect(rig.store.pendingMove != nil)
    }

    @Test func aNameWithTwoLikeListedNamesIsRefusedAndOneLikeNameIsFound() async throws {
        #expect(
            DiskSpelling.resolve("Cafe\u{301}", listed: ["Cafe\u{301}", "Other"]) == .name("Cafe\u{301}"))
        #expect(DiskSpelling.resolve("Café", listed: ["Cafe\u{301}"]) == .name("Cafe\u{301}"))
        #expect(DiskSpelling.resolve("work", listed: ["Work"]) == .name("Work"))
        #expect(DiskSpelling.resolve("work", listed: ["Work", "WORK"]) == .ambiguous)
        #expect(DiskSpelling.resolve("Café", listed: ["Café", "Cafe\u{301}"]) == .name("Café"))
        #expect(DiskSpelling.resolve("Gone", listed: ["Other"]) == .name("Gone"))
        let rig = try rig()
        rig.store.ambiguous = ["Travel"]
        await rig.model.start()
        #expect(await rig.model.moveContainer("Travel", toParent: "", as: "Trips") == false)
        #expect(rig.store.notes["trip"]?.meta.path == "Travel/Japan/Packing list.md")
    }

    @Test func theRealStoreSpellsAFolderAsTheDiskLists() throws {
        let folder = try Folder()
        defer { folder.remove() }
        let store = try NoteStore(paths: folder.paths)
        try FileManager.default.createDirectory(
            at: folder.paths.library.appending(path: "Work/Japan"), withIntermediateDirectories: true)
        #expect(store.diskSpelling("work/japan") == "Work/Japan")
        #expect(store.diskSpelling("Work/Japan") == "Work/Japan")
        #expect(store.diskSpelling("Elsewhere/Japan") == "Elsewhere/Japan")
        // Every part is looked for by its exact name, parents too, whatever the disk does with capitals.
        #expect(store.folderState("Work/Japan") == .yes)
        #expect(store.folderState("work/Japan") == .no)
        #expect(store.folderState("Work/japan") == .no)
        #expect(store.folderState("Work/Nowhere") == .no)
    }

}

@MainActor
struct DiskSpellingTests {
    @Test func theCoreIsGivenTheNamesAsTheDiskSpellsThem() async throws {
        let rig = Rig()
        let decomposed = "Cafe\u{301}"  // e + combining accent: equal to "Café" in Swift, different bytes
        rig.store.add("n", title: "N", in: decomposed, text: "---\nid: n\n---\n")
        rig.store.spellings = ["Café": decomposed]
        rig.store.roles = try LibraryRoles(roles: [decomposed: .binder]).text()
        await rig.model.start()
        #expect(await rig.model.moveContainer("Café", toParent: "", as: "Cafes"))
        #expect(Array(rig.store.lastMovedFrom?.utf8 ?? "".utf8) == Array(decomposed.utf8))
    }
}

/// What the device keeps by path about tasks, after a binder moves. Synthetic notes only.
@MainActor
struct FolderMoveTaskTests {
    private let line = "- [ ] Call ⏰ 2099-01-02 09:00"

    private func cleanup(_ model: NotesModel) -> AlertCleanup {
        AlertCleanup(unread: model.tasksUnread, read: model.tasksNotes, written: model.tasksWritten)
    }

    /// Snoozes and device choices are both stored under these keys, and both go through `following`.
    @Test func snoozesAndChoicesFollowTheirNotesWithAndWithoutAnId() async throws {
        let rig = Rig()
        rig.store.add("a", title: "With id", in: "Travel/Japan", text: "---\nid: a\n---\n" + line + "\n")
        rig.store.add("b", title: "Without", text: line + "\n", hasId: false)
        rig.store.notes["b"]?.meta.path = "Travel/Japan/Without.md"
        rig.store.roles = try LibraryRoles(roles: ["Travel": .binder, "Travel/Japan": .book, "Work": .binder])
            .text()
        await rig.model.start()
        await rig.model.showTasks()
        let until = Date(timeIntervalSinceNow: 3600)
        var snoozed: [String: Date] = [:]
        var choices: [String: Bool] = [:]
        for item in rig.model.tasks {
            let alert = TaskAlert.id(note: item.noteID, line: item.task.line)
            let key = TaskAlert.key(alert, path: item.path, written: rig.model.tasksWritten[item.path])
            (snoozed[key], choices[key]) = (until, false)
        }
        #expect(snoozed.count == 2)

        #expect(await rig.model.moveContainer("Travel/Japan", toParent: "Work", as: "Japan"))
        // The open Tasks view already has the new places.
        #expect(rig.model.tasks.map(\.path).allSatisfy { $0.hasPrefix("Work/Japan/") })
        let tasks = try rig.model.allTasks()
        let after = cleanup(rig.model)
        let kept = after.applicable(after.following(snoozed, tasks: tasks), tasks: tasks)
        let chosen = after.applicable(after.following(choices, tasks: tasks), tasks: tasks)
        let withId = TaskAlert.id(note: "a", line: try #require(tasks.first { $0.noteID == "a" }).task.line)
        // Without an id a note is followed while it keeps the one it has now.
        let without = TaskAlert.id(note: "b", line: try #require(tasks.first { $0.noteID == "b" }).task.line)
        #expect(kept == [withId: until, without: until])
        #expect(chosen == [withId: false, without: false])
    }

    @Test(arguments: [true, false]) func theRememberedTasksNoteIsStillUsed(hasId: Bool) async throws {
        let rig = Rig()
        rig.store.add("trip", title: "Packing list", in: "Travel/Japan", text: "---\nid: trip\n---\n")
        rig.store.roles = try LibraryRoles(roles: ["Travel": .binder, "Travel/Japan": .book, "Work": .binder])
            .text()
        // With an id it may sit inside the folder that moves; by path it is only ever the loose Tasks.md.
        if hasId {
            rig.store.add("t", title: "Tasks", in: "Travel/Japan", text: "---\nid: t\n---\n")
        } else {
            rig.store.add("t", title: "Tasks", text: "", hasId: false)
        }
        var remembered: String? = hasId ? "t" : "path:Tasks.md"
        rig.model.tasksNoteID = { remembered }
        rig.model.rememberTasksNote = { remembered = $0 }
        await rig.model.start()
        #expect(await rig.model.moveContainer("Travel/Japan", toParent: "Work", as: "Japan"))
        let count = rig.store.notes.count
        #expect(await rig.model.addTask("Buy socks") == .added)
        #expect(rig.store.notes.count == count)
        #expect(rig.store.notes["t"]?.text.contains("Buy socks #task") == true)
    }
}

// Labels stored under another capitalization than the disk's: they follow the folder, and only when no separate folder
// with the stored spelling is on the disk.
@MainActor
struct FolderSpellingTests {
    private func rig(roles: [String: LibraryRoles.Role], library: String, notes: [(String, String)]) throws
        -> Rig
    {
        let rig = Rig()
        for (id, folder) in notes { rig.store.add(id, title: id, in: folder, text: "---\nid: \(id)\n---\n") }
        rig.store.roles = try LibraryRoles(roles: roles).text()
        rig.store.library = LooksFile(text: library + "\n", hash: "h")
        return rig
    }

    private func library(_ rig: Rig) throws -> [String: Any] {
        try #require(
            try JSONSerialization.jsonObject(with: Data(rig.store.library.text.utf8)) as? [String: Any])
    }

    private let lowercase =
        #"{"books":{"b1":{"path":"travel/Japan","symbol":"airplane"}},"binders":{"travel":{"color":"wada-carmine"}},"order":{"":["travel"],"travel":["Japan"]},"format":1}"#

    @Test func labelsStoredInlowercaseFollowTheFolderThatTheDiskSpellsWithACapital() async throws {
        let rig = try rig(
            roles: ["travel": .binder, "travel/Japan": .book], library: lowercase,
            notes: [("n", "Travel/Japan")])
        await rig.model.start()
        await rig.model.showScope(.book("travel/Japan"))
        #expect(await rig.model.moveContainer("Travel", toParent: "", as: "Trips"))
        #expect(rig.model.roles["Trips"] == .binder)
        #expect(rig.model.roles.isBook("Trips/Japan"))
        #expect(rig.model.roles["travel"] == nil && rig.model.roles["travel/Japan"] == nil)
        let file = try library(rig)
        #expect((file["binders"] as? [String: Any])?.keys.sorted() == ["Trips"])
        #expect(((file["books"] as? [String: [String: Any]])?["b1"]?["path"] as? String) == "Trips/Japan")
        let order = file["order"] as? [String: [String]]
        #expect(order?["Trips"] == ["Japan"])
        #expect(order?[""] == ["Trips"])
        #expect(rig.model.scope == .book("Trips/Japan"))
        // Undo goes back on one spelling.
        await rig.model.undoLast()
        #expect(rig.store.notes["n"]?.meta.path == "Travel/Japan/n.md")
        #expect(rig.model.roles["Travel"] == .binder)
        #expect(rig.model.roles.isBook("Travel/Japan"))
    }

    @Test func aDifferentlySpelledParentIsMatchedToo() async throws {
        let rig = try rig(
            roles: ["travel": .binder, "travel/Japan": .book, "Work": .binder], library: lowercase,
            notes: [("n", "Travel/Japan")])
        await rig.model.start()
        #expect(await rig.model.moveContainer("Travel/Japan", toParent: "Work", as: "Japan"))
        #expect(rig.model.roles.isBook("Work/Japan"))
        #expect(rig.model.roles["travel/Japan"] == nil)
        #expect(
            ((try library(rig)["books"] as? [String: [String: Any]])?["b1"]?["path"] as? String)
                == "Work/Japan")
    }

    @Test func twoRealFoldersKeepTheirOwnLabelsByteForByte() async throws {
        let rig = try rig(
            roles: ["travel": .binder, "Travel": .binder],
            library: #"{"binders":{"travel":{"color":"keep-me"},"Travel":{"color":"mine"}},"format":1}"#,
            notes: [("a", "travel"), ("b", "Travel")])
        await rig.model.start()
        #expect(await rig.model.moveContainer("Travel", toParent: "", as: "Trips"))
        #expect(rig.model.roles["travel"] == .binder)
        let colors = try library(rig)["binders"] as? [String: [String: String]]
        #expect(colors?["travel"]?["color"] == "keep-me")
        #expect(colors?["Trips"]?["color"] == "mine")
        #expect(rig.store.notes["a"]?.meta.path == "travel/a.md")
    }

    @Test func aSpellingThatCannotBeCheckedRefusesAndWritesNothing() async throws {
        let rig = try rig(
            roles: ["work": .binder, "work/travel": .book, "Work": .binder, "Work/Travel": .book],
            library: #"{"binders":{"work/travel":{"color":"a"}},"format":1}"#, notes: [("n", "Work/Travel")])
        rig.store.roles = try LibraryRoles(roles: [
            "work/travel": .book, "Work/Travel": .book, "work": .binder, "Work": .binder,
        ]).text()
        await rig.model.start()
        let (roles, library) = (rig.store.roles, rig.store.library.text)
        rig.store.parentsFailing = ["work"]
        #expect(await rig.model.moveContainer("Work/Travel", toParent: "", as: "Trips") == false)
        #expect(rig.store.roles == roles)
        #expect(rig.store.library.text == library)
        #expect(rig.store.pendingMove == nil)
    }

    @Test func labelsUnderBothSpellingsKeepTheDisksAndLeaveTheOtherWhereItIs() async throws {
        let rig = try rig(
            roles: ["travel": .binder, "Travel": .binder],
            library: #"{"binders":{"travel":{"color":"other"},"Travel":{"color":"disk"}},"format":1}"#,
            notes: [("n", "Travel/x")])
        await rig.model.start()
        #expect(await rig.model.moveContainer("Travel", toParent: "", as: "Trips"))
        let colors = try library(rig)["binders"] as? [String: [String: String]]
        #expect(colors?["Trips"]?["color"] == "disk")
        #expect(colors?["travel"]?["color"] == "other")
        #expect(rig.model.roles["travel"] == .binder)
    }

    @Test func aMoveThatFailsAfterTheLabelStepLeavesTheLabelsOnTheDisksSpelling() async throws {
        let rig = try rig(
            roles: ["travel": .binder, "travel/Japan": .book], library: lowercase,
            notes: [("n", "Travel/Japan")])
        await rig.model.start()
        rig.store.failing.insert("moveFolder")
        #expect(await rig.model.moveContainer("Travel", toParent: "", as: "Trips") == false)
        #expect(rig.model.roles["Travel"] == .binder)
        #expect(rig.model.roles.isBook("Travel/Japan"))
        #expect(rig.model.roles["travel"] == nil)
        #expect(rig.store.pendingMove == nil)
        // Everything still works on that one spelling.
        #expect(await rig.model.moveContainer("Travel", toParent: "", as: "Trips"))
        #expect(rig.model.roles.isBook("Trips/Japan"))
    }
}
