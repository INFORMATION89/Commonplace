import Foundation

/// The evaluation library as the window uses it: the notes model, the list's own state and the page's pictures.
@MainActor final class Library {
  let notes: NotesModel
  let sidebar = SidebarState()
  let pictures: AttachmentScheme

  init(notes: NotesModel, pictures: AttachmentScheme) {
    self.notes = notes
    self.pictures = pictures
  }
}
