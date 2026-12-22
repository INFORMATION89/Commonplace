import AppKit

/// The one creation menu: New Note and New Sticky at the same level, naming the open binder or book. The list header
/// and the toolbar (while the list is hidden) both show it, so there is no second copy to drift.
@MainActor enum AddMenu {
  /// The place a new item goes, for a tooltip or a menu title: the open binder or book, nil for Loose Notes.
  static func destinationName(_ notes: NotesModel) -> String? {
    notes.newNoteFolder.split(separator: "/").last.map(String.init)
  }

  static func help(_ notes: NotesModel) -> String {
    destinationName(notes).map { "Add Note or Sticky in \($0)" } ?? "Add Note or Sticky"
  }

  /// `focusNote` hands the keyboard to the note's text once a sticky exists.
  static func menu(_ notes: NotesModel, focusNote: @escaping () -> Void) -> NSMenu {
    let menu = NSMenu()
    let here = destinationName(notes).map { " in \($0)" } ?? ""
    menu.addItem(ActionItem("New Note" + here, symbol: "square.and.pencil") { Task { await notes.newNote() } })
    menu.addItem(ActionItem("New Sticky" + here, symbol: "note") { Task { await notes.newSticky(); focusNote() } })
    return menu
  }
}
