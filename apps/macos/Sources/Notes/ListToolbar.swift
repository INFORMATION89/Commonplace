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
        // Only what differs is replaced: a button that stays is not taken out and laid out again.
        let run = Array(current[start..<end])
        var head = 0
        while head < run.count, head < wanted.count, run[head] == wanted[head] { head += 1 }
        var tail = 0
        while tail < run.count - head, tail < wanted.count - head,
            run[run.count - 1 - tail] == wanted[wanted.count - 1 - tail]
        {
            tail += 1
        }
        let remove = (Array(start + head..<end - tail) + strays).sorted(by: >)
        // Strays before the start shift the place the buttons go.
        let insertAt = start + head - strays.filter { $0 < start }.count
        return Plan(remove: remove, insertAt: insertAt, insert: Array(wanted[head..<wanted.count - tail]))
    }

    static let space = "NSToolbarSpaceItem"

    /// The end of the toolbar beside the inspector button. It marks the inspector's edge with `divider` and a flexible space;
    /// beside a closed inspector that is not full height (full screen) the system draws that marker as a stray line that
    /// takes room, so a plain space stands there instead. Nil when `current` is already right.
    static func inspectorEnd(current: [String], divider: String, button: String, plainSpace: Bool) -> Plan? {
        if plainSpace {
            guard let at = current.firstIndex(of: divider) else { return nil }
            let followed = at + 1 < current.count && current[at + 1] == flexibleSpace
            return Plan(remove: followed ? [at + 1, at] : [at], insertAt: at, insert: [space])
        }
        guard !current.contains(divider), let at = current.firstIndex(of: button), at > 0,
            current[at - 1] == space
        else { return nil }
        return Plan(remove: [at - 1], insertAt: at - 1, insert: [divider, flexibleSpace])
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
