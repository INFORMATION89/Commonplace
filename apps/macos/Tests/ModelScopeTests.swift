import CommonplaceCore
import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

// The list's places: the whole library, a binder, the loose notes.

@MainActor
struct ModelScopeTests {
    private func rigWithFolders() -> Rig {
        let rig = Rig()
        rig.note("root")
        rig.store.add("work", title: "Work note", in: "Work", text: "---\nid: work\n---\nBudget\n")
        rig.store.add("trip", title: "Trip note", in: "Work/Trips", text: "---\nid: trip\n---\nPacking\n")
        rig.store.add("home", title: "Home note", in: "Personal", text: "---\nid: home\n---\nGroceries\n")
        return rig
    }

    @Test func aBinderHoldsItsOwnNotesAndTheOnesUnderIt() async {
        let rig = rigWithFolders()
        await rig.model.start()
        await rig.model.showScope(.binder("Work"))
        #expect(rig.model.notes.map(\.meta.id).sorted() == ["trip", "work"])
        #expect(rig.model.placeTitle == "Work")
        // A nested binder holds only what is under it.
        await rig.model.showScope(.binder("Work/Trips"))
        #expect(rig.model.notes.map(\.meta.id) == ["trip"])
        #expect(rig.model.placeTitle == "Trips")
    }

    @Test func looseNotesAreTheOnesOutsideEveryBinder() async {
        let rig = rigWithFolders()
        await rig.model.start()
        await rig.model.showScope(.loose)
        #expect(rig.model.notes.map(\.meta.id) == ["root"])
        #expect(rig.model.placeTitle == "Loose Notes")
    }

    @Test func bindersListEveryFolderAndItsParents() async {
        let rig = rigWithFolders()
        await rig.model.start()
        #expect(rig.model.binders == ["Personal", "Work", "Work/Trips"])
        // A search does not empty the sidebar's binders.
        rig.model.search("Packing")
        await rig.clock.advance(AppConfig.searchPause)
        await rig.model.idle()
        #expect(rig.model.notes.map(\.meta.id) == ["trip"])
        #expect(rig.model.binders == ["Personal", "Work", "Work/Trips"])
    }

    @Test func aSearchStaysInsideTheBinder() async {
        let rig = rigWithFolders()
        await rig.model.start()
        await rig.model.showScope(.binder("Work"))
        rig.model.search("Groceries")
        await rig.clock.advance(AppConfig.searchPause)
        await rig.model.idle()
        #expect(rig.model.notes.isEmpty)
        rig.model.search("Packing")
        await rig.clock.advance(AppConfig.searchPause)
        await rig.model.idle()
        #expect(rig.model.notes.map(\.meta.id) == ["trip"])
    }

    @Test func aNewNoteLeavesTheBinderScope() async {
        let rig = rigWithFolders()
        await rig.model.start()
        await rig.model.showScope(.binder("Work"))
        await rig.model.newNote()
        // New notes are made in the library's root, so the whole library is shown again.
        #expect(rig.model.scope == .all)
        #expect(rig.model.notes.count == 5)
    }
}

extension ModelScopeTests {
    @Test func aSearchStaysInItsPlaceUntilEveryNoteIsAskedFor() async {
        let rig = Rig()
        rig.store.add("japan", title: "Packing list", in: "Travel/Japan", text: "---\nid: japan\n---\ncharger\n")
        rig.store.add("work", title: "Packing list", in: "Work/Japan", text: "---\nid: work\n---\ncharger\n")
        await rig.model.start()
        await rig.model.showScope(.binder("Travel"))
        await rig.model.setIncludesNested(false)
        #expect(!rig.model.offersSearchScope)
        rig.model.search("charger")
        await rig.model.refresh()
        // Browsing shows Travel's own notes only; a search reaches inside.
        #expect(rig.model.notes.map(\.meta.id) == ["japan"])
        #expect(rig.model.offersSearchScope && rig.model.searchPlaceTitle == "Travel")
        await rig.model.searchEverywhere(true)
        #expect(rig.model.notes.map(\.meta.id).sorted() == ["japan", "work"])
        #expect(rig.model.searchPlaceTitle == "All Notes" && rig.model.query == "charger")
        rig.model.search("")
        await rig.model.refresh()
        #expect(!rig.model.searchesEverywhere && rig.model.notes.isEmpty)
    }
}

extension ModelScopeTests {
    @Test func backReturnsToTheSearchAndNoteAJumpLeft() async {
        let rig = Rig()
        rig.store.add("trip", title: "Trip", in: "Work", text: "---\nid: trip\n---\ncharger\n")
        rig.store.add("packing", title: "Packing list", in: "Personal", text: "---\nid: packing\n---\nsocks\n")
        await rig.model.start()
        #expect(!rig.model.canGoBack)
        rig.model.search("charger")
        await rig.model.refresh()
        await rig.model.openNote("trip")
        // Choosing a row is not a step.
        #expect(!rig.model.canGoBack)
        await rig.model.jumpToNote("packing")
        await rig.model.jumpToContainer("Personal")
        #expect(rig.model.backVisits.count == 2)
        await rig.model.goBack()
        await rig.model.goBack()
        #expect(rig.model.openID == "trip" && rig.model.query == "charger" && rig.model.scope == .all)
        #expect(!rig.model.canGoBack && rig.model.canGoForward)
        await rig.model.goForward()
        #expect(rig.model.openID == "packing" && rig.model.query == "charger")
    }
}
