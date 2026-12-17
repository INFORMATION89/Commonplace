import CommonplaceCore
import Foundation
import Observation

/// What a save did.
enum SaveOutcome: Equatable {
    /// There was nothing to save.
    case clean
    case saved
    /// The file had changed elsewhere; the text went into a copy.
    case conflict
    case failed
}

/// The note list, Recently Deleted and the one open note, following docs/specs/EDITOR_HOST.md.
///
/// The page owns the open text; this model holds none of it. Everything that
/// touches the library (open, save, rename, delete, restore, quit) goes through
/// one queue and runs one step at a time.
@MainActor
@Observable
final class NotesModel {
    typealias Sleeper = @MainActor (Duration) async throws -> Void

    @ObservationIgnored private let store: any NoteStoring
    @ObservationIgnored private let page: any EditorPage
    @ObservationIgnored private let places: any LastPlaceStoring
    @ObservationIgnored private let sleep: Sleeper
    @ObservationIgnored private let makeSession: () -> String

    /// The open note as last read from or written to disk.
    private struct Open {
        var meta: NoteMeta
        var hash: String
        /// Exactly as the file holds it.
        var text: String
        let session: String
    }

    private var open: Open? { didSet { changed() } }
    /// Called whenever the open note changes, for the window's title.
    @ObservationIgnored var changed: () -> Void = {}
    /// The page's latest revision we were told of, and the one known to be on disk.
    private var reported = 0
    private var clean = 0
    /// The last text the page gave that is not on disk, for a recovery copy.
    private var unsavedCopy: String?
    /// The looks file as last read or written, and looks that could not be written yet.
    private var looksBase: String?
    private var looksPending: String?
    private var looksChanged = false
    @ObservationIgnored private var pause: Task<Void, Never>?
    @ObservationIgnored private var longest: Task<Void, Never>?
    @ObservationIgnored private var searching: Task<Void, Never>?
    @ObservationIgnored private var dismissing: Task<Void, Never>?

    /// The notes shown: all of them, or the ones that match the search.
    private(set) var notes: [NoteHit] = []
    private(set) var deleted: [DeletedNote] = []
    private(set) var showingDeleted = false
    private(set) var query = ""
    private(set) var state = SaveState.none
    private(set) var notice: Notice?
    /// Raised whenever the person should see the title field: after making a note.
    private(set) var titleFocus = 0

    init(
        store: any NoteStoring, page: any EditorPage, places: any LastPlaceStoring,
        sleep: @escaping Sleeper = { try await Task.sleep(for: $0) },
        makeSession: @escaping () -> String = { UUID().uuidString }
    ) {
        self.store = store
        self.page = page
        self.places = places
        self.sleep = sleep
        self.makeSession = makeSession
    }

    var openID: String? { open?.meta.id }
    var openTitle: String { open?.meta.title ?? "" }
    var openSession: String? { open?.session }

    var hasUnsavedChanges: Bool { open != nil && (reported > clean || looksChanged || looksPending != nil) }

    var stateText: String {
        switch state {
        case .none: ""
        case .saved: "Saved"
        case .saving: "Saving…"
        case .failed: "Not saved"
        case .conflict: "Conflict: saved as a copy"
        }
    }

    func dismissNotice() { notice = nil }

    // MARK: Queue

    private struct Job {
        let isOpen: Bool
        var run: () async -> Void
        var waiters: [CheckedContinuation<Void, Never>]
    }

    private var queue: [Job] = []
    private var running = false

    /// Runs `work` after everything queued before it. A waiting open is replaced by a
    /// later open: only the last of several is carried out.
    private func enqueue(isOpen: Bool = false, _ work: @escaping () async -> Void) async {
        await withCheckedContinuation { waiter in
            if isOpen, let last = queue.last, last.isOpen {
                queue[queue.count - 1].run = work
                queue[queue.count - 1].waiters.append(waiter)
            } else {
                queue.append(Job(isOpen: isOpen, run: work, waiters: [waiter]))
            }
            drain()
        }
    }

