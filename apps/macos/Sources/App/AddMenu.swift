import AppKit

/// The one creation menu: New Note and New Sticky at the same level, naming the open binder or book, and New Task,
/// which always goes to the Tasks note. The toolbar's Add button shows it (at the end of the list column, or beside the window
/// controls while the list is hidden), so there is no second copy to drift.
@MainActor enum AddMenu {
  static let title = "Add Note, Sticky or Task"

  /// The place a new note or sticky goes, for a tooltip or a menu title: the open binder or book, nil for Loose Notes.
  static func destinationName(_ notes: NotesModel) -> String? {
    notes.newNoteFolder.split(separator: "/").last.map(String.init)
  }

  static func help(_ notes: NotesModel) -> String {
    destinationName(notes).map { "\(title). Notes and stickies go in \($0)" } ?? title
  }

  /// `focusNote` hands the keyboard to the note's text once a sticky exists.
  static func items(_ notes: NotesModel, focusNote: @escaping () -> Void) -> [NSMenuItem] {
    let here = destinationName(notes).map { " in \($0)" } ?? ""
    return [
      ActionItem("New Note" + here, symbol: "square.and.pencil") { Task { await notes.newNote() } },
      ActionItem("New Sticky" + here, symbol: "note") { Task { await notes.newSticky(); focusNote() } },
      ActionItem("New Task", symbol: "checklist") { Task { await notes.startTask() } },
    ]
  }
}
