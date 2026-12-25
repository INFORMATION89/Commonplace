import CommonplaceCore
import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

// Deleting a binder or book, on a real library folder. Synthetic notes only.

/// The core keeps an id line only when it is a real id.
private func real(_ name: String) -> String {
    let number = ["a": 1, "b": 2, "c": 3, "d": 4, "new": 5][name] ?? 9
    return "01900000-0000-7000-8000-00000000000\(number)"
}

/// A real store in a temporary folder, with the model over it.
@MainActor
private struct Library {
    let folder: Folder
    let store: NoteStore
    let page = FakePage()
    let places = MemoryPlaces()
    let model: NotesModel

    init() throws {
        folder = try Folder()
        store = try NoteStore(paths: folder.paths)
        model = NotesModel(
            store: store, page: page, places: places,
            sleep: { _ in try await Task.sleep(for: .seconds(3600)) })
        page.model = model
    }

    func write(_ path: String, _ text: String) throws {
        let file = folder.file(path)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    /// Bytes that a rewrite would change: CRLF, trailing spaces, no last newline.
    func note(_ path: String, _ id: String) throws {
        try write(path, "---\r\nid: \(real(id))\r\n---\r\n\r\nWords of \(id)  \r\nno newline at the end")
    }

    func exists(_ path: String) -> Bool {
        FileManager.default.fileExists(atPath: folder.file(path).path(percentEncoded: false))
    }

    func files() throws -> [String: Data] {
        var all: [String: Data] = [:]
        for path in try store.noteFiles() { all[path] = folder.bytes(path) }
        return all
    }

    func start(roles: [String: LibraryRoles.Role] = [:]) async throws {
        if !roles.isEmpty { try store.saveRoles(try LibraryRoles(roles: roles).text()) }
        await model.start()
    }

    func delete(_ path: String) async throws {
        let plan = try #require(model.folderDeletion(path))
        #expect(await model.deleteFolder(plan) == nil)
    }
}

@MainActor
struct FolderDeleteTests {
    private let roles: [String: LibraryRoles.Role] = [
        "Home": .binder, "Home/Trips": .book, "Home/Trips/Spare": .book, "Homework": .binder,
    ]

    private func nested() async throws -> Library {
        let library = try Library()
        try library.note("Home/A.md", "a")
        try library.note("Home/Trips/B.md", "b")
        try library.note("Home/Trips/Deep/Er/C.md", "c")
        try library.note("Homework/D.md", "d")
        try library.write("Home/.DS_Store", "finder")
        try FileManager.default.createDirectory(
            at: library.folder.file("Home/Trips/Spare"), withIntermediateDirectories: true)
        try await library.start(roles: roles)
        return library
    }

    @Test func nestedFoldersGoAndUndoBringsBackEveryByteAndRole() async throws {
        let library = try await nested()
        defer { library.folder.remove() }
        let details =
            #"{"binders":{"Home":{"color":"wada-carmine"}},"format":1,"order":{"":["Homework","Home"]}}"#
            + "\n"
        _ = try library.store.saveLibrary(details, baseHash: try library.store.readLibrary().hash)
        let before = try library.files()
        #expect(library.model.folderDeletion("Home")?.notes == ["a", "b", "c"].map(real))
        try await library.delete("Home")
        #expect(!library.exists("Home"))
        #expect(library.exists("Homework/D.md"))
        #expect(library.model.binders == ["Homework"])
        #expect(library.model.roles.folders == ["Homework"])
        // Color and order stay in the file.
        #expect(try library.store.readLibrary().text == details)
        await library.model.undoLast()
        #expect(try library.files() == before)
        #expect(library.exists("Home/Trips/Spare"))
        #expect(library.model.roles.folders == ["Home", "Home/Trips", "Home/Trips/Spare", "Homework"])
    }

    @Test func aLaterRestoreBringsTheBinderAndBookBack() async throws {
        let library = try await nested()
        defer { library.folder.remove() }
        let before = try library.files()
        try await library.delete("Home")
        // Another run: nothing is left to Undo.
        let next = NotesModel(store: library.store, page: FakePage(), places: library.places)
        await next.start()
        let entry = try #require(try library.store.listDeleted().first { $0.path == "Home/Trips/B.md" })
        await next.restore(entry.deletionId, thenOpen: false)
        #expect(library.folder.bytes("Home/Trips/B.md") == before["Home/Trips/B.md"])
        #expect(next.roles["Home"] == .binder)
        #expect(next.roles["Home/Trips"] == .book)
        #expect(next.roles["Home/Trips/Spare"] == nil)
        #expect(Array(library.places.roles.keys).sorted() == ["Home/Trips/Spare"])
    }