    private func drain() {
        guard !running else { return }
        running = true
        Task {
            while !queue.isEmpty {
                let job = queue.removeFirst()
                await job.run()
                for waiter in job.waiters { waiter.resume() }
            }
            running = false
        }
    }

    /// Waits until everything queued so far has finished.
    func idle() async { await enqueue {} }

    // MARK: Starting

    /// Lists the notes and reopens the one that was open last time, where the person was.
    func start() async {
        await enqueue {
            self.attempt("Your notes could not be listed") { try self.reloadList() }
            guard let last = self.places.load(), self.notes.contains(where: { $0.meta.id == last.id }) else {
                return
            }
            await self.performOpen(last.id, place: last.place)
        }
    }

    // MARK: Open, new

    func openNote(_ id: String, place: Place? = nil) async {
        await enqueue(isOpen: true) { await self.performOpen(id, place: place) }
    }

    func newNote() async {
        await enqueue {
            guard await self.leave() else { return }
            var made: NoteContent?
            self.attempt("A new note could not be created") {
                made = try self.store.create(title: nil)
                self.showingDeleted = false
                self.query = ""
                try self.reloadList()
            }
            guard let made, await self.show(made, place: nil) else { return }
            self.titleFocus += 1
            await self.page.focusTitle()
        }
    }

    /// Saves the open note, then opens `id`. False if the open note could not be saved.
    private func performOpen(_ id: String, place: Place?) async {
        if open?.meta.id == id { return }
        guard await leave() else { return }
        showingDeleted = false
        var note: NoteContent?
        attempt("The note could not be opened") { note = try self.store.read(id) }
        guard let note else { return }
        _ = await show(note, place: place)
    }

    /// Saves what is open before it is left. True when it is safe to go on.
    private func leave() async -> Bool {
        let outcome = await performSave()
        return outcome != .failed
    }

    /// Gives the page a note. False, with the page restarted, if it did not answer.
    private func show(_ note: NoteContent, place: Place?) async -> Bool {
        cancelTimers()
        let session = makeSession()
        let looks = loadLooks()
        let request = OpenRequest(
            session: session, id: note.meta.id, title: note.meta.title, text: note.text, hash: note.hash,
            looks: looks, place: place)
        // Set before the page answers, so nothing it reports about this session can arrive first.
        reset()
        open = Open(meta: note.meta, hash: note.hash, text: note.text, session: session)
        guard await page.open(request) else {
            reset()
            notice = Notice(
                kind: .error, title: "The editor did not answer",
                message: "Nothing was changed. Open the note again.")
            page.restart()
            return false
        }
        state = .saved
        places.save(LastPlace(id: note.meta.id, place: place))
        return true
    }

    private func reset() {
        open = nil
        reported = 0
        clean = 0
        unsavedCopy = nil
        looksChanged = false
        state = .none
    }

    // MARK: Messages from the page

    /// The page's text changed. Messages from any session but the current one are ignored.
    func pageChanged(session: String, revision: Int) {
        guard session == open?.session, revision > reported else { return }
        reported = revision
        unsaved()
    }

    /// Looks changed without a change to the text.
    func pageLooksChanged(session: String) {
        guard session == open?.session else { return }
        looksChanged = true
        unsaved()
    }

    /// The person finished editing the title.
    func pageTitled(session: String, title: String) {
        guard session == open?.session else { return }
        Task { await rename(to: title) }
    }

    /// The page asks for a file to be kept; the answer says where it went.
    func pageAttach(_ file: AttachRequest) {
        guard file.session == open?.session else { return }
        Task {
            await enqueue {
                guard let current = self.open, current.session == file.session else {
                    return await self.page.attached(request: file.request, link: nil, message: nil)
                }
                do {
                    let added = try self.store.addAttachment(
                        name: file.name, bytes: file.data, noteID: current.meta.id)
                    await self.page.attached(request: file.request, link: added.link, message: nil)
                } catch {
                    await self.page.attached(
                        request: file.request, link: nil, message: self.attachMessage(error))
                }
            }
        }
    }

    /// The page's process ended or it stopped answering: start it again and reopen the note from disk.
    func pageStopped() async {
        await enqueue { await self.recoverPage() }
    }

