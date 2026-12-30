import CommonplaceCore
import Foundation
@preconcurrency import PSC
import SQLite3
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

// The Windows SyncTests, by name, on the folder route: two temporary libraries and one temporary shared folder.
// No network, no GitHub and no real keychain.

/// A keychain in memory.
final class FakeSecrets: SecretStore, @unchecked Sendable {
    private let lock = NSLock()
    private var items: [String: Data] = [:]
    /// Returned for any account that has nothing of its own.
    var fallback: Data?
    var refuses = false
    private(set) var prompts: [Bool] = []

    func read(_ account: String) throws -> Data? {
        try lock.withLock {
            if refuses { throw SecretStoreFailure(status: -128) }
            return items[account] ?? fallback
        }
    }

    func write(_ data: Data, account: String) throws {
        try lock.withLock {
            if refuses { throw SecretStoreFailure(status: -128) }
            items[account] = data
        }
    }

    func delete(_ account: String) throws { lock.withLock { items[account] = nil } }

    func allowPrompts(_ allowed: Bool) { lock.withLock { prompts.append(allowed) } }
}

/// Holds whoever waits until the test opens it.
@MainActor final class Latch {
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private var isOpen = false
    private(set) var reached = false

    func wait() async {
        reached = true
        if !isOpen { await withCheckedContinuation { waiting.append($0) } }
    }

    func open() {
        isOpen = true
        for one in waiting { one.resume() }
        waiting = []
    }
}

@MainActor func until(_ condition: () -> Bool) async {
    for _ in 0..<3000 where !condition() { try? await Task.sleep(for: .milliseconds(5)) }
    #expect(condition())
}

@MainActor final class Device {
    let paths: AppPaths
    let store: NoteStore
    let page = FakePage()
    let notes: NotesModel
    let sync: SyncController

    init(
        paths: AppPaths, shared: [URL], services: KeychainServices,
        budget: UInt64 = AppConfig.syncBudgetMilliseconds
    ) throws {
        self.paths = paths
        store = try NoteStore(paths: paths, testSharedFolders: shared)
        notes = NotesModel(
            store: store, page: page, places: MemoryPlaces(),
            sleep: { _ in try await Task.sleep(for: .seconds(3600)) })
        page.model = notes
        sync = SyncController(paths: paths, store: store, notes: notes, services: services, budget: budget)
    }

    func file(_ name: String) -> URL { paths.library.appending(path: name) }

    func write(_ name: String, _ text: String) throws {
        try FileManager.default.createDirectory(
            at: file(name).deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file(name))
    }

    func read(_ name: String) -> String? { try? String(contentsOf: file(name), encoding: .utf8) }

