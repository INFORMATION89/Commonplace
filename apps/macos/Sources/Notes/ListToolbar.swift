/// Which of the list's buttons the window toolbar carries, and how to bring a toolbar to that. Identifiers are the toolbar's
/// own strings; the window turns them into items. No AppKit here, so it is checked without a window.
enum ListToolbar {
    static let flexibleSpace = "NSToolbarFlexibleSpaceItem"
    static let viewOptions = "listViewOptions", add = "newNote", newTask = "newTask"
    /// The buttons only this code places. A flexible space is ours only in the run right after the sidebar toggle.
    static let owned: Set<String> = [viewOptions, add, newTask]

    struct Situation: Equatable {
        var hasLibrary = true
        var focusMode = false
        var listHidden = false
        var showingDeleted = false
        var showingTasks = false
    }

    /// What follows the sidebar toggle: View Options then Add at the list's trailing end; Add alone while the list is hidden;
    /// New Task in place of Add in Tasks; nothing in Recently Deleted or focus mode.
    static func wanted(_ situation: Situation) -> [String] {
        guard situation.hasLibrary, !situation.focusMode else { return [] }
        if situation.listHidden { return [add] }
        if situation.showingDeleted { return [] }
        return [flexibleSpace, viewOptions, situation.showingTasks ? newTask : add]
    }

    struct Plan: Equatable {
        /// Positions to remove, highest first.
        var remove: [Int]
        var insertAt: Int
        var insert: [String]
    }

    /// Nil when `current` already has exactly `wanted` after the toggle and none of our buttons anywhere else. Otherwise the
    /// run of our items right after the toggle and any of our buttons found elsewhere go, and `wanted` is put after the
    /// toggle. Flexible spaces and other items the person placed elsewhere stay.
    static func plan(current: [String], toggle: String, wanted: [String]) -> Plan? {
        let start: Int
        var end: Int
        if let toggleAt = current.firstIndex(of: toggle) {
            start = toggleAt + 1
            end = start
            while end < current.count, owned.contains(current[end]) || current[end] == flexibleSpace {
                end += 1
            }
        } else if let first = current.firstIndex(where: { owned.contains($0) }) {
            // No toggle (none at all, or customization took it out): the run starts at our first button, with the flexible
            // space before it only if we put one there. A space beyond the buttons is never ours.
            start =
                wanted.first == flexibleSpace && first > 0 && current[first - 1] == flexibleSpace
                ? first - 1 : first
            end = start
            if end < current.count, current[end] == flexibleSpace { end += 1 }
            while end < current.count, owned.contains(current[end]) { end += 1 }
        } else {
            start = 0
            end = 0
        }
        let strays = current.indices.filter { ($0 < start || $0 >= end) && owned.contains(current[$0]) }
        if Array(current[start..<end]) == wanted, strays.isEmpty { return nil }
        let remove = (Array(start..<end) + strays).sorted(by: >)
        // Strays before the start shift the place the buttons go.
        let insertAt = start - strays.filter { $0 < start }.count
        return Plan(remove: remove, insertAt: insertAt, insert: wanted)
    }

    /// Whether a toolbar item the person drags may land at `index`: not between the sidebar toggle and the list divider,
    /// which is the list's own place.
    static func allowsInsertion(
        of id: String, at index: Int, in current: [String], toggle: String, divider: String
    ) -> Bool {
        if owned.contains(id) { return true }
        guard let toggleAt = current.firstIndex(of: toggle), let dividerAt = current.firstIndex(of: divider)
        else { return true }
        return !(index > toggleAt && index <= dividerAt)
    }
}
