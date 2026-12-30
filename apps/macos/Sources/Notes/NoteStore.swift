import CommonplaceCore
import Foundation
import PSC

/// A change to the Library that was refused because writes are held. Nothing was touched; ask again after release.
struct LibraryBusy: Error {}

/// A change that waits for a sync (D-030). Nothing was touched.
struct SyncHold: Error {
    let reason: String
}

/// The one way the app changes the Library. While held, every write is refused with `LibraryBusy`. Everything runs on
/// the main actor, so a stretch of code with no `await` sees one answer from start to end. To hold without cutting a
/// longer job in half, go through `NotesModel.holdWrites`.
@MainActor final class LibraryGate {
    private(set) var isHeld = false
    /// The same coordinator PSC takes its lease from, so an app write never lands in the middle of a sync step.
    private let files: ManagedFileCoordinator?
    private let folders: [URL]

    init(files: ManagedFileCoordinator? = nil, folders: [URL] = []) {
        self.files = files
        self.folders = folders
    }

    func hold() { isHeld = true }
    func release() { isHeld = false }

    func write<T>(_ operation: () throws -> T) throws -> T {
        guard !isHeld else { throw LibraryBusy() }
        return try leased(operation)
    }

    /// For the sync's own steps around PSC's call, the only writes a hold allows. A step runs off the main thread,
    /// under one lease for all it does. The caller keeps the hold until this returns.
    func writeInHold<T: Sendable>(_ operation: @escaping @Sendable () throws -> T) async throws -> T {
        guard isHeld else { throw LibraryBusy() }
        let files = files
        let folders = folders
        return try await Task.detached(priority: .userInitiated) {
            try Self.leased(files, folders, operation)
        }.value
    }

    private func leased<T>(_ operation: () throws -> T) throws -> T {
        try Self.leased(files, folders, operation)
    }

    nonisolated private static func leased<T>(
        _ files: ManagedFileCoordinator?, _ folders: [URL], _ operation: () throws -> T
    ) throws -> T {
        guard let files else { return try operation() }
        do {
            return try files.withAccess(to: folders, operation)
        } catch is ManagedFileCoordinator.CoordinationError {
            throw LibraryBusy()
        }
    }
}

/// What Tasks reads from one note.
struct TaskNote: Sendable {
    var tasks: [TaskLine]
    /// The `id:` its front matter declares.
    var declared: String?
    init(_ text: String) { (tasks, declared) = (TaskLine.all(in: text), WrittenID.declared(in: text)) }
}