    @Test func aPlainFolderMadeSinceStaysPlain() async throws {
        let library = try await nested()
        defer { library.folder.remove() }
        try await library.delete("Home/Trips")
        try library.note("Home/Trips/New.md", "new")
        let entry = try #require(try library.store.listDeleted().first { $0.path == "Home/Trips/B.md" })
        await library.model.restore(entry.deletionId, thenOpen: false)
        #expect(library.exists("Home/Trips/B.md"))
        #expect(library.model.roles["Home/Trips"] == nil)
    }

    @Test func aPermanentlyDeletedNoteLeavesTheUndo() async throws {
        let library = try await nested()
        defer { library.folder.remove() }
        try await library.delete("Home")
        let entry = try #require(try library.store.listDeleted().first { $0.path == "Home/A.md" })
        await library.model.purge(entry.deletionId)
        await library.model.undoLast()
        #expect(library.model.notice?.title != "1 note was not restored")
        #expect(library.exists("Home/Trips/B.md"))
        #expect(try library.store.listDeleted().isEmpty)
    }

    @Test func aNewNoteOfTheSameNameIsNeverReplaced() async throws {
        let library = try await nested()
        defer { library.folder.remove() }
        let before = try library.files()
        try await library.delete("Home")
        try library.write("Home/A.md", "new words\n")
        try library.store.saveRoles(try LibraryRoles(roles: ["Home": .book]).text())
        await library.model.undoLast()
        #expect(library.folder.bytes("Home/A.md") == Data("new words\n".utf8))
        #expect(library.folder.bytes("Home/Trips/B.md") == before["Home/Trips/B.md"])
        #expect(try library.store.listDeleted().map(\.path) == ["Home/A.md"])
        #expect(library.model.notice?.title == "1 note was not restored")
        // A role given since is kept.
        #expect(library.model.roles["Home"] == .book)
    }

    @Test func anEmptyFolderGoesAndUndoMakesItAgain() async throws {
        let library = try Library()
        defer { library.folder.remove() }
        try FileManager.default.createDirectory(
            at: library.folder.file("Empty/Inner"), withIntermediateDirectories: true)
        try await library.start(roles: ["Empty": .binder, "Empty/Inner": .book, "Bare": .book])
        try await library.delete("Empty")
        try await library.delete("Bare")
        #expect(!library.exists("Empty"))
        #expect(library.model.roles.folders == [])
        await library.model.undoLast()
        #expect(library.model.roles.folders == ["Bare"])
    }

    @Test func filesThatAreNotNotesAndLinksStayWithTheirFolders() async throws {
        let library = try await nested()
        defer { library.folder.remove() }
        try library.write("Home/Trips/photo.png", "image")
        try library.write("Home/.hidden", "secret")
        let outside = library.folder.root.appending(path: "outside")
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        try Data("theirs".utf8).write(to: outside.appending(path: "keep.md"))
        try FileManager.default.createDirectory(
            at: outside.appending(path: "empty"), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(
            at: library.folder.file("Home/Trips/Deep/link"), withDestinationURL: outside)
        #expect(library.model.folderDeletion("Home")?.hasOtherFiles == true)
        #expect(library.model.folderDeletion("Homework")?.hasOtherFiles == false)
        try await library.delete("Home")
        #expect(library.exists("Home/Trips/photo.png"))
        #expect(library.exists("Home/.hidden"))
        #expect(library.exists("Home/Trips/Deep/link"))
        #expect(
            FileManager.default.fileExists(
                atPath: outside.appending(path: "keep.md").path(percentEncoded: false)))
        #expect(
            FileManager.default.fileExists(
                atPath: outside.appending(path: "empty").path(percentEncoded: false)))
        #expect(!library.exists("Home/Trips/Spare"))
        #expect(!library.exists("Home/Trips/B.md"))
        #expect(library.model.notice?.kind == .warning)
        #expect(library.model.roles["Home"] == .binder)
        #expect(library.model.roles["Home/Trips/Spare"] == nil)
    }