    // MARK: Autosave

    private func unsaved() {
        state = .saving
        pause?.cancel()
        pause = Task { [sleep] in
            try? await sleep(AppConfig.autosavePause)
            if !Task.isCancelled { await self.autosave() }
        }
        if longest == nil {
            longest = Task { [sleep] in
                try? await sleep(AppConfig.autosaveLongest)
                if !Task.isCancelled { await self.autosave() }
            }
        }
    }

    private func autosave() async { _ = await save() }

    private func cancelTimers() {
        pause?.cancel()
        longest?.cancel()
        pause = nil
        longest = nil
    }

    // MARK: Save

    @discardableResult
    func save() async -> SaveOutcome {
        var outcome = SaveOutcome.clean
        await enqueue { outcome = await self.performSave() }
        return outcome
    }

    private func performSave() async -> SaveOutcome {
        cancelTimers()
        guard let current = open, hasUnsavedChanges else { return .clean }
        guard let taken = await page.take(session: current.session), open?.session == current.session else {
            if open?.session == current.session { await pageNotAnswering() }
            return .failed
        }
        // A reply from before changes we know of, or an empty one for a note nobody changed, is not the text.
        guard taken.revision >= reported, !(taken.text.isEmpty && taken.revision == 0) else {
            state = .failed
            notice = Notice(
                kind: .error, title: "Not saved yet",
                message:
                    "The editor sent something unexpected, so nothing was written. Your text is still in the editor."
            )
            return .failed
        }
        reported = max(reported, taken.revision)
        if let place = taken.place { places.save(LastPlace(id: current.meta.id, place: place)) }

        var outcome = SaveOutcome.clean
        if let looks = taken.looks ?? looksPending { saveLooks(looks) }
        looksChanged = false
        if same(taken.text, current.text) {
            clean = taken.revision
            unsavedCopy = nil
        } else {
            outcome = await writeNote(current, taken)
        }
        if outcome != .failed {
            state = reported > clean ? .saving : (outcome == .conflict ? .conflict : .saved)
            if notice?.kind == .error { notice = nil }
        }
        return outcome
    }

    private func writeNote(_ current: Open, _ taken: Taken) async -> SaveOutcome {
        do {
            switch try store.save(current.meta.id, text: taken.text, baseHash: current.hash) {
            case .saved(let note):
                open?.meta = note.meta
                open?.hash = note.hash
                open?.text = note.text
                clean = taken.revision
                unsavedCopy = nil
                await page.saved(
                    session: current.session, revision: taken.revision, id: note.meta.id, hash: note.hash,
                    text: same(note.text, taken.text) ? nil : note.text)
                attempt("Your notes could not be listed") { try reloadList() }
                return .saved
            case .conflict(let copy):
                open = Open(meta: copy.meta, hash: copy.hash, text: copy.text, session: current.session)
                clean = taken.revision
                unsavedCopy = nil
                await page.adopt(
                    session: current.session, id: copy.meta.id, title: copy.meta.title, hash: copy.hash)
                await page.saved(
                    session: current.session, revision: taken.revision, id: copy.meta.id, hash: copy.hash,
                    text: same(copy.text, taken.text) ? nil : copy.text)
                notice = Notice(
                    kind: .warning,
                    title: "This note changed outside the app",
                    message: "Your version was saved as a separate note, “\(copy.meta.title)” "
                        + "(file \(copy.meta.path)). “\(current.meta.title)” was left as it is.")
                attempt("Your notes could not be listed") { try reloadList() }
                return .conflict
            }
        } catch {
            unsavedCopy = taken.text
            state = .failed
            notice = Notice(
                kind: .error, title: "Not saved yet. Press ⌘S to try again", message: describe(error))
            return .failed
        }
    }

    // Looks never hold up the text: a failure here is told, and tried again with the next save.
    private func saveLooks(_ text: String) {
        do {
            let base = try looksBase ?? store.readLooks().hash
            switch try store.saveLooks(text, baseHash: base) {
            case .saved(let file):
                looksBase = file.hash
                looksPending = nil
            case .changed(let file):
                looksBase = file.hash
                looksPending = nil
                notice = Notice(
                    kind: .warning, title: "The looks file changed outside the app",
                    message: "Your latest looks were not saved. Change them again to keep them.")
            }
        } catch {
            looksPending = text
            notice = Notice(kind: .warning, title: "Looks could not be saved", message: describe(error))
        }
    }