/// What the notes model needs from the note library. The vault is the only real
/// one; tests supply others to make failures happen on purpose.
@MainActor
protocol NoteStoring: AnyObject {
    var gate: LibraryGate { get }
    /// Every note, newest first, with a one-line preview. A query lists the notes holding all its words.
    func search(_ query: String) throws -> [NoteHit]
    /// `search` and `noteFiles`, read away from the main thread where the store can.
    func searchAway(_ query: String) async throws -> [NoteHit]
    func noteFilesAway() async throws -> [String]
    /// What Tasks reads from each of these notes. One that cannot be read is left out.
    func readTaskNotesAway(_ ids: [String]) async -> [String: TaskNote]
    /// The path in the library of every file that is a note, whether or not it can be read.
    func noteFiles() throws -> [String]
    /// The ids of the pinned notes, in pin order. An unreadable pins file means nothing is pinned.
    func pinned() throws -> [String]
    func pin(_ id: String) throws
    func unpin(_ id: String) throws
    /// Writes the id line a note's file lacks, nothing else, if the file is still the version `baseHash` names.
    func ensureID(_ id: String, baseHash: String) throws -> NoteContent
    func read(_ id: String) throws -> NoteContent
    /// In `folder` ("" is Loose Notes), which must still be there: a note is never made somewhere else instead.
    func create(title: String?, folder: String) throws -> NoteContent
    func save(_ id: String, text: String, baseHash: String) throws -> SaveResult
    func rename(_ id: String, to title: String) throws -> NoteMeta
    /// Moves a note into a folder ("" is Loose Notes). Never replaces a note there.
    func move(_ id: String, to destination: String) throws -> NoteMeta
    /// The explicit binder/book roles file, or "" when there is none.
    func readRoles() throws -> String
    /// Makes the folder of a binder or book that holds nothing yet. Never through a link.
    func ensureFolder(_ folder: String) throws
    func saveRoles(_ text: String) throws
    /// Moves or renames a folder with everything in it; the new path. Nothing is replaced.
    func moveFolder(_ from: String, toParent: String, name: String) throws -> String
    /// The record of a folder move that is not finished, if there is one.
    func readPendingMove() throws -> String?
    /// Keeps the record, or removes it for nil.
    func savePendingMove(_ text: String?) throws
    func folderState(_ folder: String) -> FolderPresence
    /// The path with each part spelled as the disk lists it; a part that cannot be listed stays as it is. Nil when a
    /// part matches more than one listed name, so the move must be refused.
    func diskSpelling(_ folder: String) -> String?
    /// Removes the folder and the folders inside it, deepest first, each only when truly empty. A lone `.DS_Store`
    /// is removed by name first. Links are never followed. Returns the folders removed.
    func removeEmptyFolders(_ folder: String) -> [String]
    /// Whether the folder or one inside it holds a file that is none of `notes`, Finder's own aside. Links count as
    /// files and are never followed.
    func holdsFiles(_ folder: String, besides notes: Set<String>) -> Bool
    func delete(_ id: String) throws -> DeletedNote
    func listDeleted() throws -> [DeletedNote]
    func restore(_ deletionId: String) throws -> NoteMeta
    func purge(_ deletionId: String) throws
    func readLooks() throws -> LooksFile
    func saveLooks(_ text: String, baseHash: String) throws -> LooksSave
    /// The book and sticky details file, under the same rules as the looks file.
    func readLibrary() throws -> LooksFile
    func saveLibrary(_ text: String, baseHash: String) throws -> LooksSave
    func addAttachment(name: String, bytes: Data, noteID: String) throws -> Attachment
    func readAttachment(_ path: String) throws -> Data
    /// Keeps text that could not be saved to its note, outside the library. Returns the file's name.
    func keepRecoveryCopy(_ text: String) throws -> String
    /// Why a delete, rename or move at `path` waits for a sync, or nil.
    func syncHold(_ path: String, isFolder: Bool, deletion: Bool) -> String?
    /// Keeps the text typed for a note while writes are held, in one private file per note, replaced each time.
    func keepHeldCopy(_ text: String, id: String)
    /// The text is in its note: the private copy goes. Only one written in this run.
    func dropHeldCopy(id: String)
    /// Sets aside the copies an earlier run left behind. Returns one of them, to show.
    func keepInterruptedCopies() -> [URL]
}

extension NoteStoring {
    func readTaskNotesAway(_ ids: [String]) async -> [String: TaskNote] {
        var found: [String: TaskNote] = [:]
        for id in ids {
            if let note = try? read(id) { found[id] = TaskNote(note.text) }
        }
        return found
    }
    func searchAway(_ query: String) async throws -> [NoteHit] { try search(query) }
    func noteFilesAway() async throws -> [String] { try noteFiles() }

    func create(title: String?) throws -> NoteContent { try create(title: title, folder: "") }
    func syncHold(_ path: String, isFolder: Bool, deletion: Bool) -> String? { nil }
    func keepHeldCopy(_ text: String, id: String) {}
    func dropHeldCopy(id: String) {}
    func keepInterruptedCopies() -> [URL] { [] }
}

/// The only door to the note library. Every call that can change a file goes
/// through `write`.
@MainActor
final class NoteStore: NoteStoring {
    let gate: LibraryGate
    /// Handed to PSC, which coordinates its own writes through it.
    let files: ManagedFileCoordinator
    /// Asked before a delete, rename or move. Set by the sync controller.
    var holds: (_ path: String, _ isFolder: Bool, _ deletion: Bool) -> String? = { _, _, _ in nil }
    /// The folders the app and PSC take turns on.
    private(set) var managedDirectories: [URL] = []
    /// Told before the app changes anything that syncs, after it deletes a note and after it brings one back. Set
    /// by the sync controller.
    var changing: () -> Void = {}
    var didDelete: (_ path: String, _ hash: String) -> Void = { _, _ in }
    var didRestore: (_ path: String) -> Void = { _ in }
    private let vault: Vault
    private let paths: AppPaths
    /// The held copies this run wrote. Any other one holds text that may be nowhere else.
    private var heldHere: Set<String> = []

