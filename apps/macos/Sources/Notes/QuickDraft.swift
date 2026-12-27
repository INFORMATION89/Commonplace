import CommonplaceCore
import Foundation

/// Draft safety for Quick Sticky (D-032 addendum; LIBRARY_UI "Mac Quick Sticky: draft safety"). The window is `App/QuickSticky.swift`.
/// What is typed is written to a private file before the library is touched, and that file is removed only once the
/// same text is in a note.
struct QuickDraft: Codable, Equatable {
    var key = UUID()
    var body = ""
    /// The note made for this capture, its front matter and the hash it was last read with.
    var noteID: String?
    var header = ""
    var baseHash = ""
    /// A title typed in the page, and the paper chosen; nil while neither was.
    var title: String?
    var tint: String?
    /// The title the note was last given, so a later rename elsewhere is not undone.
    var renamed: String?
}

/// Private draft files, one per capture, kept in the State folder. Never in the library, never logged.
struct QuickDraftStore {
    let folder: URL

    private func file(_ key: UUID) -> URL { folder.appending(path: "quick-\(key.uuidString).json") }

    private func ready() throws {
        try FileManager.default.createDirectory(
            at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        // A link could point anywhere: drafts are never written through one.
        guard try folder.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true
        else { throw VaultError.UnsafePath }
    }

    func keep(_ draft: QuickDraft) throws {
        try ready()
        try JSONEncoder().encode(draft).write(to: file(draft.key), options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file(draft.key).path)
    }

    func remove(_ key: UUID) throws {
        guard FileManager.default.fileExists(atPath: file(key).path) else { return }
        try FileManager.default.removeItem(at: file(key))
    }

    /// Drafts left by an earlier run. A file that cannot be read stays where it is.
    func all() -> [QuickDraft] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.filter { $0.hasPrefix("quick-") && $0.hasSuffix(".json") }.sorted().compactMap { name in
            (try? Data(contentsOf: folder.appending(path: name)))
                .flatMap { try? JSONDecoder().decode(QuickDraft.self, from: $0) }
        }
    }
}

/// One capture: at most one note, however often saving has to be tried.
@MainActor final class QuickCapture {
    private(set) var draft: QuickDraft
    private let store: any NoteStoring
    private let drafts: QuickDraftStore
    private var unsaved: Bool
    /// The draft, as it is now, is in its private file.
    private var onDisk: Bool
    /// Called with the note this capture has just written.
    var wrote: ((String) -> Void)?

    /// A new capture, or one restored from its draft file.
    init(store: any NoteStoring, drafts: QuickDraftStore, restoring: QuickDraft? = nil) {
        self.store = store
        self.drafts = drafts
        draft = restoring ?? QuickDraft()
        unsaved = restoring != nil
        onDisk = restoring != nil
    }

    /// False only while there is something to lose and it is in neither the note nor the draft file.
    var isKept: Bool { !hasUnsavedText || onDisk }

    private func keep() throws {
        onDisk = false
        try drafts.keep(draft)
        onDisk = true
    }

    /// A draft that could not be written is written again, even when nothing has changed since.
    private func keepIfNeeded() throws {
        if unsaved, !onDisk { try keep() }
    }

    /// Keeps the text privately. The library is not touched.
    func type(_ body: String) throws {
        if body != draft.body {
            draft.body = body
            (unsaved, onDisk) = (true, false)
        }
        try keepIfNeeded()
    }

    /// Keeps a typed title or a chosen paper with the draft, under the same rule: privately, before the library.
    func set(title: String? = nil, tint: String? = nil) throws {
        let next = (title ?? draft.title, tint ?? draft.tint)
        if next != (draft.title, draft.tint) {
            // A paper alone is not a note: it rides along with the first real input.
            if next.0 != draft.title { unsaved = true }
            (draft.title, draft.tint) = next
            onDisk = false
        }
        try keepIfNeeded()
    }

