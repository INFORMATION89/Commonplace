import CommonplaceCore
import Foundation
import Observation

/// The note list, Recently Deleted and the one open note.
///
/// Everything runs on the main actor, so no save, switch or delete can overlap
/// another.
@MainActor
@Observable
final class NotesModel {
    private let store: NoteStore
    private let autosaveDelay: Duration
    @ObservationIgnored private var autosave: Task<Void, Never>?

    /// The open note as last read from or written to disk.
    private var open: NoteContent?
    // Apply each edit to the previous draft. Comparing only at save time would
    // normalize mixed line breaks between two separate edits in one pause.
    private var draft = ""

    private(set) var notes: [NoteMeta] = []
    private(set) var deleted: [DeletedNote] = []
    private(set) var showingDeleted = false
    private(set) var editorText = ""
    private(set) var state = SaveState.none
    private(set) var notice: Notice?
    /// Counts the times the editor's text was replaced by something other than
    /// typing, after which its undo history no longer applies.
    private(set) var replacements = 0
    /// The note made last in this run; its editor takes the keyboard.
    private(set) var createdID: String?

    init(store: NoteStore, autosaveDelay: Duration = AppConfig.autosaveDelay) {
        self.store = store
        self.autosaveDelay = autosaveDelay
    }

    var openID: String? { open?.meta.id }

    var openTitle: String { open?.meta.title ?? "" }

    var stateText: String {
        switch state {
        case .none: ""
        case .saved: "Saved"
        case .saving: "Saving…"
        case .failed: "Not saved"
        case .conflict: "Conflict: saved as a copy"
        }
    }

    var hasUnsavedChanges: Bool {
        guard let open else { return false }
        return !same(editorText, LineEndings.forEditor(open.text))
    }

    func dismissNotice() { notice = nil }

    func load() {
        attempt("Your notes could not be listed") { try reloadList() }
    }

    @discardableResult
    func openNote(_ id: String) -> Bool {
        if openID == id { return true }
        guard save() != .failed else { return false }
        return attempt("The note could not be opened") {
            show(try store.read(id))
            state = .saved
        }
    }

    @discardableResult
    func newNote() -> Bool {
        guard save() != .failed else { return false }
        return attempt("A new note could not be created") {
            showingDeleted = false
            let note = try store.create()
            show(note)
            createdID = note.meta.id
            state = .saved
            try reloadList()
        }
    }

    /// Call whenever the editor's text may have changed.
    func edit(_ text: String) {
        let next = LineEndings.forEditor(text)
        guard open != nil, !same(next, editorText) else { return }
        draft = LineEndings.forFile(original: draft, edited: next)
        editorText = next
        state = hasUnsavedChanges ? .saving : .saved
        if state == .saved, let open { draft = open.text }
        autosave?.cancel()
        autosave = Task { [weak self, autosaveDelay] in
            try? await Task.sleep(for: autosaveDelay)
            if !Task.isCancelled { self?.save() }
        }
    }

    @discardableResult
    func save() -> SaveOutcome {
        autosave?.cancel()
        guard let current = open, hasUnsavedChanges else { return .clean }

        var outcome = SaveOutcome.failed
        let done = attempt("Not saved yet. Press ⌘S to try again") {
            switch try store.save(current.meta.id, text: draft, baseHash: current.hash) {
            case .saved(let note):
                accept(note)
                state = .saved
                if notice?.kind == .error { notice = nil }
                outcome = .saved
            case .conflict(let copy):
                show(copy)
                state = .conflict
                notice = Notice(
                    kind: .warning,
                    title: "This note changed outside the app",
                    message: "Your version was saved as a separate note, “\(copy.meta.title)” "
                        + "(file \(copy.meta.path)). “\(current.meta.title)” was left as it is.")
                outcome = .conflict
            }
        }

        if !done {
            state = .failed
        } else if outcome == .conflict {
            attempt("Your notes could not be listed") { try reloadList() }
        }
        return outcome
    }

    /// Last resort when quitting after a failed save. False, with an error
    /// notice, if even this fails: the app must then stay open.
    func keepRecoveryCopy() -> Bool {
        guard hasUnsavedChanges else { return true }
        do {
            try store.keepRecoveryCopy(draft)
            return true
        } catch {
            notice = Notice(
                kind: .error,
                title: "Your text could not be kept",
                message: "Nothing was saved. Copy your text somewhere safe before quitting.")
            return false
        }
    }