    init(paths: AppPaths, testSharedFolders: [URL] = []) throws {
        self.paths = paths
        // Restrict new libraries and private recovery data to the current user.
        // Leave permissions on existing folders unchanged.
        try FileManager.default.createDirectory(
            at: paths.root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        // Coordination needs both folders to be there.
        try FileManager.default.createDirectory(at: paths.library, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: paths.pscData, withIntermediateDirectories: true)
        managedDirectories = [paths.library, paths.pscData] + testSharedFolders
        files = ManagedFileCoordinator(managedDirectories: managedDirectories)
        gate = LibraryGate(files: files, folders: [paths.library])
        // Opening can move a leftover temporary file, so it counts as a write.
        vault = try gate.write {
            try Vault.open(
                libraryDir: paths.library.path(percentEncoded: false),
                stateDir: paths.state.path(percentEncoded: false))
        }
    }

    func search(_ query: String) throws -> [NoteHit] { try vault.searchNotes(query: query) }
    func noteFiles() throws -> [String] { try Self.noteFiles(in: paths.library) }
    func readTaskNotesAway(_ ids: [String]) async -> [String: TaskNote] {
        await Task.detached(priority: .userInitiated) { [vault] in
            var found: [String: TaskNote] = [:]
            for id in ids {
                if let note = try? vault.readNote(id: id) { found[id] = TaskNote(note.text) }
            }
            return found
        }.value
    }
    func searchAway(_ query: String) async throws -> [NoteHit] {
        try await Task.detached(priority: .userInitiated) { [vault] in try vault.searchNotes(query: query) }
            .value
    }
    func noteFilesAway() async throws -> [String] {
        try await Task.detached(priority: .userInitiated) { [library = paths.library] in
            try Self.noteFiles(in: library)
        }.value
    }

    /// The same files the core lists (`collect` in vault.rs): `.md` in any case, leaving out hidden names, links and
    /// the attachments folder at the top. Search silently drops one it cannot read, so this is how that shows.
    nonisolated static func noteFiles(in library: URL, folder: String = "") throws -> [String] {
        let manager = FileManager.default
        let directory = folder.isEmpty ? library : library.appending(path: folder)
        return try manager.contentsOfDirectory(atPath: directory.path(percentEncoded: false)).flatMap {
            name -> [String] in
            guard !name.hasPrefix(".") else { return [] }
            let path = folder.isEmpty ? name : "\(folder)/\(name)"
            let kind =
                try manager.attributesOfItem(
                    atPath: library.appending(path: path).path(percentEncoded: false))[.type]
                as? FileAttributeType
            if kind == .typeSymbolicLink { return [] }
            if kind == .typeDirectory {
                if folder.isEmpty && name.lowercased() == AppConfig.attachmentFolder { return [] }
                return try noteFiles(in: library, folder: path)
            }
            return (name as NSString).pathExtension.lowercased() == "md" ? [path] : []
        }
    }

    func pinned() throws -> [String] { try vault.listPinned() }
    func pin(_ id: String) throws { try gate.write { try vault.pin(id: id) } }
    func unpin(_ id: String) throws { try gate.write { try vault.unpin(id: id) } }
    func ensureID(_ id: String, baseHash: String) throws -> NoteContent {
        changing()
        return try gate.write { try vault.ensureId(id: id, baseHash: baseHash) }
    }

    func read(_ id: String) throws -> NoteContent { try vault.readNote(id: id) }

    func create(title: String?, folder: String) throws -> NoteContent {
        changing()
        return try gate.write { try vault.createNote(title: title, folder: folder) }
    }

    func save(_ id: String, text: String, baseHash: String) throws -> SaveResult {
        changing()
        return try gate.write { try vault.saveNote(id: id, text: text, baseHash: baseHash) }
    }

    func rename(_ id: String, to title: String) throws -> NoteMeta {
        changing()
        try refuseIfHeld(id)
        return try gate.write { try vault.renameNote(id: id, newTitle: title) }
    }

    func move(_ id: String, to destination: String) throws -> NoteMeta {
        changing()
        try refuseIfHeld(id)
        return try gate.write { try vault.moveNote(id: id, destination: destination) }
    }

    private var rolesFile: URL {
        paths.library.appending(path: AppConfig.appFolder).appending(path: AppConfig.rolesFile)
    }

    /// A link could point anywhere: the roles are never read or replaced through one, even a broken one, and
    /// neither is the folder that holds them.
    private func checkedRolesFile() throws -> URL {
        let file = rolesFile
        for url in [file, file.deletingLastPathComponent()]
        where (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true {
            throw VaultError.UnsafePath
        }
        return file
    }

    /// Writes a note removed by sync back where it was, as an ordinary new file with the same bytes. Never over
    /// anything, and never through a link.
    func restoreRemoved(_ path: String, data: Data) throws {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard let name = parts.last, parts.allSatisfy({ !$0.isEmpty && !$0.hasPrefix(".") }) else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        changing()
        try gate.write {
            var folder = paths.library
            for part in parts.dropLast() {
                folder.append(path: part)
                if (try? folder.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true {
                    throw CocoaError(.fileWriteNoPermission)
                }
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            }
            // Written beside it and moved into place: whole or not at all, and a move never replaces.
            let temporary = folder.appending(path: ".cp-tmp-\(UUID().uuidString)")
            try data.write(to: temporary)
            do {
                try FileManager.default.moveItem(at: temporary, to: folder.appending(path: name))
            } catch {
                try? FileManager.default.removeItem(at: temporary)
                throw error
            }
        }
    }

    /// The hash the core would give a note at this path, or nil when there is no such note.
    func hash(at path: String) -> String? {
        ((try? vault.searchNotes(query: "")) ?? []).first { $0.meta.path == path }
            .flatMap { try? vault.readNote(id: $0.meta.id).hash }
    }

    func readRoles() throws -> String {
        let file = try checkedRolesFile()
        guard FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) else { return "" }
        // Never decoded loosely: replaced characters would be written back over the person's bytes.
        guard let text = String(bytes: try Data(contentsOf: file), encoding: .utf8) else {
            throw VaultError.NotText
        }
        return text
    }

    func saveRoles(_ text: String) throws {
        changing()
        let file = try checkedRolesFile()
        try gate.write {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: file, options: .atomic)
        }
    }

    // MARK: The sync's dates (contract 9.12)
    // Written only inside the sync's hold, and never counted as something unsent.

    // The next four are for the sync's own steps: only inside `LibraryGate.writeInHold`, which holds the lease.

    /// False when the path, or a folder on the way to it, is a link.
    nonisolated static func isPlain(_ path: String, in library: URL) -> Bool {
        var url = library
        for part in path.split(separator: "/") {
            url.append(path: String(part))
            if (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true {
                return false
            }
        }
        return true
    }

    nonisolated static func writeSyncFile(_ path: String, in library: URL, _ data: Data) throws {
        guard isPlain(path, in: library) else { throw VaultError.UnsafePath }
        let file = library.appending(path: path)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file, options: .atomic)
    }

    nonisolated static func removeSyncFile(_ path: String, in library: URL) throws {
        guard isPlain(path, in: library) else { throw VaultError.UnsafePath }
        try FileManager.default.removeItem(at: library.appending(path: path))
    }

    /// Sets a file's last edited date and nothing else, only while it holds the bytes `hash` names. The file is
    /// opened once, so one that another app puts in its place never gets the date. False when the bytes differ.
    nonisolated static func setFileDate(
        _ path: String, in library: URL, _ date: Date, ifHash hash: String, beforeSetting: () -> Void = {}
    ) throws -> Bool {
        guard isPlain(path, in: library) else { throw VaultError.UnsafePath }
        let file = library.appending(path: path).path(percentEncoded: false)
        let descriptor = open(file, O_RDONLY | O_NOFOLLOW)
        guard descriptor >= 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        guard Digest.hex(try handle.readToEnd() ?? Data()) == hash else { return false }
        beforeSetting()
        let time = date.timeIntervalSince1970
        let whole = time.rounded(.down)
        // The access date stays; the last edited date is set.
        let times = [
            timespec(tv_sec: 0, tv_nsec: Int(UTIME_OMIT)),
            timespec(tv_sec: Int(whole), tv_nsec: Int((time - whole) * 1_000_000_000)),
        ]
        guard futimens(descriptor, times) == 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
        return true
    }

    func moveFolder(_ from: String, toParent: String, name: String) throws -> String {
        changing()
        if let reason = holds(from, true, false) { throw SyncHold(reason: reason) }
        return try gate.write { try vault.moveFolder(from: from, toParent: toParent, newName: name).newPath }
    }

    /// Kept with the app's own state, outside the library, so a synced library never carries it to another Mac.
    private func pendingFile() throws -> URL {
        paths.state.appending(path: AppConfig.pendingMoveFile)
    }

    func readPendingMove() throws -> String? {
        let file = try pendingFile()
        guard FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) else { return nil }
        return String(bytes: try Data(contentsOf: file), encoding: .utf8) ?? ""
    }