    /// Use Inherited: no paper of its own.
    func inheritTint() throws {
        guard draft.tint != nil else { return }
        (draft.tint, onDisk) = (nil, false)
        try keepIfNeeded()
    }

    var hasUnsavedText: Bool { unsaved && (draft.noteID != nil || !draft.body.isEmpty || draft.title != nil) }

    /// Puts the text in its note, making the note on the first real input. A capture never typed in makes nothing,
    /// and a cleared one is saved empty, never deleted. On a failure the draft file stays for another try.
    func save() throws {
        guard hasUnsavedText else { return }
        // A draft that cannot be written never stops the text going to the library.
        try? keepIfNeeded()
        if draft.noteID == nil {
            let made = try store.create(title: nil, folder: "")
            draft.noteID = made.meta.id
            draft.header = made.text
            draft.baseHash = made.hash
            try? keep()
        }
        guard let id = draft.noteID else { return }
        do {
            switch try store.save(id, text: draft.header + draft.body, baseHash: draft.baseHash) {
            case .saved(let note):
                draft.baseHash = note.hash
            case .conflict(let copy):
                // Someone else changed the note: theirs stays, and the capture carries on in the copy.
                draft.noteID = copy.meta.id
                draft.header = Self.header(of: copy.text)
                draft.baseHash = copy.hash
            }
        } catch VaultError.NotFound {
            // The note was removed, or is in Recently Deleted: that one stays where it is, and the next try makes a new one for the same text.
            (draft.noteID, draft.renamed) = (nil, nil)
            try? keep()
            throw VaultError.NotFound
        }
        // After the rename too, and even when that is refused: the text is in the note.
        defer {
            if let current = draft.noteID {
                // After a conflict the note it came from holds someone else's text, which is news too.
                if current != id { wrote?(id) }
                wrote?(current)
            }
        }
        // Recorded before the rename: a restart after a refused title carries on in the same note.
        try? keep()
        // A title that is taken keeps the draft, so it can be changed and saved again.
        if let title = draft.title, title != draft.renamed, let id = draft.noteID {
            do {
                _ = try store.rename(id, to: title)
            } catch is SyncHold {
                // The text is in the note; the title waits in the draft until a sync.
                return
            }
            draft.renamed = title
        }
        unsaved = false
        // The text is in the note. A draft left behind is only offered again.
        try? drafts.remove(draft.key)
    }

    enum Reload { case unchanged, changed, gone }

    /// Reads the note again after a sync. Only with nothing unsaved, so nothing typed is replaced.
    func reload(ifStill untouched: () -> Bool) -> Reload {
        guard !hasUnsavedText, let id = draft.noteID else { return .unchanged }
        do {
            let latest = try store.read(id)
            guard latest.hash != draft.baseHash, untouched() else { return .unchanged }
            draft.header = Self.header(of: latest.text)
            draft.body = String(latest.text.dropFirst(draft.header.count))
            draft.baseHash = latest.hash
            (draft.title, draft.renamed) = (latest.meta.title, latest.meta.title)
            return .changed
        } catch VaultError.NotFound {
            return .gone
        } catch {
            return .unchanged
        }
    }

    /// The front matter of a note, which holds its id: the copy's own, never the original's.
    static func header(of text: String) -> String {
        guard text.hasPrefix("---\n"), let end = text.range(of: "\n---\n") else { return "" }
        return String(text[..<end.upperBound])
    }
}

/// Which draft Quick Sticky opens. One that could not be saved into the note the main window holds is set aside while
/// that note stays open, so a new capture is always within reach.
struct QuickQueue {
    private var held: Set<UUID> = []

    mutating func hold(_ key: UUID) { held.insert(key) }

    func next(_ drafts: [QuickDraft], openID: String?) -> QuickDraft? {
        drafts.first { !(held.contains($0.key) && $0.noteID == openID) }
    }
}
