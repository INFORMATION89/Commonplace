import Foundation
import Observation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

// The list's buttons in the window toolbar: which are wanted, and how a toolbar is brought to that.

@MainActor
struct ListToolbarTests {
    private let toggle = "toggle", divider = "divider"
    private let space = ListToolbar.flexibleSpace, options = ListToolbar.viewOptions, add = ListToolbar.add,
        task = ListToolbar.newTask

    private func situation(_ change: (inout ListToolbar.Situation) -> Void = { _ in })
        -> ListToolbar.Situation
    {
        var value = ListToolbar.Situation()
        change(&value)
        return value
    }

    /// Applies a plan the way the window does.
    private func apply(_ current: [String], wanted: [String]) -> [String] {
        guard let plan = ListToolbar.plan(current: current, toggle: toggle, wanted: wanted) else {
            return current
        }
        var items = current
        for index in plan.remove { items.remove(at: index) }
        items.insert(contentsOf: plan.insert, at: plan.insertAt)
        return items
    }

    @Test func eachPlaceWantsItsOwnButtons() {
        #expect(ListToolbar.wanted(situation()) == [space, options, add])
        #expect(ListToolbar.wanted(situation { $0.showingTasks = true }) == [space, options, task])
        #expect(ListToolbar.wanted(situation { $0.showingDeleted = true }).isEmpty)
        #expect(ListToolbar.wanted(situation { $0.listHidden = true }) == [add])
        #expect(
            ListToolbar.wanted(
                situation {
                    $0.listHidden = true
                    $0.showingDeleted = true
                }) == [add])
        #expect(ListToolbar.wanted(situation { $0.focusMode = true }).isEmpty)
        #expect(ListToolbar.wanted(situation { $0.hasLibrary = false }).isEmpty)
    }

    @Test func aToolbarWithoutThemGetsThemAfterTheToggle() {
        let result = apply([toggle, divider, "state"], wanted: [space, options, add])
        #expect(result == [toggle, space, options, add, divider, "state"])
    }

    @Test func aToolbarThatAlreadyMatchesIsLeftAlone() {
        let current = [toggle, space, options, add, divider, "state"]
        #expect(ListToolbar.plan(current: current, toggle: toggle, wanted: [space, options, add]) == nil)
    }

    @Test func movingBetweenPlacesSwapsOnlyWhatChanges() {
        let notes = [toggle, space, options, add, divider, "state"]
        #expect(
            apply(notes, wanted: [space, options, task]) == [toggle, space, options, task, divider, "state"])
        #expect(apply(notes, wanted: []) == [toggle, divider, "state"])
        #expect(apply(notes, wanted: [add]) == [toggle, add, divider, "state"])
        #expect(
            apply([toggle, add, divider], wanted: [space, options, add]) == [
                toggle, space, options, add, divider,
            ])
        #expect(apply([toggle, divider], wanted: [add]) == [toggle, add, divider])
    }

    @Test func openingTasksReplacesOnlyTheLastButton() {
        let notes = [toggle, space, options, add, divider]
        #expect(
            ListToolbar.plan(current: notes, toggle: toggle, wanted: [space, options, task])
                == ListToolbar.Plan(remove: [3], insertAt: 3, insert: [task]))
    }

    @Test func aForeignItemInsideTheRunNeverLeavesADoubleOrAMissingButton() {
        let wanted = [space, options, add]
        let result = apply([toggle, space, "wordCount", options, add, divider], wanted: wanted)
        #expect(result.filter { $0 == options }.count == 1)
        #expect(result.filter { $0 == add }.count == 1)
        #expect(result.contains("wordCount"))
        #expect(Array(result.prefix(4)) == [toggle, space, options, add])
        // And it is stable once repaired.
        #expect(ListToolbar.plan(current: result, toggle: toggle, wanted: wanted) == nil)
    }

    @Test func buttonsOutOfPlaceAreRemovedWhereverTheyAre() {
        let wanted = [space, options, add]
        let misplaced = ["state", options, toggle, divider, add, "inspector"]
        let result = apply(misplaced, wanted: wanted)
        #expect(result.filter { $0 == options }.count == 1)
        #expect(result.filter { $0 == add }.count == 1)
        #expect(result == ["state", toggle, space, options, add, divider, "inspector"])
        #expect(ListToolbar.plan(current: result, toggle: toggle, wanted: wanted) == nil)
        // A button left behind when a place wants none.
        #expect(apply([toggle, divider, task, "inspector"], wanted: []) == [toggle, divider, "inspector"])
    }

    @Test func spacesThePersonPlacedElsewhereStay() {
        let result = apply([toggle, divider, "state", space, "format"], wanted: [space, options, add])
        #expect(result == [toggle, space, options, add, divider, "state", space, "format"])
    }

    @Test func withoutAToggleAndNothingWantedNoSpaceIsTouched() {
        let bare = [space, "format", "task", "inspectorSeparator", space, "inspector"]
        #expect(ListToolbar.plan(current: bare, toggle: toggle, wanted: []) == nil)
        // A button left over is the only thing that goes.
        #expect(apply([space, "format", task], wanted: []) == [space, "format"])
    }

    @Test func withoutAToggleButAListOpenTheButtonsStillAppearAndStayPut() {
        let wanted = [space, options, add]
        let result = apply([space, "format", "inspector"], wanted: wanted)
        #expect(result.filter { $0 == options }.count == 1 && result.filter { $0 == add }.count == 1)
        #expect(result.filter { $0 == space }.count == 2)
        #expect(ListToolbar.plan(current: result, toggle: toggle, wanted: wanted) == nil)
        // List hidden: Add alone, and a space that is not ours stays through repeated refreshes.
        let hidden = apply([space, "format"], wanted: [add])
        #expect(hidden.contains(space) && hidden.filter { $0 == add }.count == 1)
        #expect(ListToolbar.plan(current: hidden, toggle: toggle, wanted: [add]) == nil)
        // Moving to Tasks swaps the last button and leaves the rest.
        #expect(apply(result, wanted: [space, options, task]).filter { $0 == space }.count == 2)
    }

    @Test func nothingMayBeDroppedInsideTheListsPlace() {
        let current = [toggle, space, options, add, divider, "state"]
        func allowed(_ id: String, at index: Int) -> Bool {
            ListToolbar.allowsInsertion(of: id, at: index, in: current, toggle: toggle, divider: divider)
        }
        #expect(!allowed("wordCount", at: 2))
        #expect(!allowed("wordCount", at: 4))
        #expect(allowed("wordCount", at: 0))
        #expect(allowed("wordCount", at: 5))
        #expect(allowed(options, at: 2))
        #expect(
            ListToolbar.allowsInsertion(of: "x", at: 1, in: ["a", "b"], toggle: toggle, divider: divider))
    }

    @Test func openingTasksWithTheSameNoteOpenIsSeenByTheWindow() async {
        let rig = Rig()
        rig.note("a")
        await rig.model.start()
        await rig.model.openNote("a")
        let told = Counter()
        func arm() {
            withObservationTracking {
                _ = rig.model.showingTasks
                _ = rig.model.showingDeleted
                _ = rig.model.newNoteFolder
            } onChange: {
                told.add()
            }
        }
        arm()
        await rig.model.showTasks()
        #expect(rig.model.showingTasks)
        #expect(rig.model.openID == "a")
        #expect(told.count == 1)
        told.reset()
        arm()
        await rig.model.showDeleted()
        #expect(rig.model.showingDeleted)
        #expect(told.count == 1)
    }
}

@Suite struct InspectorEndTests {
    private let full = ["format", "divider", ListToolbar.flexibleSpace, "inspectorButton"]
    private let plain = ["format", ListToolbar.space, "inspectorButton"]

    private func end(_ current: [String], plainSpace: Bool) -> [String] {
        guard
            let plan = ListToolbar.inspectorEnd(
                current: current, divider: "divider", button: "inspectorButton", plainSpace: plainSpace)
        else { return current }
        var result = current
        for index in plan.remove { result.remove(at: index) }
        result.insert(contentsOf: plan.insert, at: plan.insertAt)
        return result
    }

    @Test func theMarkerGivesWayToAPlainSpaceAndComesBack() {
        #expect(end(full, plainSpace: true) == plain)
        #expect(end(plain, plainSpace: false) == full)
        #expect(end(full, plainSpace: false) == full)
        #expect(end(plain, plainSpace: true) == plain)
    }
}

private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    var count: Int { lock.withLock { value } }
    func add() { lock.withLock { value += 1 } }
    func reset() { lock.withLock { value = 0 } }
}
