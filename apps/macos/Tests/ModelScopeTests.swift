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

    @Test func aNewNoteFromTasksIsLooseAndBackReturns() async {
        let rig = rigWithFolders()
        await rig.model.start()
        await rig.model.showTasks()
        await rig.model.newNote()
        #expect(!rig.model.showingTasks)
        #expect(rig.model.scope == .all)
        #expect(rig.model.openFolders?.isEmpty == true)
        await rig.model.goBack()
        #expect(rig.model.showingTasks)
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

    @Test func aNewNoteIsMadeInTheBinderOnScreen() async {
        let rig = rigWithFolders()
        await rig.model.start()
        await rig.model.showScope(.binder("Work"))
        await rig.model.newNote()
        #expect(rig.store.createdIn == ["Work"])
        #expect(rig.model.scope == .binder("Work") && rig.model.openID == "new-1")
    }
}

extension ModelScopeTests {
    @Test func aSearchStaysInItsPlaceUntilEveryNoteIsAskedFor() async {
        let rig = Rig()
        rig.store.add(
            "japan", title: "Packing list", in: "Travel/Japan", text: "---\nid: japan\n---\ncharger\n")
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
        rig.store.add(
            "packing", title: "Packing list", in: "Personal", text: "---\nid: packing\n---\nsocks\n")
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

extension ModelScopeTests {
    @Test func aBinderListsItsBindersThenItsBooksAndNewOnesNeverTakeAName() async {
        let rig = Rig()
        rig.store.add("own", title: "Own", in: "Travel", text: "---\nid: own\n---\n")
        rig.store.add("deep", title: "Deep", in: "Travel/Asia/Japan", text: "---\nid: deep\n---\n")
        await rig.model.start()
        await rig.model.showScope(.binder("Travel"))
        await rig.model.createBook(named: "Alps", under: "Travel")
        #expect(rig.model.scope == .book("Travel/Alps") && rig.model.canGoBack)
        await rig.model.goBack()
        #expect(rig.model.scope == .binder("Travel"))
        #expect(rig.model.containers.map(\.name) == ["Asia", "Alps"])
        #expect(rig.model.containers.map(\.count) == [1, 0])
        // A folder already holding notes is not turned into a book by the same name.
        #expect(await rig.model.createBook(named: "asia", under: "Travel") == nil)
        #expect(!rig.model.roles.isBook("Travel/Asia") && rig.model.scope == .binder("Travel"))
        #expect(await rig.model.createBinder(named: "Recipes") == "Recipes")
        #expect(rig.model.binders.contains("Recipes") && rig.model.containers.isEmpty)
        rig.model.search("deep")
        await rig.model.refresh()
        #expect(rig.model.containers.isEmpty)
    }
}

extension ModelScopeTests {
    @Test func noteCommandsNeverReachANoteThatIsNotInView() {
        #expect(CommandFocus.rows.targets(selected: [], open: "other") == [])
        #expect(CommandFocus.rows.targets(selected: ["a", "b"], open: "other") == ["a", "b"])
        #expect(CommandFocus.aside.targets(selected: ["a"], open: "other") == [])
        #expect(CommandFocus.note.targets(selected: ["a", "b"], open: "other") == ["other"])
        #expect(CommandFocus.note.targets(selected: [], open: nil) == [])
    }

    @Test func aBinderRowStaysUnderTheKeyboardAndIsReturnedTo() {
        func kept(returning: Bool = false, moved: Bool = false, openChanged: Bool = false) -> String? {
            ListRow.keptContainer(
                returning: returning, remembered: "Left", moved: moved, openChanged: openChanged,
                selected: "On")
        }
        #expect(kept() == "On")
        #expect(kept(returning: true, moved: true) == "Left")
        #expect(kept(moved: true) == nil)
        #expect(kept(openChanged: true) == nil)
    }

    @Test func backReturnsToRecentlyDeletedAfterAJumpOutOfIt() async {
        let rig = Rig()
        rig.store.add("a", title: "A", in: "", text: "alpha")
        await rig.model.start()
        await rig.model.showDeleted()
        await rig.model.jumpToNote("a")
        #expect(!rig.model.showingDeleted)
        await rig.model.goBack()
        #expect(rig.model.showingDeleted)
    }
}