    func savePendingMove(_ text: String?) throws {
        let file = try pendingFile()
        try gate.write {
            guard let text else {
                // A record that cannot be removed is an error, so a move is never reported finished while it stays.
                if FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) {
                    try FileManager.default.removeItem(at: file)
                }
                return
            }
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: file, options: .atomic)
            // On disk before the folder moves: a record that vanishes in a crash would leave a move nobody knows of.
            let handle = try FileHandle(forWritingTo: file)
            defer { try? handle.close() }
            try handle.synchronize()
        }
    }

    func diskSpelling(_ folder: String) -> String? {
        var done: [String] = []
        for part in folder.split(separator: "/").map(String.init) {
            let dir = paths.library.appending(path: done.joined(separator: "/")).path(percentEncoded: false)
            let listed = (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []
            guard case .name(let spelled) = DiskSpelling.resolve(part, listed: listed) else { return nil }
            done.append(spelled)
        }
        return done.joined(separator: "/")
    }

    /// By the exact name in the parent's listing: on a disk that ignores capitals, "work" and "Work" are one folder, and
    /// only the listing says which of the two names it has now. A listing that fails is "unknown", never "no".
    func folderState(_ folder: String) -> FolderPresence {
        // Every part is looked for by its exact name in its parent's listing: on a disk that ignores capitals a path
        // spelled "travel/Japan" opens "Travel/Japan", which is not the folder asked about.
        var done: [String] = []
        for part in folder.split(separator: "/").map(String.init) {
            let dir = paths.library.appending(path: done.joined(separator: "/"))
            let names: [String]
            do {
                names = try FileManager.default.contentsOfDirectory(atPath: dir.path(percentEncoded: false))
            } catch let error as NSError
                where error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoSuchFileError
            {
                return .no
            } catch {
                return .unknown
            }
            guard names.contains(part) else { return .no }
            done.append(part)
        }
        var isFolder: ObjCBool = false
        let there = FileManager.default.fileExists(
            atPath: paths.library.appending(path: done.joined(separator: "/")).path(percentEncoded: false),
            isDirectory: &isFolder)
        // Named in the listing yet not readable (a permission or link problem) is not known, whereas a real file is "no".
        guard there else { return .unknown }
        return isFolder.boolValue ? .yes : .no
    }

    func ensureFolder(_ folder: String) throws {
        guard LibraryRoles.isPlainFolder(folder) else { throw VaultError.UnsafePath }
        var url = paths.library
        for part in folder.split(separator: "/") {
            url.append(path: String(part))
            guard (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) != true else {
                throw VaultError.UnsafePath
            }
        }
        try gate.write { try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) }
    }

    func holdsFiles(_ folder: String, besides notes: Set<String>) -> Bool {
        let top = paths.library.appending(path: folder).path(percentEncoded: false)
        guard let walk = FileManager.default.enumerator(atPath: top) else { return false }
        while let name = walk.nextObject() as? String {
            if walk.fileAttributes?[.type] as? FileAttributeType == .typeDirectory { continue }
            if (name as NSString).lastPathComponent == ".DS_Store" { continue }
            if !notes.contains(folder + "/" + name) { return true }
        }
        return false
    }

    func removeEmptyFolders(_ folder: String) -> [String] {
        (try? gate.write { sweepEmptyFolders(folder) }) ?? []
    }

    private func sweepEmptyFolders(_ folder: String) -> [String] {
        guard LibraryRoles.isPlainFolder(folder) else { return [] }
        // Plain strings with no trailing slash: with one, `lstat` would follow a link.
        var top = paths.library.path(percentEncoded: false)
        while top.count > 1, top.hasSuffix("/") { top.removeLast() }
        func kind(_ path: String) -> mode_t? {
            var info = stat()
            return lstat(path, &info) == 0 ? info.st_mode & S_IFMT : nil
        }
        for part in folder.split(separator: "/") {
            top += "/" + part
            guard kind(top) == S_IFDIR else { return [] }
        }
        var removed: [String] = []
        func sweep(_ dir: String, _ name: String) {
            let inside = (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []
            for child in inside where !child.hasPrefix(".") && kind(dir + "/" + child) == S_IFDIR {
                sweep(dir + "/" + child, name + "/" + child)
            }
            let finder = ".DS_Store"
            if (try? FileManager.default.contentsOfDirectory(atPath: dir)) == [finder],
                kind(dir + "/" + finder) == S_IFREG
            {
                unlink(dir + "/" + finder)
            }
            // `rmdir` refuses a folder that holds anything.
            if rmdir(dir) == 0 { removed.append(name) }
        }
        sweep(top, folder)
        return removed
    }

    func delete(_ id: String) throws -> DeletedNote {
        try refuseIfHeld(id, deletion: true)
        changing()
        let gone = try? vault.readNote(id: id)
        let deleted = try gate.write { try vault.deleteNote(id: id) }
        if let gone { didDelete(gone.meta.path, gone.hash) }
        return deleted
    }

    func listDeleted() throws -> [DeletedNote] { try vault.listDeleted() }

    func restore(_ deletionId: String) throws -> NoteMeta {
        changing()
        let meta = try gate.write { try vault.restoreDeleted(deletionId: deletionId) }
        didRestore(meta.path)
        return meta
    }

    func purge(_ deletionId: String) throws {
        try gate.write { try vault.purgeDeleted(deletionId: deletionId) }
    }

    func readLooks() throws -> LooksFile { try vault.readLooks() }

    func saveLooks(_ text: String, baseHash: String) throws -> LooksSave {
        try gate.write { try vault.saveLooks(text: text, baseHash: baseHash) }
    }

    func readLibrary() throws -> LooksFile { try vault.readLibrary() }

    func saveLibrary(_ text: String, baseHash: String) throws -> LooksSave {
        try gate.write { try vault.saveLibrary(text: text, baseHash: baseHash) }
    }

    func addAttachment(name: String, bytes: Data, noteID: String) throws -> Attachment {
        try gate.write { try vault.addAttachment(name: name, bytes: bytes, noteId: noteID) }
    }

    func readAttachment(_ path: String) throws -> Data { try vault.readAttachment(path: path) }

    func syncHold(_ path: String, isFolder: Bool, deletion: Bool) -> String? {
        holds(path, isFolder, deletion)
    }

    private func refuseIfHeld(_ id: String, deletion: Bool = false) throws {
        // A note that cannot be read has no path to compare; a wait for the first sync still applies to it.
        let path = (try? vault.readNote(id: id))?.meta.path ?? ""
        if let reason = holds(path, false, deletion) { throw SyncHold(reason: reason) }
    }

    /// Named by a digest: an `id:` line is whatever the person typed.
    private func heldCopy(_ id: String) -> URL {
        paths.recovered.appending(path: "held-\(Digest.hex(Data(id.utf8)).prefix(32)).md")
    }

    // Outside the library, so a hold does not refuse it.
    func keepHeldCopy(_ text: String, id: String) {
        let files = FileManager.default
        try? files.createDirectory(at: paths.recovered, withIntermediateDirectories: true)
        guard (try? paths.recovered.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false
        else { return }
        let file = heldCopy(id)
        if !heldHere.contains(file.lastPathComponent),
            files.fileExists(atPath: file.path(percentEncoded: false)),
            setAside(file) == nil
        {
            return
        }
        guard (try? Data(text.utf8).write(to: file, options: .atomic)) != nil else { return }
        heldHere.insert(file.lastPathComponent)
        try? files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path(percentEncoded: false))
    }

    func dropHeldCopy(id: String) {
        let file = heldCopy(id)
        guard heldHere.remove(file.lastPathComponent) != nil else { return }
        try? FileManager.default.removeItem(at: file)
    }

    func keepInterruptedCopies() -> [URL] {
        let folder = paths.recovered.path(percentEncoded: false)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []
        return names.sorted().filter { $0.hasPrefix("held-") && !heldHere.contains($0) }
            .compactMap { setAside(paths.recovered.appending(path: $0)) }
    }

    /// Under a name nothing writes over. A move never replaces a file.
    private func setAside(_ file: URL) -> URL? {
        let kept = paths.recovered.appending(path: "interrupted-\(UUID().uuidString).md")
        guard (try? FileManager.default.moveItem(at: file, to: kept)) != nil else { return nil }
        return kept
    }

    func keepRecoveryCopy(_ text: String) throws -> String {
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
        return file.lastPathComponent
    }
}
