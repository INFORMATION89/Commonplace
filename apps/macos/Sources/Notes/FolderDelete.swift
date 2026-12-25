/// A binder or book about to be deleted, fixed when the command is chosen: a later change of selection never
/// redirects it.
struct FolderDeletion: Equatable, Identifiable {
    /// Spelled as the disk lists it.
    let path: String
    let isBook: Bool
    /// The notes inside, nested ones included, as counted for the dialog.
    let notes: [String]
    /// It holds files that are not listed as notes, which stay where they are.
    var hasOtherFiles = false
    /// The notes changed while the dialog was open, so this is a second question.
    var changed = false

    var id: String { path }
}

/// What Undo needs to put a deleted binder or book back.
struct FolderRemoval: Equatable {
    var deletionIds: [String]
    /// The folders that were removed, empty nested ones included.
    let folders: [String]
    let roles: [String: LibraryRoles.Role]
}
