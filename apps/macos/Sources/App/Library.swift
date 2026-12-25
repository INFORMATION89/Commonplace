import Foundation

/// The evaluation library as the window uses it: the notes model, the list's own state and the page's pictures.
@MainActor final class Library {
  let notes: NotesModel
  let sidebar: SidebarState
  let pictures: AttachmentScheme
  /// The folder the notes' library-relative paths start from (for Show in Finder); nil when not known.
  let folder: URL?
  /// Moves the keyboard from the list to the open note (set by the window).
  var focusNote: () -> Void = {}
  var showInfo: () -> Void = {}

  init(notes: NotesModel, pictures: AttachmentScheme, folder: URL? = nil) {
    self.notes = notes
    self.pictures = pictures
    self.folder = folder
    sidebar = SidebarState(library: folder?.path ?? "")
    if !sidebar.preferences.includeNested { Task { await notes.setIncludesNested(false) } }
  }
}
