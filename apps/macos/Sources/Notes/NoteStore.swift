import CommonplaceCore
import Foundation

/// The only door to the note library. Every call that can change a file goes
/// through `write`.
@MainActor
final class NoteStore {
    private let vault: Vault
    private let paths: AppPaths

    init(paths: AppPaths) throws {
        self.paths = paths
        // Restrict new libraries and private recovery data to the current user.
        // Leave permissions on existing folders unchanged.
        try FileManager.default.createDirectory(
            at: paths.root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        // Opening can move a leftover temporary file, so it counts as a write.
        vault = try Self.write {
            try Vault.open(
                libraryDir: paths.library.path(percentEncoded: false),
                stateDir: paths.state.path(percentEncoded: false))
        }
    }

    func list() throws -> [NoteMeta] { try vault.listNotes() }

    func read(_ id: String) throws -> NoteContent { try vault.readNote(id: id) }

    func create() throws -> NoteContent {
        try Self.write { try vault.createNote(title: nil) }
    }

    func save(_ id: String, text: String, baseHash: String) throws -> SaveResult {
        try Self.write { try vault.saveNote(id: id, text: text, baseHash: baseHash) }
    }

    func rename(_ id: String, to title: String) throws -> NoteMeta {
        try Self.write { try vault.renameNote(id: id, newTitle: title) }
    }

    func delete(_ id: String) throws {
        _ = try Self.write { try vault.deleteNote(id: id) }
    }

    func listDeleted() throws -> [DeletedNote] { try vault.listDeleted() }

    func restore(_ deletionId: String) throws {
        _ = try Self.write { try vault.restoreDeleted(deletionId: deletionId) }
    }

    func purge(_ deletionId: String) throws {
        try Self.write { try vault.purgeDeleted(deletionId: deletionId) }
    }

    /// Keeps text that could not be saved to its note, outside the library.
    func keepRecoveryCopy(_ text: String) throws {
        let files = FileManager.default
        try files.createDirectory(at: paths.recovered, withIntermediateDirectories: true)
        guard try paths.recovered.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true
        else { throw VaultError.UnsafePath }
        let staging = paths.recovered.appending(path: ".unsaved-\(UUID().uuidString).tmp")
        let file = paths.recovered.appending(path: "unsaved-\(UUID().uuidString).md")
        try Data(text.utf8).write(to: staging, options: .withoutOverwriting)
        let handle = try FileHandle(forWritingTo: staging)
        defer { try? handle.close() }
        try handle.synchronize()
        // Publish the complete file without replacing anything. If publication
        // fails, keep the staged bytes and let the caller cancel termination.
        try files.linkItem(at: staging, to: file)
        try? files.removeItem(at: staging)
    }

    // Sync wraps this one method in a later batch.
    private static func write<T>(_ operation: () throws -> T) rethrows -> T {
        try operation()
    }
}
