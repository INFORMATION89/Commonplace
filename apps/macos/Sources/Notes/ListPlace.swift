import Foundation

/// What the empty list says, and the one thing it offers.
struct EmptyList: Equatable {
    enum Action: Equatable {
        case newNote, newBook(under: String), clearSearch, retry, includeNested
    }
    /// A second, quieter choice.
    var offersNewBinder = false
    let title: String
    var message: String?
    var action: Action?

    static func list(
        scope: NotesModel.Scope, placeTitle: String, query: String, failed: Bool, nestedHidden: Bool = false
    ) -> EmptyList {
        if failed { return EmptyList(title: "Your notes could not be listed", action: .retry) }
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
            return EmptyList(title: "No books or notes in \(placeTitle) yet", action: .newBook(under: path))
        // No button: a new note would be made outside the book.
        case .book: return EmptyList(title: "No notes in \(placeTitle)", message: "Move a note here with Move To.")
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