    @Test func oneNoteThatCannotGoStopsAndKeepsTheFolder() async throws {
        let library = try await nested()
        defer { library.folder.remove() }
        let locked = library.folder.file("Home/Trips").path(percentEncoded: false)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: locked)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: locked) }
        let before = try library.files()
        try await library.delete("Home")
        // A goes, B cannot, and nothing after it is touched.
        #expect(!library.exists("Home/A.md"))
        #expect(library.folder.bytes("Home/Trips/B.md") == before["Home/Trips/B.md"])
        #expect(library.folder.bytes("Home/Trips/Deep/Er/C.md") == before["Home/Trips/Deep/Er/C.md"])
        #expect(library.model.roles["Home/Trips/Spare"] == .book)
        #expect(library.model.notice?.message.hasPrefix("1 of 3 notes") == true)
        #expect(library.model.notice?.message.contains("“B” was kept") == true)
        await library.model.undoLast()
        #expect(try library.files() == before)
    }

    @Test func notesThatChangedWhileAskingAreAskedAboutAgain() async throws {
        let library = try await nested()
        defer { library.folder.remove() }
        let plan = try #require(library.model.folderDeletion("Home"))
        try library.note("Home/New.md", "new")
        let again = try #require(await library.model.deleteFolder(plan))
        #expect(again.changed)
        #expect(again.notes == ["a", "b", "c", "new"].map(real))
        #expect(try library.store.listDeleted().isEmpty)
        // Words changed on disk since the count go to Recently Deleted as they are now.
        try library.write("Home/A.md", "---\nid: \(real("a"))\n---\nchanged elsewhere\n")
        let before = try library.files()
        #expect(await library.model.deleteFolder(again) == nil)
        await library.model.undoLast()
        #expect(try library.files() == before)
    }

    @Test func theOpenUnsavedNoteIsSavedFirst() async throws {
        let library = try await nested()
        defer { library.folder.remove() }
        await library.model.openNote(real("b"))
        let session = try #require(library.page.session)
        library.page.text = "---\nid: \(real("b"))\n---\ntyped just now\n"
        library.page.revision = 1
        library.model.pageChanged(session: session, revision: 1)
        try await library.delete("Home")
        #expect(library.model.openID == nil)
        #expect(library.places.value == nil)
        await library.model.undoLast()
        #expect(
            library.folder.bytes("Home/Trips/B.md")
                == Data("---\nid: \(real("b"))\n---\ntyped just now\n".utf8))
    }

    /// Opens B and types into it without saving.
    private func typing(_ library: Library) async throws {
        await library.model.openNote(real("b"))
        let session = try #require(library.page.session)
        library.page.text = "---\nid: \(real("b"))\n---\ntyped just now\n"
        library.page.revision = 1
        library.model.pageChanged(session: session, revision: 1)
    }

    @Test func aSaveThatFailsDeletesNothing() async throws {
        let library = try await nested()
        defer { library.folder.remove() }
        try await typing(library)
        let locked = library.folder.file("Home/Trips").path(percentEncoded: false)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: locked)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: locked) }
        let before = try library.files()
        try await library.delete("Home")
        #expect(try library.files() == before)
        #expect(try library.store.listDeleted().isEmpty)
        #expect(library.model.roles.folders.count == 4)
        #expect(library.model.openID == real("b"))
    }

    @Test func aNoteChangedElsewhereWhileOpenDeletesNothingAndAsksAgain() async throws {
        let library = try await nested()
        defer { library.folder.remove() }
        try await typing(library)
        let elsewhere = Data("---\nid: \(real("b"))\n---\nchanged elsewhere\n".utf8)
        try elsewhere.write(to: library.folder.file("Home/Trips/B.md"))
        let plan = try #require(library.model.folderDeletion("Home"))
        let again = try #require(await library.model.deleteFolder(plan))
        // The save kept both versions, so there is one more note than was counted.
        #expect(again.notes.count == 4)
        #expect(try library.store.listDeleted().isEmpty)
        let kept = try library.files().values
        #expect(kept.contains(elsewhere))
        #expect(kept.contains { String(decoding: $0, as: UTF8.self).contains("typed just now") })
    }

    @Test func aWindowThatCannotLetGoDeletesNothing() async throws {
        let library = try await nested()
        defer { library.folder.remove() }
        library.model.claim = {
            $0 == real("c") ? Notice(kind: .error, title: "Not saved", message: "Try again.") : nil
        }
        let before = try library.files()
        try await library.delete("Home")
        #expect(try library.files() == before)
        #expect(library.model.roles.folders.count == 4)
    }

    @Test func namesThatShareAStartOrDifferByCapitalsStayApart() async throws {
        let library = try await nested()
        defer { library.folder.remove() }
        try await library.delete("Homework")
        #expect(library.exists("Home/A.md"))
        #expect(library.model.roles.folders == ["Home", "Home/Trips", "Home/Trips/Spare"])
        // Capitals only: two folders on a disk that keeps them apart, told apart here by the names alone.
        let rig = Rig()
        rig.store.add("low", title: "Low", in: "work", text: "---\nid: low\n---\n")
        rig.store.add("up", title: "Up", in: "Work", text: "---\nid: up\n---\n")
        await rig.model.start()
        let plan = try #require(rig.model.folderDeletion("Work"))
        #expect(plan.notes == ["up"])
        _ = await rig.model.deleteFolder(plan)
        #expect(rig.store.notes["low"] != nil)
        #expect(rig.store.notes["up"] == nil)
    }

    @Test func theListDoesNotStayInAFolderThatIsGone() async throws {
        let library = try await nested()
        defer { library.folder.remove() }
        await library.model.showScope(.book("Home/Trips"))
        try await library.delete("Home/Trips")
        #expect(library.model.scope == .binder("Home"))
    }
}