    func names() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: paths.library.path(percentEncoded: false)))
            ?? [])
            .filter { !$0.hasPrefix(".") }.sorted()
    }

    var copyName: String? { names().first { $0.contains(" (conflict ") } }

    func id(_ title: String) async -> String? {
        await notes.refresh()
        return (try? store.search(""))?.first { $0.meta.title == title }?.meta.id
    }

    func openTitled(_ title: String) async throws {
        await notes.openNote(try #require(await id(title)))
    }

    func type(_ more: String) {
        page.text += more
        page.revision += 1
        notes.pageChanged(session: page.session ?? "", revision: page.revision)
    }

    func remove(_ title: String) async throws {
        let found = try #require(await id(title))
        await notes.deleteNotes([found])
    }

    func syncOk() async throws {
        let result = await sync.sync()
        #expect(result.status == .done, "\(result.message)")
    }

    @discardableResult func syncApproving() async throws -> SyncResult {
        var result = await sync.sync()
        if result.status == .needsConfirmation {
            result = await sync.confirmDeletions(try #require(result.deletions))
        }
        #expect(result.status == .done, "\(result.message)")
        return result
    }

    func conflict() throws -> Conflict { try #require(sync.conflicts()?.first) }

    var resolver: ConflictResolver { ConflictResolver(paths: paths, store: store) }

    func apply(_ choice: ConflictChoice) throws -> ConflictResolution {
        let found = try conflict()
        let shown = try #require(resolver.open(found))
        return resolver.apply(shown, choice, held: sync.isHeld(found.copyPath))
    }
}

/// Temporary libraries and the shared folder they meet in.
@MainActor final class World {
    let root: URL
    let shared: URL
    /// A second shared copy, somewhere else.
    let elsewhere: URL
    let secrets = FakeSecrets()

    init() throws {
        // Not the temporary folder: it is reached through /private, which the coordinator refuses.
        root = URL.cachesDirectory.appending(
            path: "commonplace-sync-tests/\(UUID().uuidString)", directoryHint: .isDirectory)
        shared = root.appending(path: "Shared", directoryHint: .isDirectory)
        elsewhere = root.appending(path: "Elsewhere", directoryHint: .isDirectory)
        for folder in [shared, elsewhere] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    func start(
        _ name: String, services: KeychainServices? = nil, budget: UInt64 = AppConfig.syncBudgetMilliseconds
    ) throws -> Device {
        try Device(
            paths: AppPaths(root: root.appending(path: name, directoryHint: .isDirectory)),
            shared: [shared, elsewhere], services: services ?? KeychainServices(store: secrets),
            budget: budget)
    }

    func folder(_ label: String, at place: URL? = nil) -> SyncSettings {
        var settings = SyncSettings()
        settings.deviceLabel = label
        settings.sharedFolder = (place ?? shared).path(percentEncoded: false)
        return settings
    }

    func connect(_ device: Device, _ label: String, createNew: Bool, at place: URL? = nil) async {
        let result = await device.sync.connect(folder(label, at: place), createNew: createNew) { _ in }
        #expect(result.status == .done, "\(result.message)")
    }

    func pair() async throws -> (Device, Device) {
        let first = try start("a")
        await connect(first, "Windows PC", createNew: true)
        let second = try start("b")
        await connect(second, "Pixel 7", createNew: false)
        return (first, second)
    }

    func sharedFiles() -> [String] { files(under: shared) }

    func files(under folder: URL) -> [String] {
        let base = folder.path(percentEncoded: false)
        let all = FileManager.default.enumerator(atPath: base)?.compactMap { $0 as? String } ?? []
        return all.filter { name in
            var isFolder: ObjCBool = false
            _ = FileManager.default.fileExists(
                atPath: folder.appending(path: name).path, isDirectory: &isFolder)
            return !isFolder.boolValue
        }.sorted()
    }

    /// So one removal among them is not "many".
    func fill(_ device: Device) throws {
        for index in 1...8 { try device.write("Filler \(index).md", "\(index)\n") }
    }

    func bulk(_ device: Device) throws {
        let text = String(repeating: "made up words\n", count: 1500)
        for index in 1...200 { try device.write("Bulk \(index).md", "\(index)\n" + text) }
    }

    func same(_ first: Device, _ second: Device) {
        #expect(first.names() == second.names())
        for name in first.names() { #expect(first.read(name) == second.read(name), "\(name)") }
    }

    /// Both edited Idea; the second device holds the conflict.
    func conflicted(head: String = "") async throws -> (Device, Device) {
        let (first, second) = try await pair()
        try first.write("Idea.md", head + "start\n")
        try first.write("Other.md", "other\n")
        try await first.syncApproving()
        try await second.syncApproving()
        try first.write("Idea.md", head + "from Windows\n")
        try second.write("Idea.md", head + "from the Pixel\n")
        try await first.syncApproving()
        try await second.syncApproving()
        return (first, second)
    }

    /// A conflict whose second pass could not run, so the copy is not yet seen by a sync.
    func heldConflict(_ how: String) async throws -> (Device, Device, SyncResult) {
        let (first, second) = try await pair()
        try first.write("Idea.md", "start\n")
        try first.write("Other.md", "other\n")
        try await first.syncApproving()
        try await second.syncApproving()
        try first.write("Idea.md", "from Windows\n")
        try second.write("Idea.md", "from the Pixel\n")
        try await first.syncApproving()
        let away = root.appending(path: "Away", directoryHint: .isDirectory)
        second.sync.beforeSecondPass = { [shared] in
            if how == "offline" {
                try? FileManager.default.moveItem(at: shared, to: away)
            } else {
                Task { await second.sync.stop() }
                await until { second.sync.isStopping }
            }
        }
        let result = await second.sync.sync()
        second.sync.beforeSecondPass = {}
        if how == "offline" { try FileManager.default.moveItem(at: away, to: shared) }
        return (first, second, result)
    }
}

/// Another program's hold on a folder, until released. The limit is only so a failed test ends.
private final class OtherWriter: Sendable {
    private let done = DispatchSemaphore(value: 0)

    static func holding(_ folder: URL) async -> OtherWriter {
        let writer = OtherWriter()
        await withCheckedContinuation { taken in
            let intent = NSFileAccessIntent.writingIntent(with: folder, options: [])
            NSFileCoordinator().coordinate(with: [intent], queue: OperationQueue()) { _ in
                taken.resume()
                _ = writer.done.wait(timeout: .now() + 60)
            }
        }
        return writer
    }

    func release() { done.signal() }
}

/// The route PSC is bound to and the one it was bound to before, empty where there is none.
@MainActor private func routes(_ device: Device) -> [String] {
    var database: OpaquePointer?
    var row: OpaquePointer?
    defer {
        sqlite3_finalize(row)
        sqlite3_close(database)
    }
    let file = device.paths.pscData.appending(path: "\(AppConfig.syncAppID).sqlite")
    guard
        sqlite3_open_v2(file.path(percentEncoded: false), &database, SQLITE_OPEN_READONLY, nil) == SQLITE_OK,
        sqlite3_prepare_v2(database, "SELECT route, base_route FROM scope WHERE slot = 1", -1, &row, nil)
            == SQLITE_OK,
        sqlite3_step(row) == SQLITE_ROW
    else { return [] }
    return (0..<2).map { sqlite3_column_text(row, $0).map { String(cString: $0) } ?? "" }
}

@Suite(.serialized) @MainActor struct SyncTests {
    // MARK: The gate

    @Test func theAppCoordinatesExactlyTheLibraryAndPscData() throws {
        let world = try World()
        let paths = try AppPaths(root: world.root.appending(path: "plain", directoryHint: .isDirectory))
        let store = try NoteStore(paths: paths)
        #expect(store.managedDirectories == [paths.library, paths.pscData])
    }

    @Test func everyWriteIsRefusedWhileTheLeaseIsHeldAndNothingChanges() throws {
        let world = try World()
        let device = try world.start("a")
        let note = try device.store.create(title: "Kept", folder: "")
        let before = world.files(under: device.paths.library)
        device.store.gate.hold()
        #expect(throws: LibraryBusy.self) { try device.store.create(title: "New", folder: "") }
        #expect(throws: LibraryBusy.self) {
            try device.store.save(note.meta.id, text: note.text + "more", baseHash: note.hash)
        }
        #expect(throws: LibraryBusy.self) { try device.store.rename(note.meta.id, to: "Other") }
        #expect(throws: LibraryBusy.self) { try device.store.delete(note.meta.id) }
        #expect(throws: LibraryBusy.self) { try device.store.pin(note.meta.id) }
        #expect(throws: LibraryBusy.self) { try device.store.ensureFolder("Sub") }
        device.store.gate.release()
        #expect(world.files(under: device.paths.library) == before)
        #expect(try device.store.read(note.meta.id).text == note.text)
    }

    /// A second reading after the sync's own release would tell the reminders twice.
    @Test func aSyncReadsTheLibraryAgainOnce() async throws {
        let (world, first, second) = try await synced()
        _ = world
        try first.write("New.md", "- [ ] call\n")
        try await first.syncOk()
        var readings = 0
        second.notes.tasksMayHaveChanged = { readings += 1 }

        try await second.syncOk()

        #expect(readings == 1)
        #expect(second.notes.notes.contains { $0.meta.title == "New" })
    }

    @Test func heldWritesKeepTypingAndBlockMoves() async throws {
        let world = try World()
        let device = try world.start("a")
        try device.write("Idea.md", "start\n")
        try await device.openTitled("Idea")
        #expect(await device.notes.holdWrites())
        device.type("typed\n")
        _ = await device.notes.save()
        #expect(device.read("Idea.md") == "start\n")
        #expect(world.files(under: device.paths.recovered).count == 1)
        await device.notes.deleteOpenNote()
        #expect(device.read("Idea.md") == "start\n")
        await device.notes.releaseWrites()
        #expect(device.read("Idea.md")?.hasSuffix("start\ntyped\n") == true)
        #expect(world.files(under: device.paths.recovered).isEmpty)
    }

    @Test func textTypedDuringASyncThatChangedTheFileBecomesACopy() async throws {
        let world = try World()
        let (first, second) = try await world.pair()
        try first.write("Idea.md", "start\n")
        try await first.syncApproving()
        try await second.syncApproving()
        try await second.openTitled("Idea")
        try first.write("Idea.md", "from Windows\n")
        try await first.syncApproving()
        second.sync.afterSync = {
            second.type("typed during the sync\n")
            _ = await second.notes.save()
        }
        try await second.syncApproving()
        let texts = second.names().compactMap { second.read($0) }
        #expect(texts.contains("from Windows\n"))
        #expect(texts.contains { $0.hasSuffix("typed during the sync\n") })
    }

    @Test func textHeldWhenTheAppDiedIsStillThereAfterTheNextSave() async throws {
        let world = try World()
        let before = try world.start("a")
        try before.write("Idea.md", "start\n")
        try await before.openTitled("Idea")
        #expect(await before.notes.holdWrites())
        before.type("typed during a sync\n")
        _ = await before.notes.save()
        try Data("an earlier one\n".utf8).write(to: before.paths.recovered.appending(path: "held-earlier.md"))
        // Dropped without a release, as a crash would. The same folder opens again.
        let after = try world.start("a")
        await after.notes.start()
        let shown = try #require(after.notes.notice?.files)
        #expect(shown.count == 2)
        let kept = try #require(
            shown.first { (try? String(contentsOf: $0, encoding: .utf8))?.hasSuffix("sync\n") == true })
        try await after.openTitled("Idea")
        #expect(await after.notes.holdWrites())
        after.type("typed again\n")
        _ = await after.notes.save()
        await after.notes.releaseWrites()
        #expect(try String(contentsOf: kept, encoding: .utf8).hasSuffix("typed during a sync\n"))
        #expect(world.files(under: after.paths.recovered).sorted() == shown.map(\.lastPathComponent).sorted())
    }

    @Test func aRefusedRemovalLeavesTheOriginalAsItWas() async throws {
        let world = try World()
        let (_, second) = try await world.conflicted()
        second.store.holds = { _, _, deletion in deletion ? "held" : nil }
        let before = second.names().map { second.read($0) }
        #expect(try second.apply(.keepThisDevice) == .held)
        #expect(second.names().map { second.read($0) } == before)
    }

    @Test func aConnectionWhoseSettingsCannotBeSavedIsNotKept() async throws {
        let world = try World()
        let device = try world.start("a")
        try FileManager.default.createDirectory(
            at: device.paths.syncSettings, withIntermediateDirectories: true)
        let result = await device.sync.connect(world.folder("Mac"), createNew: true) { _ in }
        #expect(result.message == SyncMessages.notKept)
        #expect(device.sync.settings == nil)
        #expect(!device.sync.awaitsFirstSync)
        await world.connect(device, "Mac", createNew: false)
    }

    @Test func aFailedSignInAgainKeepsTheEarlierConnection() async throws {
        let world = try World()
        let device = try world.start("a")
        await world.connect(device, "Mac", createNew: true)
        try await device.syncApproving()
        let file = device.paths.syncSettings.path(percentEncoded: false)
        let earlier = try #require(device.sync.settings)
        let saved = try Data(contentsOf: device.paths.syncSettings)
        // A locked file refuses both the new write and a removal.
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: file)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: file) }
        let result = await device.sync.connect(earlier, createNew: false) { _ in }
        #expect(result.message == SyncMessages.signInNotSaved)
        #expect(device.sync.settings == earlier)
        #expect(try Data(contentsOf: device.paths.syncSettings) == saved)
        try await device.syncApproving()
    }

    @Test(arguments: [ConflictChoice.keepThisDevice, .keepOther])
    func theVersionCalledThisMacsIsWhatThisMacTyped(_ choice: ConflictChoice) async throws {
        let world = try World()
        // With an id already there, a save adds nothing of its own.
        let head = "---\nid: 44444444-4444-4444-8444-444444444444\n---\n"
        let (first, second) = try await world.conflicted(head: head)
        // Only the device that made the copy lists the conflict, so "this Mac" is always the copy's maker.
        #expect(first.sync.conflicts() == [])
        let shown = try #require(second.resolver.open(try second.conflict()))
        #expect(shown.thisMac.text == head + "from the Pixel\n")
        #expect(shown.other.text == head + "from Windows\n")
        #expect(try second.apply(choice) == .done)
        let kept = choice == .keepThisDevice ? shown.thisMac.text : shown.other.text
        #expect(second.read("Idea.md") == kept)
        #expect(second.copyName == nil)
    }

    @Test func aLibraryReachedThroughALinkIsNamedNotCalledBusy() async throws {
        let world = try World()
        let real = world.root.appending(path: "real", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(
            at: world.root.appending(path: "linked"), withDestinationURL: real)
        let device = try world.start("linked/a")
        let result = await device.sync.connect(world.folder("Mac"), createNew: true) { _ in }
        #expect(result.message == SyncMessages.unsupportedPlace)
    }

    // MARK: Carrying notes

    @Test func connectSendsNothingAndSyncCarriesExactBytes() async throws {
        let world = try World()
        let first = try world.start("a")
        let exact =
            "\u{FEFF}---\r\nid: 11111111-1111-4111-8111-111111111111\r\nextra: kept\r\n---\r\nbody\r\n"
        try first.write("Exact.md", exact)
        try first.write(".cp-tmp-left.md", "temporary\n")
        try first.write("picture.png", "not a note\n")
        await world.connect(first, "Windows PC", createNew: true)
        #expect(!world.sharedFiles().contains { $0.hasSuffix("Exact.md") })
        try await first.syncApproving()
        #expect(!world.sharedFiles().contains { $0.contains(".cp-tmp-") || $0.hasSuffix(".png") })
        let second = try world.start("b")
        await world.connect(second, "Pixel 7", createNew: false)
        try await second.syncApproving()
        #expect(try Data(contentsOf: second.file("Exact.md")) == Data(exact.utf8))
        let again = try #require(try await first.syncApproving().report)
        #expect(again.uploaded + again.downloaded + again.deleted + again.renamed == 0)
    }

    @Test func anEditComesBackAndTheOpenNoteReloads() async throws {
        let world = try World()
        let (first, second) = try await world.pair()
        try first.write("Idea.md", "start\n")
        try await first.syncApproving()
        try await second.syncApproving()
        try await first.openTitled("Idea")
        try second.write("Idea.md", "changed there\n")
        try await second.syncApproving()
        try await first.syncApproving()
        #expect(first.page.text == "changed there\n")
    }

    @Test func deleteTravelsAndARestoreIsNotRemovedAgain() async throws {
        let (world, first, second) = try await synced()
        let bytes = try Data(contentsOf: first.file("Idea.md"))
        try await first.remove("Idea")
        try await first.syncApproving()
        try await second.syncApproving()
        #expect(second.read("Idea.md") == nil)
        try bytes.write(to: first.file("Idea.md"))  // Restored from the Trash.
        try await first.syncApproving()
        try await second.syncApproving()
        try await first.syncApproving()
        #expect(try Data(contentsOf: second.file("Idea.md")) == bytes)
        world.same(first, second)
    }

    @Test func aSecondDeleteAfterARestoreTravels() async throws {
        let (world, first, second) = try await synced()
        try await first.remove("Idea")
        try await first.syncApproving()
        let entry = try #require(try first.store.listDeleted().first)
        await first.notes.restore(entry.deletionId, thenOpen: false)
        try await first.syncApproving()
        try await second.syncApproving()
        try await first.remove("Idea")
        try await first.syncApproving()
        try await second.syncApproving()
        #expect(second.read("Idea.md") == nil)
        world.same(first, second)
    }

    @Test func anEditBeatsADelete() async throws {
        let (world, first, second) = try await synced()
        try second.write("Idea.md", "edited\n")
        try await second.syncApproving()
        try await first.remove("Idea")
        try await first.syncApproving()
        try await second.syncApproving()
        #expect(first.read("Idea.md") == "edited\n")
        world.same(first, second)
    }

    @Test func renamesLoseNothing() async throws {
        let (world, first, second) = try await synced()
        try FileManager.default.moveItem(at: first.file("Idea.md"), to: first.file("Renamed.md"))
        try await first.syncApproving()
        try await second.syncApproving()
        #expect(second.read("Renamed.md") == "start\n")
        #expect(second.read("Idea.md") == nil)
        world.same(first, second)
    }

    @Test func aDeletedRestoredAndRenamedNoteStaysDeletedWhenDeletedAgain() async throws {
        let (world, first, second) = try await synced()
        try await first.remove("Idea")
        try await first.syncApproving()
        let entry = try #require(try first.store.listDeleted().first)
        await first.notes.restore(entry.deletionId, thenOpen: false)
        try FileManager.default.moveItem(at: first.file("Idea.md"), to: first.file("Renamed.md"))
        try await first.syncApproving()
        try await second.syncApproving()
        try await first.remove("Renamed")
        try await first.syncApproving()
        try await second.syncApproving()
        try await first.syncApproving()
        #expect(first.read("Renamed.md") == nil && second.read("Renamed.md") == nil)
        #expect(first.read("Idea.md") == nil && second.read("Idea.md") == nil)
        world.same(first, second)
    }

    @Test func theSameNewNameOnBothDevicesKeepsBoth() async throws {
        let (world, first, second) = try await synced()
        defer { withExtendedLifetime(world) {} }
        try first.write("New.md", "made on Windows\n")
        try second.write("New.md", "made on the Pixel\n")
        try await first.syncApproving()
        try await second.syncApproving()
        try await first.syncApproving()
        let texts = first.names().compactMap { first.read($0) }
        #expect(texts.contains("made on Windows\n") && texts.contains("made on the Pixel\n"))
    }

    @Test func aCaseOnlyRenameAgainstAnEditLosesNothing() async throws {
        let (world, first, second) = try await synced()
        defer { withExtendedLifetime(world) {} }
        #expect(rename(first.file("Idea.md").path, first.file("IDEA.md").path) == 0)
        try second.write("Idea.md", "edited\n")
        try await second.syncApproving()
        try await first.syncApproving()
        try await second.syncApproving()
        for device in [first, second] {
            #expect(device.names().compactMap { device.read($0) }.contains("edited\n"))
        }
    }

    // MARK: Conflicts

    @Test(arguments: [ConflictChoice.keepBoth, .keepThisDevice, .keepOther])
    func aConflictKeepsBothUntilTheUserDecides(_ choice: ConflictChoice) async throws {
        let world = try World()
        let head = "---\nid: 22222222-2222-4222-8222-222222222222\n---\n"
        let (first, second) = try await world.conflicted(head: head)
        let copy = try #require(second.copyName)
        #expect(copy.hasPrefix("Idea (conflict Pixel 7 "))
        let mine = try #require(second.read(copy))
        let other = try #require(second.read("Idea.md"))
        #expect(mine.hasSuffix("from the Pixel\n") && other.hasSuffix("from Windows\n"))
        #expect(try second.apply(choice) == .done)
        #expect(second.sync.conflicts() == [])
        switch choice {
        case .keepBoth: #expect(second.read(copy) == mine && second.read("Idea.md") == other)
        case .keepThisDevice:
            #expect(second.read(copy) == nil)
            #expect(second.read("Idea.md")?.hasSuffix("from the Pixel\n") == true)
        case .keepOther: #expect(second.read(copy) == nil && second.read("Idea.md") == other)
        }
        try await second.syncApproving()
        try await first.syncApproving()
        world.same(first, second)
    }

    @Test(arguments: ["offline", "stopped"])
    func choicesDeleteAndRenameAreHeldUntilTheCopyHasBeenSyncedAgain(_ how: String) async throws {
        let world = try World()
        let (_, second, result) = try await world.heldConflict(how)
        #expect(result.message.hasSuffix(SyncMessages.copyHeld), "\(result.message)")
        let copy = try #require(second.copyName)
        #expect(second.sync.isHeld(copy))
        #expect(try second.apply(.keepOther) == .held)
        let title = String(copy.dropLast(3))
        try await second.remove(title)
        #expect(second.read(copy) != nil)
        #expect(second.notes.notice?.message == SyncMessages.copyHeld)
        try await second.openTitled(title)
        second.page.typedTitle = "Renamed"
        _ = await second.notes.save()
        #expect(second.read(copy) != nil)
        try await second.syncApproving()
        #expect(!second.sync.isHeld(copy))
    }

    @Test func decidingRightAfterTheSyncReachesTheOtherDevice() async throws {
        let world = try World()
        let (first, second) = try await world.conflicted()
        let copy = try #require(second.copyName)
        #expect(try second.apply(.keepOther) == .done)
        try await second.syncApproving()
        try await first.syncApproving()
        #expect(first.read(copy) == nil)
        world.same(first, second)
    }

    @Test func anUnreadableListOfSeenCopiesHoldsThemUntilTheNextSync() async throws {
        let world = try World()
        let (_, second) = try await world.conflicted()
        let copy = try #require(second.copyName)
        #expect(!second.sync.isHeld(copy))
        try Data("not json".utf8).write(to: second.paths.syncCopies)
        #expect(second.sync.isHeld(copy))
        try await second.syncApproving()
        #expect(!second.sync.isHeld(copy))
    }

    @Test func aChoiceIsRefusedIfAFileChangedMeanwhile() async throws {
        let world = try World()
        let (_, second) = try await world.conflicted()
        let found = try second.conflict()
        let shown = try #require(second.resolver.open(found))
        try second.write(found.path, "changed meanwhile\n")
        #expect(second.resolver.apply(shown, .keepThisDevice, held: false) == .changed)
        #expect(second.read(found.path) == "changed meanwhile\n")
        #expect(second.read(found.copyPath) != nil)
    }

    @Test(arguments: ["original", "copy", "both", "neither"])
    func aConflictStaysListedWhenAFileIsGoneHere(_ gone: String) async throws {
        let world = try World()
        let (_, second) = try await world.conflicted()
        let found = try second.conflict()
        if gone == "original" || gone == "both" {
            try FileManager.default.removeItem(at: second.file(found.path))
        }
        if gone == "copy" || gone == "both" {
            try FileManager.default.removeItem(at: second.file(found.copyPath))
        }
        #expect(second.sync.conflicts()?.count == 1)
        if gone == "neither" {
            #expect(second.resolver.dismiss(found) == .changed)
        } else {
            #expect(second.resolver.open(found) == nil)
            #expect(second.resolver.dismiss(found) == .done)
            #expect(second.sync.conflicts() == [])
        }
    }

    @Test func aConflictStaysListedWhenTheOtherDeviceDeletesTheOriginal() async throws {
        let world = try World()
        let (first, second) = try await world.conflicted()
        try await first.syncApproving()
        try await first.remove("Idea")
        try await first.syncApproving()
        try await second.syncApproving()
        #expect(second.read("Idea.md") == nil)
        #expect(second.sync.conflicts()?.count == 1)
    }

    @Test func dismissChangesNoFileAndANewFileAtTheCopyPathListsItAgain() async throws {
        let world = try World()
        let (_, second) = try await world.conflicted()
        let found = try second.conflict()
        try FileManager.default.removeItem(at: second.file(found.path))
        let before = second.names()
        let text = second.read(found.copyPath)
        #expect(second.resolver.dismiss(found) == .done)
        #expect(second.names() == before && second.read(found.copyPath) == text)
        let decisions = try String(contentsOf: second.paths.syncDecisions, encoding: .utf8)
        #expect(!decisions.contains("from the Pixel") && !decisions.contains("from Windows"))
        try second.write(found.copyPath, "something else\n")
        #expect(second.sync.conflicts()?.count == 1)
    }

    @Test func aChoiceHoldsOnlyWhileTheCopyPathStaysAsItWas() async throws {
        let world = try World()
        let (_, second) = try await world.conflicted()
        let copy = try #require(second.copyName)
        #expect(try second.apply(.keepBoth) == .done)
        #expect(second.sync.conflicts() == [])
        try second.write(copy, "edited later\n")
        #expect(second.sync.conflicts()?.count == 1)
    }

    @Test func aNewConflictAtTheSamePathsShowsAgainEvenWithTheSameCopy() throws {
        let world = try World()
        let device = try world.start("a")
        try device.write("Copy.md", "copy\n")
        let decisions = ConflictDecisions(file: device.paths.syncDecisions, library: device.paths.library)
        let once = Conflict(path: "Idea.md", copyPath: "Copy.md", pending: false, records: 1)
        try decisions.record(once)
        #expect(decisions.waiting([once]).isEmpty)
        var twice = once
        twice.records = 2
        #expect(decisions.waiting([twice]) == [twice])
        var pending = once
        pending.pending = true
        #expect(decisions.waiting([pending]) == [pending])
        let resolver = ConflictResolver(paths: device.paths, store: device.store)
        #expect(resolver.open(pending) == nil)
        #expect(resolver.dismiss(pending) == .changed)
    }

    @Test func unreadableDecisionsCountEveryConflict() async throws {
        let world = try World()
        let (_, second) = try await world.conflicted()
        #expect(try second.apply(.keepBoth) == .done)
        try Data("not json".utf8).write(to: second.paths.syncDecisions)
        #expect(second.sync.conflicts()?.count == 1)
    }

    @Test func unreadableRecordsAreNeverTreatedAsNoConflicts() async throws {
        let world = try World()
        let (_, second) = try await world.conflicted()
        let records = world.files(under: second.paths.pscData).filter { $0.contains(".sqlite") }
        #expect(!records.isEmpty)
        // As a new run of the app finds it.
        let later = try world.start("b")
        for name in records {
            try Data(String(repeating: "damaged", count: 600).utf8).write(
                to: later.paths.pscData.appending(path: name))
        }
        #expect(later.sync.conflicts() == nil)
    }

    @Test(arguments: [ConflictChoice.keepThisDevice, .keepBoth])
    func aDuplicateIdAfterARestartStillActsOnTheRightFile(_ choice: ConflictChoice) async throws {
        let world = try World()
        let head = "---\nid: 33333333-3333-4333-8333-333333333333\n---\n"
        let (_, second) = try await world.conflicted(head: head)
        let copy = try #require(second.copyName)
        let later = try world.start("b")
        #expect(try later.apply(choice) == .done)
        if choice == .keepThisDevice {
            #expect(later.read(copy) == nil)
            #expect(later.read("Idea.md")?.hasSuffix("from the Pixel\n") == true)
        } else {
            #expect(later.read(copy)?.hasSuffix("from the Pixel\n") == true)
            #expect(later.read("Idea.md")?.hasSuffix("from Windows\n") == true)
        }
    }

    // MARK: Deletions, restarts and stopping

    @Test func manyDeletionsWaitForApproval() async throws {
        let world = try World()
        let (first, second) = try await world.pair()
        for index in 1...30 { try first.write("Note \(index).md", "\(index)\n") }
        try await first.syncApproving()
        try await second.syncApproving()
        for index in 1...29 { try FileManager.default.removeItem(at: first.file("Note \(index).md")) }
        let asked = await first.sync.sync()
        #expect(asked.status == .needsConfirmation)
        #expect(asked.deletions?.count == 29)
        #expect(await first.sync.confirmDeletions(try #require(asked.deletions)).status == .done)
        let received = await second.sync.sync()
        #expect(received.status == .needsConfirmation)
        #expect(second.names().count == 30)
        #expect(await second.sync.confirmDeletions(try #require(received.deletions)).status == .done)
        world.same(first, second)
    }

    @Test func aNewProcessSyncsAndDisconnectKeepsEveryNote() async throws {
        let (world, first, second) = try await synced()
        let later = try world.start("a")
        try later.write("Later.md", "later\n")
        try await later.syncApproving()
        try await second.syncApproving()
        #expect(second.read("Later.md") == "later\n")
        let names = later.names()
        #expect(later.sync.disconnect().status == .done)
        #expect(later.names() == names && later.sync.settings == nil)
        _ = first
    }

    /// The shared folder was called "commonplace" before D-147.
    @Test func theOldFolderNameIsRefusedUntilTheSharedFolderIsRenamed() async throws {
        let (world, first, second) = try await synced()
        let record = world.shared.appending(path: "PSC/apps/commonplace.json")
        let text = try String(contentsOf: record, encoding: .utf8)
        let old = text.replacing(#/"folder"\s*:\s*"Commonplace"/#, with: #""folder":"commonplace""#)
        #expect(old != text)
        try Data(old.utf8).write(to: record)
        try FileManager.default.moveItem(
            at: world.shared.appending(path: AppConfig.syncFolderName),
            to: world.shared.appending(path: "commonplace"))
        let names = first.names()
        let shared = world.sharedFiles()
        #expect(shared.contains("commonplace/Idea.md"))

        // A device that was connected before the update.
        let updated = try world.start("a")
        try updated.write("Later.md", "later\n")
        let result = await updated.sync.sync()
        #expect(result.status == .problem)
        #expect(result.message.contains("different folder name"), "\(result.message)")
        #expect(updated.names() == (names + ["Later.md"]).sorted())
        #expect(updated.read("Idea.md") == "start\n")
        #expect(world.sharedFiles() == shared)

        // One that joins afterwards.
        let joining = try world.start("c")
        let refused = await joining.sync.connect(world.folder("Mac"), createNew: false) { _ in }
        #expect(refused.message.contains("different folder name"), "\(refused.message)")
        #expect(joining.sync.settings == nil && world.sharedFiles() == shared)

        // Renaming the shared folder and its record lets every device go on, without reconnecting.
        try FileManager.default.moveItem(
            at: world.shared.appending(path: "commonplace"),
            to: world.shared.appending(path: AppConfig.syncFolderName))
        try Data(text.utf8).write(to: record)
        let sent = try await updated.syncApproving()
        #expect(sent.message.contains("Sent 1, received 0, removed 0, renamed 0."), "\(sent.message)")
        let received = try await second.syncApproving()
        #expect(received.message.contains("Sent 0, received 1, removed 0, renamed 0."), "\(received.message)")
        world.same(updated, second)
        #expect(updated.copyName == nil && second.copyName == nil)
        // A deletion still travels.
        try await second.remove("Idea")
        try await second.syncApproving()
        try await updated.syncApproving()
        #expect(updated.read("Idea.md") == nil && updated.read("Later.md") == "later\n")
    }

    @Test func aStoppedSyncThenASaveLosesNothing() async throws {
        let world = try World()
        let (first, second) = try await world.pair()
        try world.bulk(first)
        // PSC waits for the library while another writer has it, so the stop surely finds it running.
        let writer = await OtherWriter.holding(first.paths.library)
        let running = Task { await first.sync.sync() }
        await until { first.store.gate.isHeld }
        let stopping = Task { await first.sync.stop() }
        await until { first.sync.isStopping }
        writer.release()
        #expect(await stopping.value)
        _ = await running.value
        try await first.openTitled("Bulk 1")
        first.type("after the stop\n")
        _ = await first.notes.save()
        #expect(first.read("Bulk 1.md")?.hasSuffix("after the stop\n") == true)
        try await first.syncApproving()
        try await second.syncApproving()
        world.same(first, second)
    }

    @Test func typingDuringALastStepThatCannotStopIsKept() async throws {
        let (world, first, _) = try await synced()
        defer { withExtendedLifetime(world) {} }
        try first.write("Other.md", "new\n")
        try await first.openTitled("Idea")
        let latch = Latch()
        first.sync.afterSync = { await latch.wait() }
        let running = Task { await first.sync.sync() }
        await until { latch.reached }
        #expect(await first.sync.stop() == false)
        first.type("typed at the end\n")
        _ = await first.notes.save()
        #expect(first.notes.keepRecoveryCopy())
        #expect(first.read("Idea.md") == "start\n")
        latch.open()
        let result = await running.value
        #expect(result.message.hasPrefix("Sent 1,"), "\(result.message)")
        #expect(first.read("Idea.md")?.hasSuffix("start\ntyped at the end\n") == true)
    }

    @Test func aSyncOverItsTimeLimitEndsAndSavingWorksAgain() async throws {
        let world = try World()
        let first = try world.start("a", budget: 1)
        await world.connect(first, "Windows PC", createNew: true)
        try world.bulk(first)
        let result = await first.sync.sync()
        #expect(result.status == .cancelled, "\(result.message)")
        #expect(result.message.hasPrefix("The sync stopped on its own after "))
        _ = try first.store.create(title: "After", folder: "")
    }

    @Test func theStoppedOnItsOwnMessageCountsWholeSeconds() {
        #expect(
            SyncMessages.stoppedOnItsOwn(after: .zero)
                == "The sync stopped on its own after 1 second. Your notes are safe. Try again.")
        #expect(SyncMessages.stoppedOnItsOwn(after: .milliseconds(120_004)).contains("after 121 seconds."))
    }

    // MARK: Before the first sync

    @Test func afterReconnectingRemovalsWaitForASyncAndThenTravel() async throws {
        let (world, first, second) = try await synced()
        #expect(first.sync.disconnect().status == .done)
        await world.connect(first, "Windows PC", createNew: false)
        try await first.remove("Idea")
        #expect(first.notes.notice?.message == SyncMessages.beforeDeletion)
        try await first.openTitled("Idea")
        first.page.typedTitle = "Renamed"
        _ = await first.notes.save()
        #expect(first.read("Idea.md") == "start\n")
        #expect(first.sync.awaitsFirstSync)
        try await first.syncApproving()
        try await first.remove("Idea")
        try await first.syncApproving()
        try await second.syncApproving()
        #expect(second.read("Idea.md") == nil && first.read("Idea.md") == nil)
    }

    @Test func aFirstSyncThatFailsOrStopsKeepsRemovalsWaiting() async throws {
        let world = try World()
        let first = try world.start("a")
        try first.write("Idea.md", "start\n")
        await world.connect(first, "Windows PC", createNew: true)
        try FileManager.default.removeItem(at: world.shared)
        #expect(await first.sync.sync().status != .done)
        #expect(first.sync.awaitsFirstSync)
        try await first.remove("Idea")
        #expect(first.read("Idea.md") == "start\n")
    }

    @Test func anUnreadableConnectionKeepsRemovalsWaiting() async throws {
        let (world, _, _) = try await synced()
        let broken = try AppPaths(root: world.root.appending(path: "a", directoryHint: .isDirectory))
        try Data("not json".utf8).write(to: broken.syncSettings)
        let later = try world.start("a")
        #expect(later.sync.awaitsFirstSync)
        try await later.remove("Idea")
        #expect(later.read("Idea.md") == "start\n")
    }

    // MARK: Sync, then disconnect

    @Test func syncThenDisconnectPublishesADeleteSoItStaysDeleted() async throws {
        let (world, first, second) = try await synced()
        try await first.remove("Idea")
        #expect(await first.sync.syncThenDisconnect { _ in true }.status == .done)
        #expect(first.sync.settings == nil)
        await world.connect(first, "Windows PC", createNew: false)
        try await first.syncApproving()
        try await second.syncApproving()
        #expect(first.read("Idea.md") == nil && second.read("Idea.md") == nil)
    }

    @Test func syncThenDisconnectStaysConnectedWhenRemovalsAreDeclined() async throws {
        let world = try World()
        let first = try world.start("a")
        for index in 1...30 { try first.write("Note \(index).md", "\(index)\n") }
        await world.connect(first, "Windows PC", createNew: true)
        try await first.syncApproving()
        for index in 1...29 { try FileManager.default.removeItem(at: first.file("Note \(index).md")) }
        let result = await first.sync.syncThenDisconnect { _ in false }
        #expect(result.status == .problem && first.sync.settings != nil)
    }

    @Test func syncThenDisconnectStaysConnectedWhenTheSyncFails() async throws {
        let (world, first, _) = try await synced()
        try FileManager.default.removeItem(at: world.shared)
        let result = await first.sync.syncThenDisconnect { _ in true }
        #expect(result.message.hasPrefix("Still connected."), "\(result.message)")
        #expect(first.sync.settings != nil)
    }

    @Test func syncThenDisconnectStaysConnectedUntilAConflictIsDecided() async throws {
        let world = try World()
        let (_, second) = try await world.conflicted()
        let result = await second.sync.syncThenDisconnect { _ in true }
        #expect(result.message.hasPrefix("Still connected"), "\(result.message)")
        #expect(second.sync.settings != nil)
        let found = try second.conflict()
        try FileManager.default.removeItem(at: second.file(found.copyPath))
        #expect(second.resolver.dismiss(found) == .done)
        #expect(await second.sync.syncThenDisconnect { _ in true }.status == .done)
        #expect(second.sync.settings == nil)
    }

    @Test func aSyncWithUnknownConflictsStaysConnected() {
        var result = SyncResult(status: .done, message: "Sent 0.", report: report())
        #expect(SyncController.whyStillConnected(result) == nil)
        result.conflictsUnknown = true
        #expect(SyncController.whyStillConnected(result)?.contains("conflicts could not be checked") == true)
    }

    @Test func aSyncThatWasStoppedStaysConnected() {
        let result = SyncController.failure(PscError.Cancelled)
        #expect(result.status == .cancelled)
        #expect(SyncController.whyStillConnected(result)?.hasPrefix("Still connected.") == true)
    }

    @Test func anIncompleteSyncIsNotTreatedAsSent() {
        for (incomplete, stale) in [(true, false), (false, true)] {
            let partial = report(incomplete: incomplete, stale: stale)
            #expect(!SyncController.sawEverything(partial))
            let result = SyncResult(status: .done, message: "Sent 0.", report: partial)
            #expect(SyncController.whyStillConnected(result) != nil)
        }
    }

    @Test func syncThenDisconnectStaysConnectedWhenTheSyncIsStopped() async throws {
        let world = try World()
        let (first, _) = try await world.pair()
        try world.bulk(first)
        let limited = SyncController(
            paths: first.paths, store: first.store, notes: first.notes,
            services: KeychainServices(store: world.secrets), budget: 1)
        let result = await limited.syncThenDisconnect { _ in true }
        #expect(result.status == .problem, "\(result.message)")
        #expect(
            result.message.hasPrefix("Still connected. The sync stopped on its own after "),
            "\(result.message)")
        #expect(FileManager.default.fileExists(atPath: first.paths.syncSettings.path(percentEncoded: false)))
    }

    // Mac only until the other apps move their PSC pin: D-140.
    @Test(arguments: [false, true])
    func aDeleteNotSyncedBeforeDisconnectingTravelsAfterReconnecting(_ afterReconnecting: Bool) async throws {
        let (world, first, second) = try await synced()
        if !afterReconnecting { try await first.remove("Idea") }
        #expect(first.sync.disconnect().status == .done)
        try await second.syncOk()
        #expect(second.read("Idea.md") != nil)  // Nothing is sent while disconnected.
        await world.connect(first, "Windows PC", createNew: false)
        // Removed by another program, before the first sync.
        if afterReconnecting { try FileManager.default.removeItem(at: first.file("Idea.md")) }
        try await first.syncApproving()
        try await second.syncApproving()
        #expect(first.read("Idea.md") == nil && second.read("Idea.md") == nil)
    }

    @Test func anotherDevicesEditWinsOverADeleteMadeWhileDisconnected() async throws {
        let (world, first, second) = try await synced()
        try await first.remove("Idea")
        #expect(first.sync.disconnect().status == .done)
        try second.write("Idea.md", "edited meanwhile\n")
        try await second.syncOk()
        await world.connect(first, "Windows PC", createNew: false)
        try await first.syncApproving()
        try await second.syncApproving()
        #expect(first.read("Idea.md") == "edited meanwhile\n")
        #expect(second.read("Idea.md") == "edited meanwhile\n")
    }

    @Test func anotherSharedCopyIsRefusedAndGetsNoDeletions() async throws {
        let (world, first, _) = try await synced()
        let other = try world.start("c")
        await world.connect(other, "Other Mac", createNew: true, at: world.elsewhere)
        try other.write("Idea.md", "start\n")
        try await other.syncOk()
        try await first.remove("Idea")
        #expect(first.sync.disconnect().status == .done)
        let result = await first.sync.connect(
            world.folder("Windows PC", at: world.elsewhere), createNew: false
        ) { _ in }
        #expect(result.status == .problem, "\(result.message)")
        try await other.syncOk()
        #expect(other.read("Idea.md") == "start\n")
    }

    // The same shared copy in another place: PSC forgets what was shared.
    @Test func aMovedSharedCopyGetsNoDeletions() async throws {
        let (world, first, _) = try await synced()
        try FileManager.default.removeItem(at: world.elsewhere)
        try FileManager.default.copyItem(at: world.shared, to: world.elsewhere)
        try await first.remove("Idea")
        #expect(first.sync.disconnect().status == .done)
        await world.connect(first, "Windows PC", createNew: false, at: world.elsewhere)
        #expect(first.sync.awaitsFirstSync)
        try await first.syncOk()
        #expect(first.read("Idea.md") == "start\n")
    }

    @Test func manyDeletionsAfterReconnectingStillWaitForApproval() async throws {
        let (world, first, second) = try await synced()
        #expect(first.sync.disconnect().status == .done)
        for index in 1...8 { try await first.remove("Filler \(index)") }
        await world.connect(first, "Windows PC", createNew: false)
        let result = await first.sync.sync()
        #expect(result.status == .needsConfirmation, "\(result.message)")
        try await second.syncOk()
        #expect(second.names().count == 9)
    }

    // MARK: Sign-in and privacy

    @Test func aCancelledConnectLeavesNothingConnected() async throws {
        let world = try World()
        let device = try world.start("a")
        let latch = Latch()
        device.sync.beforeCompleteConnect = { await latch.wait() }
        let connecting = Task {
            await device.sync.connect(world.folder("Windows PC"), createNew: true) { _ in }
        }
        await until { latch.reached }
        device.sync.cancelConnect()
        #expect(await connecting.value.status == .cancelled)
        latch.open()
        // The connection still goes through, and is then undone without telling anyone. PSC records
        // the route it let go of, so this is only true once both have happened.
        await until { routes(device) == ["", "folder"] }
        #expect(device.sync.settings == nil && !device.sync.isConnecting)
        #expect(
            !FileManager.default.fileExists(atPath: device.paths.syncSettings.path(percentEncoded: false)))
    }

    @Test func anExpiredSignInAsksToSignInAgain() {
        let result = SyncController.failure(PscError.AuthExpired)
        #expect(result.status == .signInAgain && result.message == "Sign in again.")
    }

    @Test func privateDataIsNeverShared() async throws {
        let (world, first, _) = try await synced()
        try await first.remove("Idea")
        try await first.syncApproving()
        let shared = world.sharedFiles()
        #expect(
            !shared.contains {
                $0.contains("sync.json") || $0.contains("recovered") || $0.contains("history")
            })
    }

    @Test func offlineGitHubSaysSoAndLeaksNothing() async throws {
        let world = try World()
        world.secrets.fallback = Data(#"{"accessToken":"sentinel-token"}"#.utf8)
        let device = try world.start("a", services: KeychainServices(store: world.secrets, offline: { true }))
        var settings = SyncSettings()
        (settings.owner, settings.repository, settings.clientId) = ("someone", "notes", "client")
        let result = await device.sync.connect(settings, createNew: false) { _ in }
        #expect(result.message == "You're offline. Your notes are safe; sync when you're back online.")
        #expect(device.sync.settings == nil)
        for name in world.files(under: world.root) {
            let data = (try? Data(contentsOf: world.root.appending(path: name))) ?? Data()
            #expect(data.range(of: Data("sentinel-token".utf8)) == nil, "\(name)")
        }
    }

    @Test func noErrorMessageRepeatsWhatAnErrorCarries() {
        let secret = "sentinel-secret"
        let errors: [PscError] = [
            .Offline, .AuthExpired, .RateLimited(retryAfterSeconds: 1), .QuotaExceeded, .PermissionDenied,
            .ProviderError(httpStatus: 500),
            .ConfirmationRequired(pendingDeletions: 1, totalFiles: 2, batchId: secret),
            .StaleDeletionBatch, .UpdateRequired(foundFormat: 2, supportedFormat: 1),
            .RouteMismatch(expectedRoute: secret, requestedRoute: secret),
            .FolderNameConflict(folder: secret, ownerAppId: secret), .PublicRepoRejected,
            .FileTooLarge(path: secret, sizeBytes: 2, maxBytes: 1), .Cancelled, .SyncInProgress,
            .InvalidConfig(field: secret), .CorruptMetadata(path: secret), .StorageError, .NotConnected,
            .CredentialStorage, .GuardUnavailable, .LocalCleanupFailed, .WrongScope, .PendingRecovery,
        ]
        for error in errors {
            let message = SyncController.failure(error).message
            #expect(!message.isEmpty && !message.contains(secret))
        }
    }

    // MARK: Only on the Mac

    @Test func aQuickStickyReloadsAfterASyncAndKnowsWhenItsNoteIsGone() async throws {
        let world = try World()
        let (first, second) = try await world.pair()
        try world.fill(first)
        let capture = QuickCapture(
            store: first.store, drafts: QuickDraftStore(folder: first.paths.state.appending(path: "drafts")))
        try capture.type("quick\n")
        try capture.save()
        try await first.syncApproving()
        try await second.syncApproving()
        let name = try #require(second.names().first { !$0.hasPrefix("Filler") })
        try second.write(name, try #require(second.read(name)) + "more\n")
        try await second.syncApproving()
        try await first.syncApproving()
        #expect(capture.reload(ifStill: { true }) == .changed)
        try FileManager.default.removeItem(at: second.file(name))
        try await second.syncApproving()
        try await first.syncApproving()
        #expect(capture.reload(ifStill: { true }) == .gone)
    }

    @Test func aFolderIsNeitherMovedNorDeletedWhileWritesAreHeld() async throws {
        let (world, first, _) = try await synced()
        try first.write("Box/Inside.md", "inside\n")
        try await first.syncApproving()
        await first.notes.refresh()
        let plan = try #require(first.notes.folderDeletion("Box"))
        #expect(await first.notes.holdWrites())
        let before = world.files(under: first.paths.library)
        await first.notes.deleteFolder(plan)
        #expect(await first.notes.moveContainer("Box", toParent: "", as: "Chest") == false)
        #expect(world.files(under: first.paths.library) == before)
        await first.notes.releaseWrites()
    }

    @Test func aRefusedKeychainIsUnavailableAndASignInItWouldNotTakeIsKeptAndWrittenLater() throws {
        let secrets = FakeSecrets()
        let services = KeychainServices(store: secrets)
        secrets.refuses = true
        guard case .unavailable = services.loadGithubCredential(connection: "one") else {
            Issue.record("A refused read was not unavailable.")
            return
        }
        services.beginHold()
        let credential = GitHubCredential(accessToken: "made-up", refreshToken: nil, expiresAt: nil)
        #expect(!services.saveGithubCredential(connection: "one", credential: credential))
        guard case .available = services.loadGithubCredential(connection: "one") else {
            Issue.record("The renewed sign-in was not kept for this run.")
            return
        }
        secrets.refuses = false
        services.endHold()
        #expect(try secrets.read("one") != nil)
        #expect(secrets.prompts == [false, true])
    }

    @Test func theAppPutsNoNoteInAHiddenFolder() async throws {
        let world = try World()
        let (_, second) = try await world.conflicted()
        #expect(try second.apply(.keepOther) == .done)
        try await second.remove("Idea")
        let hidden = world.files(under: second.paths.library).filter { name in
            name.hasSuffix(".md") && name.split(separator: "/").dropLast().contains { $0.hasPrefix(".") }
                && !name.hasPrefix(".commonplace/")
        }
        #expect(hidden.isEmpty, "\(hidden)")
    }

    @Test func aChoiceMadeOverUnsavedTypingSavesItAndAsksAgain() async throws {
        let world = try World()
        let (_, second) = try await world.conflicted()
        let model = SyncScreenModel(
            sync: second.sync, notes: second.notes, paths: second.paths, store: second.store)
        let shown = try #require(second.resolver.open(try second.conflict()))
        try await second.openTitled("Idea")
        second.type("typed over the sheet\n")

        #expect(await model.apply(shown, .keepOther) == .changed)
        #expect(second.read("Idea.md")?.contains("typed over the sheet") == true)
        #expect(second.copyName != nil)
    }

    // MARK: Helpers

    /// Two devices that both hold Idea and the filler notes.
    private func synced() async throws -> (World, Device, Device) {
        let world = try World()
        let (first, second) = try await world.pair()
        try world.fill(first)
        try first.write("Idea.md", "start\n")
        try await first.syncApproving()
        try await second.syncApproving()
        return (world, first, second)
    }

    private func report(incomplete: Bool = false, stale: Bool = false) -> SyncReport {
        SyncReport(
            uploaded: 0, downloaded: 0, deleted: 0, renamed: 0, conflicts: [], unsupportedFiles: [],
            unavailableFiles: [], unexpectedMetadata: [], pendingDeletions: [], staleFullReconcile: stale,
            incompleteListing: incomplete, error: nil, nextSuggestedSyncAt: nil)
    }

    @Test(arguments: [
        ("github_repository", "repository owner or name"),
        ("github_branch", "branch name"),
        ("provider_client_ids", "client ID"),
        ("device_label", "name for this Mac"),
        ("app_folder_name", "different folder name"),
        ("data_dir", "not in what you typed. Please report it with this name: data_dir."),
    ])
    func aRefusedDetailIsNamed(field: String, says: String) {
        #expect(SyncMessages.describe(.InvalidConfig(field: field)).contains(says))
    }

    @Test func pastedLookAlikesAreCleaned() {
        var typed = SyncSettings()
        typed.owner = "\u{FEFF}some\u{2011}one\u{200B}\u{00A0}"
        typed.branch = "notes\u{2013}old\u{200B}"
        let clean = typed.trimmed()
        #expect(clean.owner == "some-one")
        #expect(clean.branch == "notes\u{2013}old")
    }
}
