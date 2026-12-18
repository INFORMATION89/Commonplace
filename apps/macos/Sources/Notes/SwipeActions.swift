import Foundation

/// What a swipe on a note in the list can do: the actions the row's right-click menu already has.
enum RowAction: String, CaseIterable, Equatable {
    case pin, delete, rename, finder

    var title: String {
        switch self {
        case .pin: "Pin or Unpin"
        case .delete: "Delete"
        case .rename: "Rename"
        case .finder: "Show in Finder"
        }
    }
}

/// The actions chosen for one side, kept as the preference's text ("delete,pin"). The first is the one a full swipe runs.
enum SwipeActions {
    static func parse(_ stored: String) -> [RowAction] {
        var seen: [RowAction] = []
        for word in stored.split(separator: ",") {
            if let action = RowAction(rawValue: String(word)), !seen.contains(action) { seen.append(action) }
        }
        return Array(seen.prefix(AppConfig.swipeSlots))
    }

    static func store(_ actions: [RowAction]) -> String { actions.map(\.rawValue).joined(separator: ",") }

    /// The action in one slot, replaced by `action` (or taken out, when nil); the others keep their places.
    static func setting(_ stored: String, slot: Int, to action: RowAction?) -> String {
        var slots: [RowAction?] = (0..<AppConfig.swipeSlots).map { index in
            let current = parse(stored)
            return current.indices.contains(index) ? current[index] : nil
        }
        slots[slot] = action
        // An action cannot be on a side twice: the later slot gives way.
        var seen: [RowAction] = []
        for index in slots.indices {
            guard let value = slots[index] else { continue }
            if seen.contains(value) { if index != slot { slots[index] = nil } } else { seen.append(value) }
        }
        return store(slots.compactMap { $0 })
    }
}