    private func loadLooks() -> String {
        do {
            let file = try store.readLooks()
            looksBase = file.hash
            looksPending = nil
            return file.text
        } catch {
            looksBase = nil
            looksPending = nil
            notice = Notice(kind: .warning, title: "Looks could not be read", message: describe(error))
            return ""
        }
    }

    /// The page did not answer. Reopen the note from disk, and keep what an earlier failed save could not write.
    private func pageNotAnswering() async {
        state = .failed
        guard keepRecoveryCopy() else { return }
        await recoverPage(
            message: "The editor stopped answering, so the last moments you typed may be missing.")
    }

    private func recoverPage(
        message: String = "The editor restarted, so the last moments you typed may be missing."
    ) async {
        guard let current = open else { return }
        page.restart()
        var note: NoteContent?
        do { note = try store.read(current.meta.id) } catch { note = nil }
        reset()
        guard let note else {
            notice = Notice(
                kind: .error, title: "The note could not be reopened", message: "Open it again from the list."
            )
            return
        }
        if await show(note, place: places.load()?.place) {
            notice = Notice(kind: .warning, title: "The editor restarted", message: message)
        }
    }

    /// Last resort when quitting after a failed save. False, with an error
    /// notice, if even this fails: the app must then stay open.
    func keepRecoveryCopy() -> Bool {
        guard let copy = unsavedCopy else { return true }
        do {
            try store.keepRecoveryCopy(copy)
            unsavedCopy = nil
            return true
        } catch {
            notice = Notice(
                kind: .error, title: "Your text could not be kept",
                message: "Nothing was saved. Copy your text somewhere safe before quitting.")
            return false
        }
    }

    /// Saves what is open. True when quitting loses nothing, or the text was kept in a recovery copy.
    func prepareToQuit() async -> Bool {
        var allowed = true
        await enqueue {
            if await self.performSave() == .failed { allowed = self.keepRecoveryCopy() }
        }
        return allowed
    }

    // MARK: Rename, delete, restore

    @discardableResult
    func rename(to title: String) async -> Bool {
        var done = false
        await enqueue {
            // After a conflict the open note is the copy, not the one being renamed.
            guard let target = self.open?.meta.id else { return }
            let outcome = await self.performSave()
            guard outcome == .clean || outcome == .saved, let current = self.open, current.meta.id == target
            else { return }
            do {
                let meta = try self.store.rename(target, to: title)
                self.open?.meta = meta
                await self.page.adopt(
                    session: current.session, id: meta.id, title: meta.title, hash: current.hash)
                self.attempt("Your notes could not be listed") { try self.reloadList() }
                done = true
            } catch {
                self.notice = Notice(
                    kind: .error, title: "The note was not renamed", message: self.describe(error))
                // Put the title back the way it is.
                await self.page.adopt(
                    session: current.session, id: current.meta.id, title: current.meta.title,
                    hash: current.hash)
            }
        }
        return done
    }

    /// Moves the open note to Recently Deleted at once, with a message that offers Undo.
    func deleteOpenNote() async {
        await enqueue {
            guard let target = self.open?.meta.id else { return }
            let outcome = await self.performSave()
            guard outcome == .clean || outcome == .saved, let current = self.open, current.meta.id == target
            else { return }
            do {
                let gone = try self.store.delete(target)
                await self.page.close(session: current.session)
                self.reset()
                self.places.save(nil)
                self.attempt("Your notes could not be listed") { try self.reloadList() }
                self.say(
                    Notice(
                        kind: .info, title: "Moved “\(gone.title)” to Recently Deleted", message: "",
                        undo: .delete(deletionId: gone.deletionId)))
            } catch {
                self.notice = Notice(
                    kind: .error, title: "The note was not deleted", message: self.describe(error))
            }
        }
    }