    @discardableResult
    func rename(to title: String) -> Bool {
        // After a conflict the open note is the copy, not the one being renamed.
        guard let id = openID, saveForAction() else { return false }
        return attempt("The note was not renamed") {
            open?.meta = try store.rename(id, to: title)
            try reloadList()
        }
    }

    /// Moves the open note to Recently Deleted.
    @discardableResult
    func delete() -> Bool {
        guard let id = openID, saveForAction() else { return false }
        return attempt("The note was not deleted") {
            try store.delete(id)
            close()
            try reloadList()
        }
    }

    func showDeleted() {
        guard save() != .failed else { return }
        close()
        showingDeleted = true
        attempt("Recently Deleted could not be listed") { try reloadDeleted() }
    }

    func hideDeleted() {
        showingDeleted = false
        load()
    }

    @discardableResult
    func restore(_ deletionId: String) -> Bool {
        let restored = attempt("The note was not restored") { try store.restore(deletionId) }
        attempt("Your notes could not be listed") {
            try reloadDeleted()
            try reloadList()
        }
        return restored
    }

    /// Removes a deleted note for good. The caller asks the user first.
    @discardableResult
    func purge(_ deletionId: String) -> Bool {
        let purged = attempt("The note was not permanently deleted") { try store.purge(deletionId) }
        attempt("Recently Deleted could not be listed") { try reloadDeleted() }
        return purged
    }

    /// Picks up changes made outside the app.
    func refresh() {
        // Turns an outside change into a conflict copy.
        if hasUnsavedChanges { save() }

        attempt("Your notes could not be refreshed") {
            try reloadList()
            if showingDeleted { try reloadDeleted() }
            guard let current = open, !hasUnsavedChanges else { return }
            do {
                let latest = try store.read(current.meta.id)
                if latest.hash != current.hash {
                    show(latest)
                    state = .saved
                } else {
                    open = latest
                }
            } catch VaultError.NotFound {
                close()
                notice = Notice(
                    kind: .warning,
                    title: "The open note is gone",
                    message: "“\(current.meta.title)” was moved or deleted outside the app.")
            }
        }
    }

    // False when the open note could not be saved, or the save moved the text
    // into a conflict copy.
    private func saveForAction() -> Bool {
        let outcome = save()
        return outcome == .clean || outcome == .saved
    }

    // Byte for byte: `==` calls differently encoded accents equal.
    private func same(_ a: String, _ b: String) -> Bool {
        a.utf8.elementsEqual(b.utf8)
    }

    private func show(_ note: NoteContent) {
        createdID = nil
        open = note
        draft = note.text
        editorText = LineEndings.forEditor(note.text)
        replacements += 1
    }

    private func close() {
        autosave?.cancel()
        open = nil
        draft = ""
        editorText = ""
        state = .none
        replacements += 1
    }

    private func accept(_ saved: NoteContent) {
        // The core adds the id line on a note's first edit.
        if !same(LineEndings.forEditor(saved.text), editorText) {
            show(saved)
        } else {
            open = saved
            draft = saved.text
        }
        if let index = notes.firstIndex(where: { $0.id == saved.meta.id }) {
            notes[index] = saved.meta
        }
    }

    private func reloadList() throws { notes = try store.list() }

    private func reloadDeleted() throws { deleted = try store.listDeleted() }

    @discardableResult
    private func attempt(_ failureTitle: String, _ action: () throws -> Void) -> Bool {
        do {
            try action()
            return true
        } catch {
            notice = Notice(kind: .error, title: failureTitle, message: describe(error))
            return false
        }
    }

    private func describe(_ error: any Error) -> String {
        switch error as? VaultError {
        case .InvalidName(let reason): "That name can't be used: \(reason)."
        case .AlreadyExists: "A note with that name already exists."
        case .Conflict: "A file is already where this note was, so nothing was changed."
        case .NotFound: "The note could not be found. It may have been moved or deleted."
        case .NotText: "This file isn't plain UTF-8 text, so Commonplace leaves it untouched."
        case .UnsafePath: "The path leads outside the notes folder or through a link."
        case .Io(let detail): "The file system refused: \(detail)"
        case nil: "The notes engine hit an unexpected problem. Restart the app."
        }
    }
}
