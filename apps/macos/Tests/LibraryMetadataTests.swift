import CommonplaceCore
import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

/// What the library's own files keep when more than one thing changes them.
@MainActor struct LibraryMetadataTests {
    @Test func aBookMadeWhileTheRolesFileChangesKeepsTheOtherChange() async throws {
        let rig = Rig()
        rig.note("a")
        await rig.model.start()
        await rig.model.openNote("a")
        // The roles file gains a binder while the open note is being saved before the book is made.
        rig.page.afterTake = {
            rig.page.afterTake = nil
            rig.store.roles = (try? LibraryRoles(roles: ["Other": .binder]).text()) ?? ""
        }
        #expect(await rig.model.createBook(named: "Japan") == "Japan")
        let stored = try LibraryRoles(text: rig.store.roles)
        #expect(stored["Other"] == .binder && stored["Japan"] == .book)
    }

    @Test func aNameTakenWhileLeavingIsNotGivenANewRole() async throws {
        let rig = Rig()
        rig.note("a")
        await rig.model.start()
        await rig.model.openNote("a")
        rig.page.afterTake = {
            rig.page.afterTake = nil
            rig.store.roles = (try? LibraryRoles(roles: ["Japan": .binder]).text()) ?? ""
        }
        #expect(await rig.model.createBook(named: "japan") == nil)
        #expect(try LibraryRoles(text: rig.store.roles)["Japan"] == .binder)
    }

    @Test func aLinkedAppFolderIsNeverReadOrWrittenThrough() throws {
        let folder = try Folder()
        defer { folder.remove() }
        let outside = FileManager.default.temporaryDirectory.appending(path: "outside-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: outside) }
        let store = try NoteStore(paths: folder.paths)
        try? FileManager.default.removeItem(at: folder.file(AppConfig.appFolder))
        try FileManager.default.createSymbolicLink(
            at: folder.file(AppConfig.appFolder), withDestinationURL: outside)
        #expect(throws: (any Error).self) { try store.saveRoles("{}\n") }
        #expect(throws: (any Error).self) { _ = try store.readRoles() }
        #expect(try FileManager.default.contentsOfDirectory(atPath: outside.path).isEmpty)
    }

    @Test func aKindOfEntryThisAppDoesNotKnowIsNotRemovedByConvertingBack() throws {
        let file =
            "{\n  \"format\" : 1,\n  \"stickies\" : {\n    \"n\" : {\n      \"type\" : \"other\"\n    }\n  }\n}\n"
        // Making it a sticky or converting it back refuses: the file is left as it is.
        #expect(throws: LibraryDetails.Unwritable.self) {
            try LibraryDetails.text(file, sticky: false, note: "n")
        }
        #expect(throws: LibraryDetails.Unwritable.self) {
            try LibraryDetails.text(file, sticky: true, note: "n")
        }
        let ours = try LibraryDetails.text("", sticky: true, note: "m")
        #expect(try LibraryDetails.text(ours, sticky: true, note: "m") == ours)
        #expect(
            LibraryDetails(text: try LibraryDetails.text(ours, sticky: false, note: "m")).stickies["m"] == nil
        )
    }
}