    /// Brings back a deleted note; `thenOpen` also shows it.
    func restore(_ deletionId: String, thenOpen: Bool) async {
        await enqueue(isOpen: thenOpen) {
            var meta: NoteMeta?
            self.attempt("The note was not restored") { meta = try self.store.restore(deletionId) }
            self.attempt("Your notes could not be listed") {
                try self.reloadDeleted()
                try self.reloadList()
            }
            if case .delete(let pending)? = self.notice?.undo, pending == deletionId { self.notice = nil }
            guard thenOpen, let meta else { return }
            self.showingDeleted = false
            await self.performOpen(meta.id, place: nil)
        }
    }

    func undoDelete() async {
        guard case .delete(let id)? = notice?.undo else { return }
        await restore(id, thenOpen: true)
    }

    /// Removes a deleted note for good. The caller asks the user first.
    func purge(_ deletionId: String) async {
        await enqueue {
            self.attempt("The note was not permanently deleted") { try self.store.purge(deletionId) }
            self.attempt("Recently Deleted could not be listed") { try self.reloadDeleted() }
        }
    }

    func showDeleted() async {
        await enqueue {
            guard await self.leave() else { return }
            self.showingDeleted = true
            self.attempt("Recently Deleted could not be listed") { try self.reloadDeleted() }
        }
    }

    func hideDeleted() async {
        await enqueue {
            self.showingDeleted = false
            self.attempt("Your notes could not be listed") { try self.reloadList() }
        }
    }

    // MARK: Search and refresh

    /// Shows the notes holding every word of `text`; an empty text shows all of them.
    func search(_ text: String) {
        query = text
        searching?.cancel()
        searching = Task { [sleep] in
            if !text.isEmpty { try? await sleep(AppConfig.searchPause) }
            guard !Task.isCancelled else { return }
            await enqueue { self.attempt("Search failed") { try self.reloadList() } }
        }
    }

    /// Picks up changes made outside the app.
    func refresh() async {
        await enqueue {
            self.attempt("Your notes could not be refreshed") {
                try self.reloadList()
                if self.showingDeleted { try self.reloadDeleted() }
            }
            // With unsaved typing the next save makes a conflict copy, so nothing is loaded over it.
            guard let current = self.open, !self.hasUnsavedChanges else { return }
            do {
                let latest = try self.store.read(current.meta.id)
                if latest.hash != current.hash {
                    let place = await self.page.take(session: current.session)?.place
                    _ = await self.show(latest, place: place)
                } else if latest.meta.title != current.meta.title {
                    self.open?.meta = latest.meta
                    await self.page.adopt(
                        session: current.session, id: latest.meta.id, title: latest.meta.title,
                        hash: latest.hash)
                }
            } catch VaultError.NotFound {
                await self.page.close(session: current.session)
                self.reset()
                self.notice = Notice(
                    kind: .warning, title: "The open note is gone",
                    message: "“\(current.meta.title)” was moved or deleted outside the app.")
            } catch {
                self.notice = Notice(
                    kind: .error, title: "The open note could not be read", message: self.describe(error))
            }
        }
    }

    // MARK: Helpers

    private func say(_ next: Notice) {
        notice = next
        dismissing?.cancel()
        guard next.undo != nil else { return }
        dismissing = Task { [sleep] in
            try? await sleep(AppConfig.undoMessage)
            if !Task.isCancelled, self.notice == next { self.notice = nil }
        }
    }

    // Byte for byte: `==` calls differently encoded accents equal.
    private func same(_ a: String, _ b: String) -> Bool {
        a.utf8.elementsEqual(b.utf8)
    }

    private func reloadList() throws { notes = try store.search(query) }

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

    private func attachMessage(_ error: any Error) -> String {
        switch error as? VaultError {
        case .TooLarge: "That file is too large to keep."
        case .InvalidName: "That kind of file can't be kept."
        default: describe(error)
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
        case .TooLarge: "That is larger than the app keeps."
        case .Io(let detail): "The file system refused: \(detail)"
        case nil: "The notes engine hit an unexpected problem. Restart the app."
        }
    }
}
