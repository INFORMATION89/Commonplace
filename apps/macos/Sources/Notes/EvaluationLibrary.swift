import Foundation

/// Opens the evaluation library, and starts it with invented notes only the first time.
@MainActor
enum EvaluationLibrary {
    static func open(_ paths: AppPaths, testSharedFolders: [URL] = []) throws -> NoteStore {
        let isNew = !FileManager.default.fileExists(atPath: paths.library.path(percentEncoded: false))
        let store = try NoteStore(paths: paths, testSharedFolders: testSharedFolders)
        if isNew { try addStarterNotes(to: store) }
        return store
    }

    static func addStarterNotes(to store: any NoteStoring) throws {
        // Oldest first, so the first note is the one at the top of the list.
        for starter in StarterNotes.all.reversed() {
            let made = try store.create(title: starter.title)
            _ = try store.save(made.meta.id, text: made.text + starter.body + "\n", baseHash: made.hash)
        }
    }
}
