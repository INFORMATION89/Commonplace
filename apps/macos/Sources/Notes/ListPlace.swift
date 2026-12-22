import Foundation

/// What the empty list says, and the one thing it offers.
struct EmptyList: Equatable {
    enum Action: Equatable {
        case newNote, newBook(under: String), clearSearch, retry, includeNested, clearFilter, clearColor
    }
    /// A second, quieter choice.
    var offersNewBinder = false
    let title: String
    var message: String?
    var action: Action?

    static func list(
        scope: NotesModel.Scope, placeTitle: String, query: String, failed: Bool, nestedHidden: Bool = false,
        filter: TypeFilter = .all, color: String? = nil
    ) -> EmptyList {
        if failed { return EmptyList(title: "Your notes could not be listed", action: .retry) }
        if let color {
            return EmptyList(title: "No \(color) stickies \(query.isEmpty ? "" : "found ")in \(placeTitle)", action: .clearColor)
        }
        if filter != .all {
            let kind = filter == .stickies ? "stickies" : "notes"
            return EmptyList(title: "No \(kind) \(query.isEmpty ? "" : "found ")in \(placeTitle)", action: .clearFilter)
        }
        if !query.isEmpty {
            return EmptyList(title: "No results in \(placeTitle)", message: "Try other words.", action: .clearSearch)
        }
        switch scope {
        case .all:
            var empty = EmptyList(title: "Write your first note", action: .newNote)
            empty.offersNewBinder = true
            return empty
        case .loose: return EmptyList(title: "No loose notes", action: .newNote)
        case .binder(let path):
            if nestedHidden {
                return EmptyList(
                    title: "No notes directly in \(placeTitle)", message: "Include Nested Notes is off.",
                    action: .includeNested)
            }
            return EmptyList(title: "No books or notes yet", action: .newBook(under: path))
        case .book:
            return EmptyList(title: "No notes in \(placeTitle)", action: .newNote)
        }
    }
}

extension NoteDrop {
    /// Whether a drag over a sidebar row may look accepted: one note from this app's list that is not already there.
    static func welcomes(_ drag: NoteDragSession.Drag?, on destination: String, folderOf: (String) -> String?) -> Bool {
        guard let drag, drag.ids.count == 1, let id = drag.ids.first else { return false }
        return folderOf(id) != destination
    }
}

/// Where the keyboard is when a note command is chosen, and so what it may act on.
enum CommandFocus: Equatable {
    /// The list's rows.
    case rows
    /// The sidebar, or the list's header and search field.
    case aside
    /// The note, its ellipsis, the inspector, or nothing in particular.
    case note

    /// Never a note the person is not looking at: from the rows only the selection, beside them nothing.
    func targets(selected: [String], open: String?) -> [String] {
        switch self {
        case .rows: selected
        case .aside: []
        case .note: [open].compactMap { $0 }
        }
    }
}
