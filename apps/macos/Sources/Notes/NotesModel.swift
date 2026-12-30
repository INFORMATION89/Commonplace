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
    /// The page did not answer, so nothing is known about what it holds.
    case unanswered

    /// The note is in a file, or was clean: leaving it loses nothing.
    var isSafe: Bool { self == .clean || self == .saved || self == .conflict }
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

    @ObservationIgnored let store: any NoteStoring
    @ObservationIgnored let page: any EditorPage
    @ObservationIgnored var mentions = MentionState()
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
        /// What the page shows as this sticky's paper.
        var paper: String?
        /// The colors of the notebook the page shows this note in; nil outside one.
        var notebook: NotebookColors?
    }

    private var open: Open? {
        didSet {
            changed()
            refreshNotebook()
        }
    }
    /// Called whenever the open note changes, for the window's title.
    @ObservationIgnored var changed: () -> Void = {}
    /// Asked before a note is read into the main editor.
    /// Nil when Quick Sticky let go of the note. Otherwise the reason it did not, which is told as it is: the note is
    /// not opened a second time while Quick Sticky still holds typing it could not take.
    @ObservationIgnored var claim: (String) async -> Notice? = { _ in nil }
    /// Called when only the saved state changes, for the window's subtitle.
    @ObservationIgnored var stateChanged: () -> Void = {}
    /// The page's latest revision we were told of, and the one known to be on disk.
    private var reported = 0
    private var clean = 0
    /// The last text the page gave that is not on disk, for a recovery copy.
    private var unsavedCopy: UnsavedCopy?
    private struct UnsavedCopy {
        /// The page session the text came from: only a save of that text clears it.
        let session: String
        let text: String
    }
    /// False after the looks file could not be read: nothing is written over it until a read works.
    private var looksReadable = true
    /// Quitting was cancelled once because the page gave no answer; a second quit goes ahead.
    private var quitWarned = false
    /// The new task and the task titles the quit has already warned about, as they read then: changed words warn again.
    private var warnedDraft: TaskDraft?
    private var warnedRenames: [String: TaskRename] = [:]
    /// The Quick Sticky quit warning has been shown, and its problem has not gone since.
    private var quickStickyWarned = false
    /// The last quit still saw typing after its last pass and waited once; asking again goes ahead.
    private var quitUnsettled = false
    /// Which editors were typing in the last pass of the quit that waited, and which have saved with nothing
    /// outstanding since. The waiting ends when every editor that was typing has.
    private var unsettledNeeds = (main: false, quick: false)
    private var unsettledSaved = (main: false, quick: false)
    /// True while a quit runs: its own saves do not end the waiting.
    private var quitting = false
    /// The looks file as last read or written, and looks that could not be written yet.
    private var looksBase: String?
    private var looksPending: String?
    /// The looks file as last read or written, for the papers stickies inherit.
    @ObservationIgnored private var looksText: String?
    /// The colours of the page's palettes, once it has sent them.
    @ObservationIgnored private var paletteColors: [String: [UInt32]] = [:]
    /// Called after what stickies inherit was worked out again.
    @ObservationIgnored var papersChanged: () -> Void = {}
    /// The looks file changed elsewhere after it was read: nothing is written over it until it is read again.
    private var looksStale = false
    /// The title the person typed could not be written.
    private var titleUnwritten = false
    private var looksChanged = false
    /// A look is being previewed in the page: what it hands over meanwhile may be the preview.
    private var looksHeld = false
    /// The latest looks handed over during a preview. They are never written from here: they become owed only
    /// once the preview is over and the page has been told what the person chose or what it showed before.
    private var looksSeen: String?
    /// The preview whose end has not been asked for, how many there have been, and the queued hold it uses.
    private(set) var looksPreview: Int?
    private var looksPreviews = 0
    private var looksHolding: Task<Void, Never>?
    /// The page did not confirm the end of a preview in time: held until it does or is given a note afresh.
    private var looksStuck: (preview: Int, session: String?)?
    /// The newest preview whose end has been asked for, and the time the page has for the endings up to one.
    private var looksEnded = 0
    private var looksClock: (through: Int, limit: Task<Void, Never>)?
    /// A stuck preview was dropped, and the person has not been told yet.
    private var looksDropped = false
    /// The person's latest choice that has not been given to the file. The page sends each change once, so what
    /// arrives with text that could not be saved is kept here.
    private var looksTaken: String?
    @ObservationIgnored private var pause: Task<Void, Never>?
    @ObservationIgnored private var longest: Task<Void, Never>?
    @ObservationIgnored private var searching: Task<Void, Never>?

    /// The notes shown: all of them, or the ones that match the search.
    private(set) var notes: [NoteHit] = [] { didSet { regroup() } }
    /// The ids of pinned notes, in pin order (kept by the core).
    private(set) var pinned: [String] = [] { didSet { regroup() } }
    /// The list as shown when nothing is searched for: Pinned first, then by date. The core decides the groups; this is
    /// worked out when the list or the pins change (and so at each refresh, such as when the app becomes active), not
    /// at every redraw.
    private(set) var groups: [NoteGroup] = []
    private func regroup() {
        let now = Date()
        groups = groupNotes(
            notes: notes, pinned: pinned, nowMs: Int64(now.timeIntervalSince1970 * 1000),
            utcOffsetSeconds: Int64(TimeZone.current.secondsFromGMT(for: now)))
    }
    private(set) var deleted: [DeletedNote] = []
    private(set) var showingDeleted = false
    /// The list shows the tasks of the whole library. Opening a note from it leaves it on screen.
    private(set) var showingTasks = false
    /// The Tasks list on screen and its open row, kept while the person is elsewhere.
    var taskView = TaskView.all
    /// The open row, as last read: it is followed by its line, never by its number alone.
    var openedTask: NoteTask?
    var taskSelection: String? { openedTask?.id }
    /// Titles being typed, by row. A refused one stays here with its words.
    var taskRenames: [String: TaskRename] = [:]
    /// The rows of notes that could not be read, so a rename or the open row is found again when they can.
    @ObservationIgnored private var unreadRows: [NoteTask] = []
    /// Titles a running quit dropped, until it has said so.
    @ObservationIgnored private var lostAtQuit: [String] = []
    @ObservationIgnored private var collectingLost = false
    @ObservationIgnored private var committingRenames: [UUID: Task<Bool, Never>] = [:]
    /// The line the app is writing over each row, so that the row can be followed to it.
    @ObservationIgnored private var rewrites: [String: String] = [:]
    /// Lines a tick has just left: ticking one again waits until its row has settled.
    @ObservationIgnored private var ticks: [(note: String, line: String, until: Date)] = []
    /// The task being typed into the list, and a count that asks the list to put the caret in it.
    var taskDraft: TaskDraft?
    private(set) var draftFocus = 0
    var draftAdding: Bool { addingDraft != nil }
    private var addingDraft: Task<TaskAdded?, Never>?
    /// Told when a note has been saved or the library read again, so that reminders can follow.
    @ObservationIgnored var tasksMayHaveChanged: (() -> Void)?
    private typealias TaskListing = (hits: [NoteHit], files: [String]?)
    /// The notes as last listed for their tasks; nil once anything but a plain save has happened.
    @ObservationIgnored private var taskListing: TaskListing?
    /// Counts the task listings made or dropped on the main thread: a read away from it begun before one is out of date.
    @ObservationIgnored private var taskListings = 0
    @ObservationIgnored private var listVersion = 0
    private(set) var tasks: [NoteTask] = [] {
        didSet { followTasks(from: oldValue) }
    }
    /// Each note's tasks, with the file time they were read at.
    /// Told the alert ids of a task line the app rewrote and saved.
    @ObservationIgnored var taskRewritten: ((_ old: String, _ new: String) -> Void)?
    /// The note files the last read of every task missed, by path. Nil when the files could not be listed.
    /// False until Tasks has been read once, so it does not say there are none before it knows.
    private(set) var tasksListed = false
    @ObservationIgnored private var tasksLoading: Task<Void, Never>?
    @ObservationIgnored private(set) var tasksUnread: Set<String>? = []
    var tasksReadWasComplete: Bool { tasksUnread?.isEmpty == true }
    /// The id of each note file the last task read did read, by path.
    @ObservationIgnored private(set) var tasksNotes: [String: String] = [:]
    /// The `id:` written in each of those files that has one, by path.
    @ObservationIgnored private(set) var tasksWritten: [String: String] = [:]
    /// The id of the note New Task writes to, remembered on this device only.
    @ObservationIgnored var tasksNoteID: () -> String? = { nil }
    @ObservationIgnored var rememberTasksNote: (String) -> Void = { _ in }
    /// Whether anything in the library's top folder has this name, a note or not.
    @ObservationIgnored var isNameTaken: (String) -> Bool = { _ in false }
    /// Pins still to be written under a note's new id.
    @ObservationIgnored private var owedPins: Set<String> = []
    /// This device's alert choice from before the last date change, for its Undo. Kept only in memory.
    @ObservationIgnored private var alertBeforeChange: (undo: Notice.Undo, restore: (_ path: String) -> Void)?
    @ObservationIgnored private var addingTask = false
    /// Tasks whose change is still running.
    @ObservationIgnored private var changingTasks: Set<String> = []
    @ObservationIgnored private var tasksRead:
        [String: (path: String, at: Int64, tasks: [TaskLine], written: String?)] = [:]
    private(set) var query = ""
    /// A search looks in the place on screen until the person asks for every note.
    private(set) var searchesEverywhere = false
    /// The last listing failed, so an empty list does not mean there are no notes.
    private(set) var listFailed = false
    /// Whether a binder's list includes the notes in the folders inside it.
    private(set) var includesNested = true
    /// Which part of the library the list shows, besides Recently Deleted.
    enum Scope: Equatable {
        case all
        case binder(String)
        case book(String)
        case loose
    }
    private(set) var scope = Scope.all
    /// Every folder in the library, as "A/B", for the sidebar's binders. Kept from the last full listing.
    private(set) var binders: [String] = []
    /// The binders, then the books, directly inside the binder being browsed. A search shows notes only.
    private(set) var containers: [ContainerRow] = []
    /// Explicit binder/book roles, kept in the library beside the looks (D-010 addendum).
    private(set) var roles = LibraryRoles() {
        didSet { refreshNotebook() }
    }
    /// Book symbols and colors, from the library file.
    private(set) var details = LibraryDetails() {
        didSet { refreshNotebook() }
    }
    private var detailsUnreadable = false
    /// The lines that name each sticky in the list, with the file time they were read at.
    private(set) var stickyLines: [String: StickyLines] = [:]
    @ObservationIgnored private var stickyRead: [String: Int64] = [:]
    /// Which kind of item the list shows. Not remembered: a list is never found filtered after a restart.
    private(set) var typeFilter = TypeFilter.all
    /// The one paper shown in Stickies Only; nil is Any Color.
    private(set) var colorFilter: Sticky.Paper?
    private(set) var state = SaveState.none { didSet { if state != oldValue { stateChanged() } } }
    /// Every transient message of the app goes through this one place (see `MessageCenter`).
    @ObservationIgnored let messages: MessageCenter
    var notice: Notice? {
        get { messages.current }
        set { if let newValue { messages.show(newValue) } else { messages.dismiss() } }
    }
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
        self.messages = MessageCenter(sleep: sleep)
        self.makeSession = makeSession
    }

    var openID: String? { open?.meta.id }
    var openTitle: String { open?.meta.title ?? "" }
    var openHasStableID: Bool { open?.meta.hasStableId ?? false }
    /// Whether the list shows one book: grouping by book would repeat its title.
    var scopeIsBook: Bool { if case .book = scope { !searchesEverywhere } else { false } }
    /// Whether to offer the choice between this place and every note: only while searching inside one.
    var offersSearchScope: Bool { !showingDeleted && !showingTasks && !query.isEmpty && scope != .all }
    /// Where the list's results come from.
    var searchPlaceTitle: String { searchesEverywhere && !query.isEmpty ? "All Notes" : placeTitle }
    /// The binder a new book would go under from where the person is now.
    var newBookParent: String {
        switch scope {
        case .binder(let path): return path
        case .book(let path): return path.split(separator: "/").dropLast().joined(separator: "/")
        case .all, .loose: return ""
        }
    }
    /// The binder or book the sidebar has chosen, which its menu commands act on.
    var chosenFolder: String? {
        guard !showingDeleted, !showingTasks else { return nil }
        switch scope {
        case .binder(let path), .book(let path): return path
        case .all, .loose: return nil
        }
    }

    /// The folders the open note is in.
    /// The list's heading: where it is.
    var placeTitle: String {
        if showingDeleted { return "Recently Deleted" }
        if showingTasks { return "Tasks" }
        switch scope {
        case .all: return "All Notes"
        case .loose: return "Loose Notes"
        case .binder(let path), .book(let path):
            return path.split(separator: "/").last.map(String.init) ?? path
        }
    }
    /// How many notes it holds, or how many a search found.
    var countText: String {
        if showingTasks {
            let open = tasks.count { !$0.task.done && $0.task.listed }
            return "\(open) open"
        }
        let count = showingDeleted ? deleted.count : notes.count
        var word = count == 1 ? "note" : "notes"
        if typeFilter == .stickies && !showingDeleted { word = count == 1 ? "sticky" : "stickies" }
        return !showingDeleted && !query.isEmpty ? "\(count) found" : "\(count) \(word)"
    }
    var openFolders: NoteFolders? { open.map { NoteFolders(path: $0.meta.path) } }
    var openModified: Date? { open.map { Date(timeIntervalSince1970: Double($0.meta.modifiedMs) / 1000) } }
    /// Nil when the note does not say when it was created.
    var openCreated: Date? { open?.meta.createdMs.map { Date(timeIntervalSince1970: Double($0) / 1000) } }
    /// The open note's name as the window and VoiceOver call it.
    var windowTitle: String {
        open.map { $0.meta.title.isEmpty ? AppConfig.untitledName : $0.meta.title } ?? AppConfig.untitledName
    }
    var openSession: String? { open?.session }

    /// The note is in the library now: open, or listed.
    func hasNote(_ id: String) -> Bool { openID == id || notes.contains { $0.meta.id == id } }

    var hasUnsavedChanges: Bool { open != nil && (reported > clean || looksChanged || looksPending != nil) }

    var stateText: String {
        guard open != nil else { return "" }
        return switch state {
        case .none: ""
        case .saved: "Saved"
        case .saving: "Edited"
        case .failed: "Not saved"
        case .conflict: "Conflict: saved as a copy"
        }
    }

    func dismissNotice() { messages.dismiss() }

    // MARK: Queue

    private struct Job {
        let isOpen: Bool
        var run: () async -> Void
        var waiters: [CheckedContinuation<Void, Never>]
    }

    private var queue: [Job] = []
    /// How many jobs wait behind the one running.
    var waiting: Int { queue.count }
    private var running = false

    /// Runs `work` after everything queued before it. A waiting open is replaced by a
    /// later open: only the last of several is carried out.
    func enqueue(isOpen: Bool = false, _ work: @escaping () async -> Void) async {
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
                tellDroppedLooks()
                for waiter in job.waiters { waiter.resume() }
            }
            running = false
        }
    }

    /// The person's own action: it goes first, ahead of an automatic sync (contract 9.4).
    private func act(_ work: @escaping () async -> Void) async {
        await goFirst()
        await enqueue(isOpen: false, work)
    }

    /// Queues `work` before returning, so that it keeps its place. The task returns once it has run.
    @discardableResult private func submit(_ work: @escaping () async -> Void) -> Task<Void, Never> {
        let (stream, done) = AsyncStream<Void>.makeStream()
        queue.append(
            Job(
                isOpen: false,
                run: {
                    await work()
                    done.finish()
                }, waiters: []))
        drain()
        return Task { for await _ in stream {} }
    }

    /// Waits until everything queued so far has finished.
    func idle() async { await enqueue {} }

    // MARK: Holding writes

    /// Told after writes are let through again. Quick Sticky saves what it kept.
    var writesReleased: () -> Void = {}

    /// Saves Quick Sticky before a hold. False when its words could not be put in their note.
    var saveBeforeHold: () async -> Bool = { true }

    /// Asks a running sync to stop and waits for it, before a quit saves.
    var stopSync: () async -> Void = {}

    /// An automatic sync gives way to the person's own action. Called before the action takes its turn.
    var goFirst: () async -> Void = {}
    /// Told of every keystroke the page reports.
    var typed: () -> Void = {}

    /// Set while what waited out a hold is being written.
    private var releasing = false

    /// Text a page restart took off the screen while writes were held: it goes to its note on release.
    private var heldTexts: [(note: Open, text: String)] = []

    /// Stops every change to the Library. It takes its turn, so a job already running finishes first, and it saves
    /// what is still unsaved before holding. False, with nothing held, when that save fails.
    @discardableResult func holdWrites() async -> Bool {
        guard await saveBeforeHold() else { return false }
        var held = false
        await enqueue {
            if self.open != nil, !self.store.gate.isHeld {
                guard await self.performSave().isSafe else { return }
            }
            self.store.gate.hold()
            held = true
        }
        return held
    }

    /// Lets writes through, and saves what stayed in memory meanwhile.
    func releaseWrites(_ arrived: SyncArrived = SyncArrived()) async {
        await enqueue {
            self.store.gate.release()
            self.releasing = true
            defer { self.releasing = false }
            // An Undo refused meanwhile is offered again; a bare busy message just goes.
            let refused = self.notice?.title == Self.busyTitle ? self.notice : nil
            if refused != nil { self.dismissNotice() }
            self.saveHeldTexts()
            self.removedBySync = arrived.removed
            self.putBack = arrived.putBack
            defer {
                self.removedBySync = [:]
                self.putBack = { _ in }
            }
            await self.moveToCopy(arrived.conflicted)
            var reloaded = false
            if self.open != nil {
                if await self.performSave(applyingTitle: self.titleUnwritten) == .clean {
                    await self.reloadOpenNote()
                    reloaded = true
                }
            } else if let looks = self.looksPending {
                self.saveLooks(looks)
            }
            self.releasing = false
            // Everything the sync may have changed, read once. Owed pins are tried again as the list is read.
            await self.readAgain("Your notes could not be listed")
            if !reloaded, self.open != nil, await self.performSave() == .clean { await self.reloadOpenNote() }
            if let undo = refused?.undo {
                if self.notice == nil {
                    self.notice = Notice(
                        kind: .info, title: "Ready again", message: "You can undo now.", undo: undo)
                } else if self.notice?.undo == nil {
                    self.notice?.undo = undo
                }
            }
        }
        writesReleased()
    }

    /// What the sync running now removed, by path, while its changes are being shown.
    private var removedBySync: [String: String] = [:]
    private var putBack: (_ entry: String) -> Void = { _ in }

    /// An edit wins over a deletion elsewhere (contract 9.4): the removed file goes back first, so the person's text
    /// is saved under its own name. Nothing is replaced; if it cannot go back, the save keeps a copy instead.
    private func putBackBeforeSaving(_ path: String) {
        if let entry = removedBySync[path] { putBack(entry) }
    }

    /// The open note changed here and on another device: the person's own text is the conflict copy now, so the
    /// same words stay on screen and typing goes on there.
    private func moveToCopy(_ conflicted: [String: String]) async {
        guard let current = open, let copy = conflicted[current.meta.path],
            let meta = (try? store.search(""))?.first(where: { $0.meta.path == copy })?.meta,
            let note = try? store.read(meta.id), note.hash == current.hash
        else { return }
        open?.meta = note.meta
        await page.adopt(session: current.session, id: note.meta.id, title: note.meta.title, hash: note.hash)
        notice = Notice(kind: .warning, title: "Sync", message: SyncMessages.bothKept, action: .review)
    }

    /// The roles file may have changed under the app.
    func rereadRoles() {
        attempt("Your sections could not be read") {
            self.roles = try LibraryRoles(text: self.store.readRoles())
            try self.reloadList()
        }
    }

    /// Quick Sticky's note went away during a sync.
    func quickStickyGone(_ title: String) {
        notice = Notice(
            kind: .warning, title: "The Quick Sticky note is gone",
            message: "“\(title)” was moved or deleted outside the app.")
    }

    /// Against the version each was typed on, so a note that changed since keeps both.
    private func saveHeldTexts() {
        let waiting = heldTexts
        heldTexts = []
        for held in waiting {
            do {
                putBackBeforeSaving(held.note.meta.path)
                switch try store.save(held.note.meta.id, text: held.text, baseHash: held.note.hash) {
                case .saved(let note):
                    store.dropHeldCopy(id: held.note.meta.id)
                    tasksSaved(note, was: held.note.meta.id)
                case .conflict(let copy):
                    store.dropHeldCopy(id: held.note.meta.id)
                    notice = Notice(
                        kind: .warning, title: "This note changed outside the app",
                        message: "Your version was saved as a separate note, “\(copy.meta.title)”.")
                    tasksChanged(held.note.meta.id, copy.meta.id)
                }
            } catch {
                // The recovery copy made at the restart still has it.
                notice = Notice(
                    kind: .error, title: "Your text was not put back in its note",
                    message: "It is kept in the recovery folder. " + describe(error))
            }
        }
    }

    static let busyTitle = "Your notes are busy"

    static func busyNotice(
        _ message: String = "Nothing was changed. Try again in a moment.", undo: Notice.Undo? = nil
    )
        -> Notice
    {
        Notice(kind: .warning, title: busyTitle, message: message, undo: undo)
    }

    /// True while writes are held, with the person told. An action that would write more than once asks this
    /// before it starts. An Undo on offer stays on offer.
    func refusedWhileHeld(keeping undo: Notice.Undo? = nil) -> Bool {
        guard store.gate.isHeld else { return false }
        notice = Self.busyNotice(undo: undo ?? notice?.undo)
        return true
    }

    // MARK: Starting

    /// Lists the notes and reopens the one that was open last time, where the person was.
    func start() async {
        await enqueue {
            self.attempt("Your sections could not be read") {
                self.roles = try LibraryRoles(text: self.store.readRoles())
            }
            self.readDetails()
            // A folder move that was interrupted is finished (or dropped) before anything is listed.
            _ = await self.finishPendingMove()
            self.attempt("Your notes could not be listed") { try self.reloadList() }
            guard let last = self.places.load(), self.notes.contains(where: { $0.meta.id == last.id }) else {
                return
            }
            await self.performOpen(last.id, place: last.place)
        }
        // Said once: the copies are renamed, so the next launch finds none.
        let kept = store.keepInterruptedCopies()
        if !kept.isEmpty {
            notice = Notice(
                kind: .warning, title: "Text from an interrupted sync was kept",
                message: "It may be missing from its note.", files: kept)
        }
    }

    // MARK: Back and Forward

    /// Where the person was before a deliberate jump. Kept in memory only.
    struct Visit: Equatable {
        var scope: Scope
        var query: String
        var everywhere: Bool
        var note: String?
        var place: Place?
        var deleted = false
        var tasks = false
        var typeFilter = TypeFilter.all
        var colorFilter: Sticky.Paper?
    }
    private(set) var backVisits: [Visit] = []
    private(set) var forwardVisits: [Visit] = []
    var canGoBack: Bool { !backVisits.isEmpty }
    var canGoForward: Bool { !forwardVisits.isEmpty }

    /// Opens a note chosen from somewhere other than the list, such as a search result in the palette.
    func jumpToNote(_ id: String) async {
        await jump { await self.performOpen(id, place: nil) }
    }

    /// Goes into a binder or book from a row or from a note's own location.
    func jumpToContainer(_ path: String) async {
        await jump {
            self.performShow(path.isEmpty ? .all : self.roles.isBook(path) ? .book(path) : .binder(path))
        }
    }

    /// Shows a note in its binder or book, with no search or filter left to hide it. Back brings them back.
    func revealNote(_ id: String) async {
        await enqueue {
            guard await self.leave() else { return }
            let from = self.visit()
            var listed: [NoteHit]?
            self.attempt("Your notes could not be listed") { listed = try self.store.search("") }
            guard let listed else { return }
            guard let hit = listed.first(where: { $0.meta.id == id }) else {
                self.notice = Notice(
                    kind: .info, title: "That note is no longer in your library", message: "")
                return
            }
            await self.performOpen(id, place: nil)
            // Quick Sticky or a failed read keeps it shut, and has said why.
            guard self.openID == id else { return }
            self.searching?.cancel()
            // Where it is now, which may not be where it was made.
            let folder = self.roles.place(of: NoteFolders(path: hit.meta.path).names)
            self.query = ""
            self.typeFilter = .all
            self.colorFilter = nil
            self.performShow(
                folder.isEmpty ? .loose : self.roles.isBook(folder) ? .book(folder) : .binder(folder))
            var now = self.visit()
            now.place = from.place
            guard now != from else { return }
            self.backVisits.append(from)
            self.forwardVisits = []
        }
    }

    func goBack() async { await step(back: true) }
    func goForward() async { await step(back: false) }

    private func jump(_ go: @escaping () async -> Void) async {
        await enqueue {
            guard await self.leave() else { return }
            let from = self.visit()
            await go()
            let now = self.visit()
            guard
                (now.scope, now.note) != (from.scope, from.note)
                    || (now.deleted, now.tasks) != (from.deleted, from.tasks)
            else { return }
            self.backVisits.append(from)
            self.forwardVisits = []
        }
    }

    private func step(back: Bool) async {
        await enqueue {
            guard let next = back ? self.backVisits.last : self.forwardVisits.last, await self.leave() else {
                return
            }
            let here = self.visit()
            // The note first, so the list arrives with it open and can then put the reader's row back.
            // A note that has since gone leaves the reader where they are. One Quick Sticky keeps leaves
            // everything where it was, the history too.
            if let id = next.note, await !self.performOpen(id, place: next.place) { return }
            self.searching?.cancel()
            if back {
                self.backVisits.removeLast()
                self.forwardVisits.append(here)
            } else {
                self.forwardVisits.removeLast()
                self.backVisits.append(here)
            }
            self.query = next.query
            self.typeFilter = next.typeFilter
            self.colorFilter = next.colorFilter
            self.performShow(next.scope, everywhere: next.everywhere)
            if next.deleted { self.performShowDeleted() }
            if next.tasks { self.performShowTasks() }
        }
        if showingTasks { await tasksLoading?.value }
    }

    /// The place on screen. Call after `leave()`, which records how far into the note the reader was.
    private func visit() -> Visit {
        let last = places.load()
        return Visit(
            scope: scope, query: query, everywhere: searchesEverywhere, note: open?.meta.id,
            place: last?.id == open?.meta.id ? last?.place : nil, deleted: showingDeleted,
            tasks: showingTasks,
            typeFilter: typeFilter, colorFilter: colorFilter)
    }

    func showTasks() async {
        await enqueue { self.performShowTasks() }
        // Waited for outside the queue, so nothing else waits for the read.
        await tasksLoading?.value
    }

    /// New Task from anywhere: Tasks in the list column with a row to type in. The open note stays.
    func startTask(now: Date = Date()) async {
        // The new row does not wait for the library to be read: what is typed next is for it, not the open note.
        if !showingTasks { await enqueue { self.performShowTasks() } }
        if taskDraft == nil { taskDraft = TaskDraft(view: taskView, today: Day(now, Day.calendar())) }
        draftFocus += 1
    }

    /// Writes the row being typed. Nil when there was nothing to write, in which case an empty row goes away. The
    /// words stay in the row until they are in a note.
    func addDraft(now: Date = Date()) async -> TaskAdded? {
        guard !draftAdding, let draft = taskDraft else { return nil }
        guard draft.hasWords else {
            taskDraft = nil
            return nil
        }
        let calendar = Day.calendar()
        if let reminder = draft.schedule.reminder,
            let at = reminder.day.date(minutes: reminder.minutes, calendar), at <= now
        {
            return .notAdded("Choose a reminder time in the future.")
        }
        let adding = Task<TaskAdded?, Never> {
            defer { addingDraft = nil }
            let result = await addTask(draft.text, schedule: draft.schedule, to: draft.target)
            // The row that was added goes, however it has changed since. A newer row keeps its words.
            if result == .added || result == .addedToCopy, taskDraft?.id == draft.id { taskDraft = nil }
            return result
        }
        addingDraft = adding
        return await adding.value
    }

    /// Starts typing a task's title, or keeps the words already there.
    func beginRename(_ item: NoteTask) {
        guard taskRenames[item.id] == nil else { return }
        taskRenames[item.id] = TaskRename(item: item, typed: item.task.editableTitle)
    }

    /// Writes a typed title. A refused one keeps its words. Asked again while running, it gives the same answer.
    @discardableResult
    func commitRename(_ id: String) async -> Bool {
        guard let rename = taskRenames[id] else { return true }
        let key = rename.key
        if let running = committingRenames[key] { return await running.value }
        let commit = Task {
            defer { committingRenames[key] = nil }
            let saved = await renameTask(rename.item, to: rename.typed)
            // The row may have moved while this ran, and its old id may hold another rename by now.
            if saved, let row = taskRenames.row(of: key), taskRenames[row]?.typed == rename.typed {
                taskRenames[row] = nil
            }
            return saved
        }
        committingRenames[key] = commit
        return await commit.value
    }

    /// Moves the open row and the titles being typed to where their lines are now. A note that could not be read
    /// says nothing about its lines, so they wait for it.
    private func followTasks(from before: [NoteTask]) {
        let rows = before + unreadRows.filter { row in !before.contains { $0.noteID == row.noteID } }
        func unread(_ item: NoteTask) -> Bool {
            !tasksNotes.values.contains(item.noteID) && tasksUnread?.contains(item.path) != false
        }
        // A line the app has just rewritten is no longer a twin of those it left as they were.
        let written = tasks.filter { rewrites[$0.id]?.utf8.elementsEqual($0.task.line.utf8) == true }.map(
            \.id)
        let earlier = rows.filter { !written.contains($0.id) }
        if let open = openedTask, !unread(open) {
            let found = open.followed(from: earlier, to: tasks, written: rewrites[open.id])
            if found != open { openedTask = found }
        }
        var next: [String: TaskRename] = [:]
        var lost: [String] = []
        for (id, var rename) in taskRenames.sorted(by: { $0.key < $1.key }) {
            if unread(rename.item) {
                next[id] = rename
            } else if let item = rename.item.followed(from: earlier, to: tasks, written: rewrites[id]) {
                rename.item = item
                next[item.id] = rename
            } else {
                lost.append(rename.typed)
            }
        }
        unreadRows = rows.filter(unread)
        if next != taskRenames { taskRenames = next }
        guard !lost.isEmpty else { return }
        if collectingLost { lostAtQuit += lost }
        notice = Self.lostTitles(lost)
    }

    private static func lostTitles(_ typed: [String], then: String = "") -> Notice {
        Notice(
            kind: .error, title: "A task title was not saved",
            message: "Its task changed or moved. You had typed "
                + typed.map { "“\($0)”" }.joined(separator: " and ") + "." + then)
    }

    /// Whether a tick is dropped: one is being written for this row, or has only just moved this line on.
    func ignoresTick(_ item: NoteTask, done: Bool, now: Date = Date()) -> Bool {
        ticks.removeAll { $0.until <= now }
        if changingTasks.contains(item.id) { return true }
        return done
            && ticks.contains { $0.note == item.noteID && $0.line.utf8.elementsEqual(item.task.line.utf8) }
    }

    private func performShowTasks() {
        showingDeleted = false
        showingTasks = true
        // The tasks already read show at once. The library is listed again behind them, for what changed unannounced.
        taskListing = nil
        taskListings += 1
        tasksLoading = Task {
            do { try await reloadTasksAway() } catch {
                attempt("Your tasks could not be listed") { throw error }
            }
        }
    }

    private func reloadTasks() throws {
        show(tasks: try allTasks())
    }

    private func show(tasks next: [NoteTask]) {
        // An unchanged list is left alone, so typing in a note does not redraw it. What could be read may differ.
        if next != tasks { tasks = next } else { followTasks(from: tasks) }
        if !tasksListed { tasksListed = true }
    }

    /// Notes were written here: the Tasks list, when shown, reads them again. A list that cannot be read stays as it
    /// was, and never speaks over a message about the change itself.
    private func tasksChanged(_ ids: String...) {
        libraryChanged()
        for id in ids { tasksRead[id] = nil }
        if showingTasks {
            do { try reloadTasks() } catch {
                if notice == nil {
                    notice = Notice(
                        kind: .error, title: "Your tasks could not be listed", message: describe(error))
                }
            }
        }
        tasksMayHaveChanged?()
    }

    /// After a plain save only that note's rows can differ, and listing the library would stall the typing. The
    /// sections sort their rows themselves; the rows keep their place for those that sort alike.
    private func tasksSaved(_ note: NoteContent, was saved: String? = nil) {
        let meta = note.meta
        // An edit to the `id:` line saves the note under another id: the rows under the old one go too.
        let ids = [meta.id, saved ?? meta.id]
        if let saved, saved != meta.id { tasksRead[saved] = nil }
        let lines = TaskLine.all(in: note.text)
        listVersion += 1
        // Only this note differs, so the last listing still stands, with its new details.
        if let index = taskListing?.hits.firstIndex(where: { $0.meta.id == ids[1] }) {
            let preview = taskListing?.hits[index].preview ?? ""
            taskListing?.hits[index] = NoteHit(meta: meta, preview: preview)
        } else {
            taskListing = nil
        }
        tasksUnread?.remove(meta.path)
        tasksRead[meta.id] = (
            meta.path, meta.modifiedMs, lines, meta.hasStableId ? meta.id : WrittenID.declared(in: note.text)
        )
        if showingTasks {
            var next = tasks.filter { !ids.contains($0.noteID) }
            next.insert(
                contentsOf: lines.map {
                    NoteTask(noteID: meta.id, title: meta.title, path: meta.path, task: $0)
                },
                at: tasks.firstIndex { ids.contains($0.noteID) } ?? next.endIndex)
            if next != tasks { tasks = next }
        }
        tasksMayHaveChanged?()
    }

    /// Quick Sticky wrote a note with its own editor.
    func noteWrittenElsewhere(_ id: String) {
        guard showingTasks, let note = try? store.read(id) else { return tasksChanged(id) }
        tasksSaved(note)
    }

    /// Every task in the library. A note is read again only when its file has changed.
    func allTasks() throws -> [NoteTask] {
        let listing: TaskListing
        do { listing = (try store.search(""), nil) } catch {
            (tasksUnread, tasksNotes, tasksWritten) = (nil, [:], [:])
            throw error
        }
        taskListing = (listing.hits, try? store.noteFiles())
        taskListings += 1
        return tasks(in: taskListing ?? listing)
    }

    /// `allTasks` without listing the library again when only a plain save has happened since the last listing. A new
    /// listing, and each note that changed, is read away from the main thread. What a newer write or listing has
    /// overtaken is dropped.
    func reminderTasks() async throws -> [NoteTask] {
        for _ in 0..<2 {
            let asked = (listVersion, taskListings)
            if taskListing == nil {
                let hits: [NoteHit]
                do { hits = try await store.searchAway("") } catch {
                    if asked == (listVersion, taskListings) {
                        (tasksUnread, tasksNotes, tasksWritten) = (nil, [:], [:])
                    }
                    throw error
                }
                let files = try? await store.noteFilesAway()
                guard asked == (listVersion, taskListings) else { continue }
                // One listed meanwhile on the main thread is newer than this.
                if taskListing == nil { taskListing = (hits, files) }
            }
            guard let listing = taskListing else { continue }
            let wanted = listing.hits.map(\.meta).filter { cachedTasks($0) == nil }
            var unreadable: Set<String> = []
            if !wanted.isEmpty {
                let found = await store.readTaskNotesAway(wanted.map(\.id))
                guard asked == (listVersion, taskListings) else { continue }
                for meta in wanted {
                    guard let note = found[meta.id] else {
                        unreadable.insert(meta.id)
                        continue
                    }
                    // Read meanwhile on the main thread, which is at least as new.
                    if cachedTasks(meta) == nil { keepTasks(note, of: meta) }
                }
            }
            return tasks(in: listing, unreadable: unreadable)
        }
        return try allTasks()
    }

    private func cachedTasks(_ meta: NoteMeta) -> (
        path: String, at: Int64, tasks: [TaskLine], written: String?
    )? {
        tasksRead[meta.id].flatMap { $0.at == meta.modifiedMs && $0.path == meta.path ? $0 : nil }
    }

    private func keepTasks(_ note: TaskNote, of meta: NoteMeta) {
        let declared = meta.hasStableId ? meta.id : note.declared
        tasksRead[meta.id] = (meta.path, meta.modifiedMs, note.tasks, declared)
    }

    private func tasks(in listing: TaskListing, unreadable: Set<String> = []) -> [NoteTask] {
        var read: [String: String] = [:]
        var written: [String: String] = [:]
        // The core leaves a note it cannot read out of the search without saying so.
        var unread = listing.files.map { Set($0).subtracting(listing.hits.map(\.meta.path)) }
        defer { (tasksUnread, tasksNotes, tasksWritten) = (unread, read, written) }
        return listing.hits.flatMap { hit -> [NoteTask] in
            let meta = hit.meta
            if cachedTasks(meta) == nil, !unreadable.contains(meta.id), let note = try? store.read(meta.id) {
                keepTasks(TaskNote(note.text), of: meta)
            }
            let known = cachedTasks(meta)
            if known == nil { unread?.insert(meta.path) }
            guard let known else { return [] }
            read[meta.path] = meta.id
            written[meta.path] = meta.hasStableId ? meta.id : known.written
            return known.tasks.map { NoteTask(noteID: meta.id, title: meta.title, path: meta.path, task: $0) }
        }
    }

    private func reloadTasksAway() async throws {
        let next = try await reminderTasks()
        guard showingTasks else { return }
        show(tasks: next)
    }

    private func performShow(_ next: Scope, everywhere: Bool = false) {
        showingDeleted = false
        showingTasks = false
        scope = next
        searchesEverywhere = everywhere
        attempt("Your notes could not be listed") { try reloadList() }
    }

    // MARK: Open, new

    func openNote(_ id: String, place: Place? = nil) async {
        await enqueue(isOpen: true) { await self.performOpen(id, place: place) }
    }

    /// Opens a task's note and shows its line. A line that moved or reads like another is left for the person to find.
    func openTask(_ item: NoteTask) async {
        await openNote(item.noteID)
        await enqueue {
            guard let current = self.open, current.meta.id == item.noteID else { return }
            if !(await self.page.revealTask(
                session: current.session, line: item.task.number, text: item.task.line))
            {
                self.taskNotFound()
            }
        }
    }

    /// Checks or unchecks a task. Only the box changes, except that completing a repeating task moves its dates on
    /// and leaves the box open until its last occurrence. A completed repeat is offered back.
    func setTask(_ item: NoteTask, done: Bool, request: String? = nil) async {
        _ = await saveTask(item, done: done, request: request)
    }

    /// The same, saying whether the note was saved.
    func saveTask(
        _ item: NoteTask, done: Bool, request: String? = nil, settling: TimeInterval = 0, now: Date = Date()
    ) async -> Bool {
        guard item.canCheck() else { return false }
        let repeating = done && item.task.line.marked("🔁")
        let replacement =
            done ? item.task.completion(now: Date(), calendar: Day.calendar()) : item.task.checked(false)
        let mark = messages.showing
        let saved = await replaceLine(
            item, with: replacement, request: request,
            otherwise: repeating
                ? "This repeat can’t be moved on automatically. Change its dates in the note."
                : "This line can’t be checked from here.")
        if saved, done, let replacement, settling > 0 {
            ticks.append((item.noteID, replacement, now.addingTimeInterval(settling)))
        }
        // A ticked task leaves the list, so the way back is offered here. Unticking needs no message.
        guard saved, done, let replacement else { return saved }
        let last = TaskLine(replacement, number: item.task.number)?.done == true
        let title =
            !repeating ? "Task completed" : last ? "Completed the last occurrence" : "Moved to the next date"
        tell(
            Notice(
                kind: .info, title: title, message: "",
                undo: undoOffer(item.noteID, before: item.task.line, after: replacement)),
            since: mark)
        return true
    }

    /// How New Task ended. Only `.added` and `.addedToCopy` mean what was typed is now in a note.
    enum TaskAdded: Equatable {
        case added
        /// The note changed outside the app, so all of it with the new task went to a separate copy.
        case addedToCopy
        /// Nothing was written, for this reason.
        case notAdded(String)
    }

    /// Adds an undated task to the end of the Tasks note, making the note the first time (D-127).
    /// `to` is the id of another note picked for this task, in place of the Tasks note.
    func addTask(
        _ typed: String, schedule: Schedule = Schedule(), to target: String? = nil
    ) async -> TaskAdded {
        guard NewTask.line(typed) != nil else { return .notAdded("Type what the task is.") }
        guard let line = NewTask.line(typed, schedule) else {
            return .notAdded("Take the date or reminder markers out of the title, then choose them here.")
        }
        // A second click while the first is still being written adds nothing.
        guard !addingTask else { return .notAdded("This task is already being added.") }
        addingTask = true
        defer { addingTask = false }
        var result = TaskAdded.notAdded("The task could not be added.")
        await act { result = await self.performAddTask(line, to: target) }
        return result
    }

    private static let rememberedPath = "path:"

    /// Loads what was written into the open note. It is saved by now: nothing here may report that it was
    /// not. If the page keeps the older text, its older base hash stops a later save from replacing the line.
    private func showWritten(
        _ id: String, saying done: String, to place: String = "", without missing: String
    ) async {
        var fresh: NoteContent?
        attempt("\(done), but the note could not be shown again") { fresh = try store.read(id) }
        guard let fresh, !(await show(fresh, place: places.load()?.place, replacing: true)) else { return }
        let title = done + place
        if let copy = open?.meta, copy.id != id {
            notice = Notice(
                kind: .warning, title: title,
                message:
                    "You typed while the note was being written, so what was open was saved as a separate note, "
                    + "“\(copy.title)” (file \(copy.path)), without \(missing).")
        } else if open == nil {
            // The editor did not answer, and the note was closed.
            notice = Notice(
                kind: .warning, title: title,
                message: "The editor did not answer. Open the note again to see it.")
        } else if state != .failed {
            notice = Notice(
                kind: .warning, title: title,
                message: "The open note still shows the older text. Open it again.")
        }
    }

    private func performAddTask(_ line: String, to target: String?) async -> TaskAdded {
        if store.gate.isHeld { return .notAdded("Your notes are busy. Try again in a moment.") }
        do {
            let remembered = tasksNoteID()
            let file = try store.noteFiles().first {
                $0.caseInsensitiveCompare(NewTask.noteFile) == .orderedSame
            }
            let notes = try store.search("").map(\.meta)
            let atName = notes.first { $0.path == file }
            if file != nil, atName == nil {
                return .notAdded("The note “\(NewTask.noteTitle)” can’t be read, so nothing was added.")
            }
            // A note called Tasks takes new tasks. Without one, the note New Task wrote to before does, wherever it
            // was renamed or moved to: a copy of Tasks.md can take its id, so the file name comes first.
            let meta: NoteMeta
            if let target {
                guard let picked = notes.first(where: { $0.id == target }) else {
                    return .notAdded("That note is no longer there, so nothing was added.")
                }
                meta = picked
            } else if let atName {
                meta = atName
            } else if let own = notes.first(where: { $0.id == remembered && $0.hasStableId }) {
                meta = own
            } else {
                let refusal = TaskAdded.notAdded(
                    "Something in your library is already called “\(NewTask.noteFile)” and is not a note, "
                        + "so nothing was added.")
                if isNameTaken(NewTask.noteFile) { return refusal }
                meta = try store.create(title: NewTask.noteTitle, folder: "").meta
                if meta.path.caseInsensitiveCompare(NewTask.noteFile) != .orderedSame {
                    // The name was taken just now. The empty note stays in Recently Deleted.
                    _ = try store.delete(meta.id)
                    return refusal
                }
                rememberTasksNote(meta.id)
            }
            let id = meta.id
            // Quick Sticky lets go of the note first, so it is not changed under its typing.
            if let refusal = await claim(id) {
                return .notAdded(
                    [refusal.title, refusal.message].filter { !$0.isEmpty }.joined(separator: ". "))
            }
            let isOpen = open?.meta.id == id
            if isOpen {
                let outcome = await performSave()
                guard outcome == .saved || outcome == .clean, open?.meta.id == id else {
                    return .notAdded(
                        "The note “\(meta.title)” has changes that aren’t saved yet, so nothing was added.")
                }
            }
            let note = try store.read(id)
            guard let next = NewTask.appending(line, to: note.text) else {
                return .notAdded(
                    "A task can’t be added at the end of “\(meta.title)”. "
                        + "Close the code block, comment, formula or HTML block left open there first.")
            }
            let saved = try store.save(id, text: next, baseHash: note.hash)
            tasksRead[id] = nil
            var result = TaskAdded.added
            switch saved {
            case .conflict(let copy):
                result = .addedToCopy
                notice = Notice(
                    kind: .warning, title: "“\(meta.title)” changed outside the app",
                    message:
                        "The whole note with your new task was saved as a separate note, “\(copy.meta.title)” "
                        + "(file \(copy.meta.path)). “\(meta.title)” was left as it is.")
            case .saved(let written):
                if target == nil {
                    rememberTasksNote(written.meta.hasStableId ? id : Self.rememberedPath + written.meta.path)
                }
                if isOpen, open?.meta.id == id {
                    await showWritten(
                        id, saying: "The task was added", to: " to “\(meta.title)”", without: "the new task")
                }
            }
            attempt("Your notes could not be listed") {
                try reloadList()
                if showingTasks { try reloadTasks() }
            }
            tasksMayHaveChanged?()
            return result
        } catch {
            return .notAdded(describe(error))
        }
    }

    /// The page asks to complete the repeating task whose box was checked there. A request it can no longer trust,
    /// or a repeat that cannot be followed, changes nothing and says so.
    func completeFromPage(session: String, revision: Int, line: Int, text: String, request: String) async {
        guard let item = openTaskLine(session: session, line: line, text: text) else { return }
        let current = revision == reported
        guard current, item.canCheck() else {
            _ = await page.setTaskLine(
                session: session, revision: reported, line: line, text: text, replacement: text, undo: false,
                request: request)
            if current {
                notice = Notice(
                    kind: .error, title: "Change this task in its note",
                    message: "This repeat can’t be moved on automatically.")
            } else {
                taskNotFound()
            }
            return
        }
        await setTask(item, done: true, request: request)
    }

    /// Puts a completed repeat back. The line is found by exactly what was left there, never by position.
    private func undoTask(_ note: String, before: String, after: String) async {
        let mark = messages.showing
        var refused = false
        await act {
            refused = self.refusedWhileHeld(keeping: .task(note: note, before: before, after: after))
        }
        guard !refused else { return }
        await openNote(note)
        await enqueue { _ = await self.performSave() }
        guard let current = open, current.meta.id == note, let text = try? store.read(note).text else {
            return tell(Self.taskNotFoundNotice, since: mark)
        }
        let found = TaskLine.all(in: text).filter { $0.line == after }
        guard found.count == 1 else { return tell(Self.taskNotFoundNotice, since: mark) }
        let item = NoteTask(noteID: note, title: current.meta.title, path: current.meta.path, task: found[0])
        guard await replaceLine(item, with: before, undo: true, otherwise: "") else { return }
        taskRewritten?(TaskAlert.id(note: note, line: after), TaskAlert.id(note: note, line: before))
        // Under the note's path now, since its title may have changed. Last, so what it puts back is not carried over by the line's move above.
        if let kept = alertBeforeChange, kept.undo == .task(note: note, before: before, after: after) {
            kept.restore(current.meta.path)
        }
    }

    /// Offers a tick or date change back, unless another line reads like the new one and Undo could not tell them apart.
    private func undoOffer(_ note: String, before: String, after: String) -> Notice.Undo? {
        guard let text = try? store.read(note).text,
            TaskLine.all(in: text).filter({ $0.line == after }).count == 1
        else { return nil }
        return .task(note: note, before: before, after: after)
    }

    /// Shows how an action ended without hiding a warning raised while it ran: the warning stays, takes the Undo,
    /// and adds what was not done. A message left from before is replaced as usual.
    private func tell(_ next: Notice, since mark: Int) {
        guard messages.showing > mark, let raised = notice, raised.kind != .info, raised != next else {
            notice = next
            return
        }
        notice = Notice(
            kind: raised.kind, title: raised.title,
            message: next.kind == .info ? raised.message : raised.message + " " + next.title + ".",
            undo: next.undo ?? raised.undo, reveal: raised.reveal)
    }

    /// Writes a task's dates, and offers them back.
    @discardableResult
    func schedule(
        _ item: NoteTask, _ next: Schedule, restoringAlert restore: ((_ path: String) -> Void)? = nil
    ) async -> Bool {
        let mark = messages.showing
        let replacement = item.task.line(with: next)
        let saved = await replaceLine(
            item, with: replacement, otherwise: "These dates can’t be written to this line.")
        if saved, let replacement, !replacement.utf8.elementsEqual(item.task.line.utf8) {
            let undo = undoOffer(item.noteID, before: item.task.line, after: replacement)
            alertBeforeChange = undo.flatMap { offered in restore.map { (offered, $0) } }
            tell(Notice(kind: .info, title: "Task dates changed", message: "", undo: undo), since: mark)
        }
        return saved
    }

    /// The notes New Task can write to besides the Tasks note.
    func taskTargets() -> [NoteMeta] {
        findNotes("").map(\.meta).sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    /// Changes the words of a task, and nothing else in its note. The editor's own line edit does not allow words
    /// to change, so the file is written and an open note loads it again, as for New Task.
    @discardableResult
    func renameTask(_ item: NoteTask, to typed: String) async -> Bool {
        if typed.utf8.elementsEqual(item.task.editableTitle.utf8) { return true }
        guard let replacement = item.task.renamed(to: typed) else {
            notice = Notice(
                kind: .error, title: "That title can’t be used",
                message:
                    "Nothing was changed. A title needs words, and can’t hold task markers such as 📅 or ⏰, "
                    + "or text that would be read as a tag, a time or a block link.")
            return false
        }
        if replacement.utf8.elementsEqual(item.task.line.utf8) { return true }
        var saved = false
        var mark = 0
        await act {
            mark = self.messages.showing
            saved = await self.performRewrite(
                item.noteID, line: item.task.number, from: item.task.line, to: replacement)
        }
        if saved {
            let undo = Notice.Undo.taskTitle(
                note: item.noteID, line: item.task.number, before: item.task.line, after: replacement)
            tell(Notice(kind: .info, title: "Task renamed", message: "", undo: undo), since: mark)
        }
        return saved
    }

    /// Writes one task line to its file. Whatever is typed in an open note is saved first, and anything that leaves
    /// the line in doubt writes nothing.
    private func performRewrite(
        _ id: String, line number: Int, from old: String, to new: String, undoing: Bool = false
    ) async -> Bool {
        guard !refusedWhileHeld() else { return false }
        let key = "\(id):\(number)"
        rewrites[key] = new
        defer { rewrites[key] = nil }
        if let refusal = await claim(id) {
            notice = refusal
            return false
        }
        let isOpen = open?.meta.id == id
        if isOpen {
            let outcome = await performSave()
            guard outcome == .saved || outcome == .clean, open?.meta.id == id else {
                notice = Notice(
                    kind: .error, title: "That task was not changed",
                    message: "Its note has changes that aren’t saved yet, so nothing was changed.")
                return false
            }
        }
        guard let note = try? store.read(id), !isOpen || note.hash == open?.hash else {
            notice = Self.taskNoteChangedNotice
            tasksChanged(id)
            return false
        }
        let refused = undoing ? "The rename was not undone" : "That title can’t be used"
        let lines = TaskLine.all(in: note.text)
        let found = lines.filter { $0.line.utf8.elementsEqual(old.utf8) }.map(\.number) == [number]
        // Two lines that read alike could not be told apart again, and would share one alert choice.
        if found, lines.contains(where: { $0.number != number && $0.line.utf8.elementsEqual(new.utf8) }) {
            notice = Notice(
                kind: .error, title: refused,
                message: "Another task in this note reads the same, so nothing was changed.")
            return false
        }
        guard let next = NewTask.replacing(old, at: number, with: new, in: note.text) else {
            notice =
                !found
                ? Self.taskNotFoundNotice
                : Notice(
                    kind: .error, title: refused,
                    message:
                        "With these words the rest of the note would read differently, so nothing was changed."
                )
            tasksChanged(id)
            return false
        }
        do {
            let outcome = try store.save(id, text: next, baseHash: note.hash)
            tasksRead[id] = nil
            var saved = false
            switch outcome {
            case .conflict(let copy):
                notice = Notice(
                    kind: .warning, title: "“\(note.meta.title)” changed outside the app",
                    message: "The changed note was saved as a separate note, “\(copy.meta.title)” "
                        + "(file \(copy.meta.path)). “\(note.meta.title)” was left as it is.")
            case .saved:
                saved = true
                taskRewritten?(TaskAlert.id(note: id, line: old), TaskAlert.id(note: id, line: new))
                if isOpen, open?.meta.id == id {
                    await showWritten(
                        id, saying: undoing ? "The rename was undone" : "The task was renamed",
                        without: undoing ? "the old name" : "the new name")
                }
            }
            attempt("Your notes could not be listed") {
                try reloadList()
                if showingTasks { try reloadTasks() }
            }
            tasksMayHaveChanged?()
            return saved
        } catch {
            notice = Notice(kind: .error, title: "That task was not changed", message: describe(error))
            return false
        }
    }

    /// Puts a renamed task's old words back, when its line still reads as it was left.
    private func undoRename(_ note: String, line: Int, before: String, after: String) async {
        await act {
            let offer = Notice.Undo.taskTitle(note: note, line: line, before: before, after: after)
            guard !self.refusedWhileHeld(keeping: offer) else { return }
            _ = await self.performRewrite(note, line: line, from: after, to: before, undoing: true)
        }
    }

    enum TaskDeleted: Equatable {
        case deleted
        /// Lines are written under the task: asked again with this, they go with it.
        case hasNested(TaskRemoval)
        case refused
    }

    /// Takes a task's line out of its note, and offers it back. `shown` is that note's tasks as the list showed them
    /// when the person chose, and `agreed` what they agreed to take along.
    @discardableResult
    func deleteTask(
        _ item: NoteTask, shown: [NoteTask], agreed: TaskRemoval? = nil,
        restoringAlert restore: ((_ path: String) -> Void)? = nil
    ) async -> TaskDeleted {
        // A second click while the first is still running is dropped.
        let key = "\(item.noteID):\(item.task.number)"
        guard changingTasks.insert(key).inserted else { return .refused }
        defer { changingTasks.remove(key) }
        var result = TaskDeleted.refused
        var mark = 0
        var removal: TaskRemoval?
        await act {
            mark = self.messages.showing
            (result, removal) = await self.performDelete(item, shown: shown, agreed: agreed)
        }
        if result == .deleted, let removal {
            let undo = Notice.Undo.taskDelete(note: item.noteID, removal: removal)
            alertBeforeChange = restore.map { (undo, $0) }
            tell(Notice(kind: .info, title: "Task deleted", message: "", undo: undo), since: mark)
        }
        return result
    }

    private func performDelete(
        _ item: NoteTask, shown: [NoteTask], agreed: TaskRemoval?
    ) async -> (TaskDeleted, TaskRemoval?) {
        let id = item.noteID
        var removal: TaskRemoval?
        let written = await performTaskWrite(id, refusal: "That task was not deleted") { text in
            let lines = TaskLine.all(in: text)
            // Lines that read alike can trade places unseen: the note's tasks must be just as they were shown.
            // A sync may have taken one of a pair since, so what was shown counts as well as what is there.
            let twins = [lines, shown.map(\.task)].contains {
                $0.filter { $0.line.utf8.elementsEqual(item.task.line.utf8) }.count > 1
            }
            let same =
                lines.map(\.number) == shown.map(\.task.number).sorted()
                && zip(lines, shown.map(\.task).sorted { $0.number < $1.number })
                    .allSatisfy { $0.line.utf8.elementsEqual($1.line.utf8) }
            guard !twins || same,
                let found = NewTask.removing(item.task.line, at: item.task.number, from: text)
            else {
                return .refuse(Self.taskNotFoundNotice)
            }
            // What the person agreed to take along must still be exactly that.
            guard found.nested == 0 || agreed?.removed.utf8.elementsEqual(found.removed.utf8) == true else {
                if agreed != nil { return .refuse(Self.taskNotFoundNotice) }
                removal = found
                return .refuse(nil)
            }
            removal = found
            return .write(found.text)
        }
        guard let written, let removal else {
            return (
                removal.map { $0.nested > 0 && agreed == nil ? .hasNested($0) : .refused } ?? .refused, nil
            )
        }
        // Keeps the alert's choice and snooze until Undo can no longer bring the line back.
        for row in shown where (removal.number..<removal.number + removal.lines).contains(row.task.number) {
            let alert = TaskAlert.id(note: id, line: row.task.line)
            taskRewritten?(alert, alert)
        }
        await finishTaskWrite(id, saying: "The task was deleted", without: "the deletion")
        return (.deleted, removal.saved(as: written))
    }

    private enum TaskWrite {
        case write(String)
        case refuse(Notice?)
    }

    /// Writes a change to a task's note, made from what is in the file now. Whatever is typed in an open note is
    /// saved first, and anything that leaves the note in doubt writes nothing. Returns the text the file now holds.
    private func performTaskWrite(_ id: String, refusal title: String, _ change: (String) -> TaskWrite) async
        -> String?
    {
        guard !refusedWhileHeld() else { return nil }
        if let refusal = await claim(id) {
            notice = refusal
            return nil
        }
        let isOpen = open?.meta.id == id
        if isOpen {
            let outcome = await performSave()
            guard outcome == .saved || outcome == .clean, open?.meta.id == id else {
                notice = Notice(
                    kind: .error, title: title,
                    message: "Its note has changes that aren’t saved yet, so nothing was changed.")
                return nil
            }
        }
        guard let note = try? store.read(id), !isOpen || note.hash == open?.hash else {
            notice = Self.taskNoteChangedNotice
            tasksChanged(id)
            return nil
        }
        switch change(note.text) {
        case .refuse(let why):
            if let why {
                notice = why
                tasksChanged(id)
            }
            return nil
        case .write(let next):
            do {
                let outcome = try store.save(id, text: next, baseHash: note.hash)
                tasksRead[id] = nil
                switch outcome {
                case .saved(let written): return written.text
                case .conflict(let copy):
                    notice = Notice(
                        kind: .warning, title: "“\(note.meta.title)” changed outside the app",
                        message: "The changed note was saved as a separate note, “\(copy.meta.title)” "
                            + "(file \(copy.meta.path)). “\(note.meta.title)” was left as it is.")
                    await finishTaskWrite(id, saying: nil, without: "")
                    return nil
                }
            } catch {
                notice = Notice(kind: .error, title: title, message: describe(error))
                return nil
            }
        }
    }

    /// Shows a written task change in the open note, the lists and the reminders.
    private func finishTaskWrite(_ id: String, saying done: String?, without missing: String) async {
        if let done, open?.meta.id == id { await showWritten(id, saying: done, without: missing) }
        attempt("Your notes could not be listed") {
            try reloadList()
            if showingTasks { try reloadTasks() }
        }
        tasksMayHaveChanged?()
    }

    /// Puts a deleted task back where it was, when its note has not changed there.
    private func undoTaskDelete(_ id: String, _ removal: TaskRemoval) async {
        let offer = Notice.Undo.taskDelete(note: id, removal: removal)
        await act {
            guard !self.refusedWhileHeld(keeping: offer) else { return }
            let written = await self.performTaskWrite(id, refusal: "The task was not put back") { text in
                guard let next = removal.restored(in: text) else {
                    return .refuse(
                        Notice(
                            kind: .error, title: "The task was not put back",
                            message: "Its note changed where the task was, so nothing was changed."))
                }
                return .write(next)
            }
            guard written != nil else { return }
            await self.finishTaskWrite(id, saying: "The task was put back", without: "it")
            if let kept = self.alertBeforeChange, kept.undo == offer,
                let path = try? self.store.read(id).meta.path
            {
                kept.restore(path)
            }
        }
    }

    /// Replaces one task line through the editor, so it can be undone there, then saves.
    @discardableResult
    private func replaceLine(
        _ item: NoteTask, with replacement: String?, undo: Bool = false, request: String? = nil,
        otherwise problem: String
    ) async -> Bool {
        // A second click while the first is still running carries the old line, so it is dropped.
        let key = "\(item.noteID):\(item.task.number)"
        guard changingTasks.insert(key).inserted else { return false }
        defer { changingTasks.remove(key) }
        rewrites[key] = replacement
        defer { rewrites[key] = nil }
        let mark = messages.showing
        await openNote(item.noteID)
        var saved = false
        var changedOutside = false
        await act {
            // The row may be left over: its note can be gone by now.
            guard let current = self.open, current.meta.id == item.noteID else {
                return self.tasksChanged(item.noteID)
            }
            if self.refusedWhileHeld() {
                // A box checked in the page waits for an answer: the line as it is.
                if let request {
                    _ = await self.page.setTaskLine(
                        session: current.session, revision: self.reported, line: item.task.number,
                        text: item.task.line, replacement: item.task.line, undo: undo, request: request)
                }
                return
            }
            // Nor is a line changed in text the file no longer holds: saving that would only make a copy.
            guard (try? self.store.read(item.noteID))?.hash == current.hash else {
                changedOutside = true
                self.notice = Self.taskNoteChangedNotice
                // A box checked in the page waits for an answer: the line as it is.
                if let request {
                    _ = await self.page.setTaskLine(
                        session: current.session, revision: self.reported, line: item.task.number,
                        text: item.task.line, replacement: item.task.line, undo: undo, request: request)
                }
                return self.tasksChanged(item.noteID)
            }
            guard let replacement else {
                self.notice = Notice(kind: .error, title: "Change this task in its note", message: problem)
                return
            }
            switch await self.page.setTaskLine(
                session: current.session, revision: self.reported, line: item.task.number,
                text: item.task.line,
                replacement: replacement, undo: undo, request: request)
            {
            case .changed: break
            case .expired: return self.tell(Self.taskExpiredNotice, since: mark)
            case .refused:
                self.tell(Self.taskNotFoundNotice, since: mark)
                return self.tasksChanged(item.noteID)
            case .unanswered: return self.tell(Self.taskUnansweredNotice, since: mark)
            }
            let outcome = await self.performSave()
            saved = outcome == .saved || outcome == .clean
            if saved, self.notice == Self.taskNoteChangedNotice { self.notice = nil }
            if saved, !undo {
                self.taskRewritten?(
                    TaskAlert.id(note: item.noteID, line: item.task.line),
                    TaskAlert.id(note: item.noteID, line: replacement))
            }
            // A written save has listed them already.
            if outcome != .saved { self.tasksChanged(item.noteID) }
        }
        // The page takes the file's text, so the box can be checked again.
        if changedOutside {
            await refresh()
            tellTaskNotChanged()
        }
        return saved
    }

    /// Typing saved as a copy meanwhile has its own message, which must not hide that the box was not ticked.
    private func tellTaskNotChanged() {
        let dropped = Self.taskNoteChangedNotice
        guard let shown = notice else {
            notice = dropped
            return
        }
        guard shown != dropped else { return }
        notice = Notice(
            kind: shown.kind == .error ? .error : .warning, title: shown.title,
            message: shown.message + " " + dropped.title + ".", undo: shown.undo, reveal: shown.reveal)
    }

    /// The task on a line of the open note, as the page named it.
    func openTaskLine(session: String, line: Int, text: String) -> NoteTask? {
        guard let current = open, current.session == session, let task = TaskLine(text, number: line) else {
            return nil
        }
        return NoteTask(
            noteID: current.meta.id, title: current.meta.title, path: current.meta.path, task: task)
    }

    /// The same, only where its dates may be chosen: an open task whose line can be written.
    func schedulableTaskLine(session: String, line: Int, text: String) -> NoteTask? {
        openTaskLine(session: session, line: line, text: text).flatMap {
            $0.task.canSchedule && !$0.task.done ? $0 : nil
        }
    }

    nonisolated static let taskNoteChangedNotice = Notice(
        kind: .error, title: "That task was not changed",
        message: "Its note changed or was removed outside the app, so nothing was changed.")

    private static let taskExpiredNotice = Notice(
        kind: .error, title: "That task was not completed",
        message: "The request waited too long, so nothing was changed. Check its box again.")

    private static let taskUnansweredNotice = Notice(
        kind: .error, title: "Check this task in its note",
        message: "The editor did not answer, so the change may or may not have been made.")

    private static let pinNotMoved = "The note was not pinned again"

    nonisolated static let taskNotFoundNotice = Notice(
        kind: .error, title: "Check this task in its note",
        message: "Its line changed, or another line reads the same, so nothing was changed.")

    private func taskNotFound() { notice = Self.taskNotFoundNotice }

    /// The folder a new note goes to: the binder or book on screen, else Loose Notes.
    var newNoteFolder: String {
        if showingDeleted || showingTasks || searchesEverywhere { return "" }
        switch scope {
        case .all, .loose: return ""
        case .binder(let path), .book(let path): return path
        }
    }

    /// A new note where the person is, or in `place` for New Note Here.
    func newNote(in place: String? = nil) async {
        await act { await self.performNewNote(in: place) }
    }

    /// A new sticky, in the same place a new note would go.
    func newSticky(in place: String? = nil) async {
        await act { await self.performNewNote(in: place, sticky: true) }
    }

    private func performNewNote(in place: String?, sticky: Bool = false) async {
        guard !refusedWhileHeld() else { return }
        let folder = place ?? newNoteFolder
        // New Note Here on another binder or book goes there first, so Back returns.
        // From Tasks the note is a loose one, and Back returns to them.
        let jump = showingTasks || (place != nil && (showingDeleted || newNoteFolder != folder))
        let name = folder.split(separator: "/").last.map(String.init) ?? "Loose Notes"
        guard await leave() else { return }
        var made: NoteContent?
        attempt("A new note could not be created in \(name)") {
            // A binder or book that holds nothing has no folder yet. It is made only while it is still listed.
            if !folder.isEmpty, try LibraryRoles(text: self.store.readRoles())[folder] != nil {
                try self.store.ensureFolder(folder)
            }
            made = try self.store.create(title: nil, folder: folder)
        }
        guard let made else { return }
        // A sticky that could not be marked keeps that message.
        let marked = !sticky || performSetSticky(made.meta.id, true)
        if jump {
            let from = visit()
            query = ""
            performShow(folder.isEmpty ? .all : roles.isBook(folder) ? .book(folder) : .binder(folder))
            backVisits.append(from)
            forwardVisits = []
        } else {
            if showingDeleted { scope = .all }
            showingDeleted = false
            attempt("Your notes could not be listed") { try reloadList() }
        }
        guard await show(made, place: nil) else { return }
        // The search and filters stay as they are: when they hide it, the app says where it went instead.
        if marked && !notes.contains(where: { $0.meta.id == made.meta.id }) {
            notice = Notice(
                kind: .info, title: "Created in \(name)", message: "",
                reveal: folder.isEmpty ? nil : .init(note: made.meta.id, folder: folder))
        }
        // A sticky needs no name: the keyboard goes to its text.
        guard !sticky else { return }
        titleFocus += 1
        await page.focusTitle()
    }

    /// False when the open was refused, by Quick Sticky or because the open note could not be saved: nothing has
    /// changed then, and the reason is told. A note that is gone or unreadable is told too, but is not a refusal.
    @discardableResult private func performOpen(_ id: String, place: Place?) async -> Bool {
        if open?.meta.id == id { return true }
        // Quick Sticky lets go of this note first, so two editors never hold it.
        if let refusal = await claim(id) {
            notice = refusal
            return false
        }
        guard await leave() else { return false }
        showingDeleted = false
        var note: NoteContent?
        attempt("The note could not be opened") { note = try self.store.read(id) }
        guard let note else { return true }
        _ = await show(note, place: place)
        return true
    }

    /// Saves what is open before it is left, always asking the page: the app's own record can lag behind it.
    /// True when it is safe to go on.
    private func leave() async -> Bool {
        let safe = await performSave().isSafe
        if !safe { _ = refusedWhileHeld() }
        return safe
    }

    /// Everything about the open note that a failed hand-over puts back.
    private struct Snapshot {
        let open: Open?
        let reported: Int
        let clean: Int
        let looksChanged: Bool
        let state: SaveState
        let looksBase: String?
        let looksPending: String?
        let looksTaken: String?
        let looksSeen: String?
        let looksReadable: Bool
        let looksStale: Bool
    }

    /// Gives the page a note. When the page holds something newer than what was saved, it refuses; that is saved
    /// and the call repeated. `replacing` is for loading a changed file over the open note: if saving wrote
    /// anything, that file has changed again and nothing is loaded. False, with the page restarted, if it did not answer.
    private func show(_ note: NoteContent, place: Place?, replacing: Bool = false) async -> Bool {
        for _ in 0..<AppConfig.leaveAttempts {
            cancelTimers()
            let before = Snapshot(
                open: open, reported: reported, clean: clean, looksChanged: looksChanged, state: state,
                looksBase: looksBase, looksPending: looksPending, looksTaken: looksTaken,
                looksSeen: looksSeen, looksReadable: looksReadable,
                looksStale: looksStale)
            let leaving = open.map { Leaving(session: $0.session, revision: clean, title: $0.meta.title) }
            let session = makeSession()
            var request = OpenRequest(
                session: session, id: note.meta.id, title: note.meta.title, text: note.text, hash: note.hash,
                looks: loadLooks(), place: place, leaving: leaving)
            // Looks may have changed since the list was read.
            inheritPapers()
            request.paper = details.stickies[note.meta.id]?.css
            request.notebook = notebookColors(of: note.meta)
            request.mentions = true
            // Set before the page answers, so nothing it reports about this session can arrive first.
            reset()
            open = Open(
                meta: note.meta, hash: note.hash, text: note.text, session: session, paper: request.paper,
                notebook: request.notebook)
            switch await page.open(request) {
            case .ready:
                // The page now shows the file's looks, so what it hands over is no preview any more.
                dropStuckLooks()
                state = .saved
                places.save(LastPlace(id: note.meta.id, place: place))
                return true
            case .behind:
                open = before.open
                reported = before.reported
                clean = before.clean
                looksChanged = before.looksChanged
                looksBase = before.looksBase
                looksPending = before.looksPending
                looksTaken = before.looksTaken
                looksSeen = before.looksSeen
                looksReadable = before.looksReadable
                looksStale = before.looksStale
                state = before.state
                let outcome = await performSave()
                guard outcome.isSafe, !(replacing && outcome != .clean) else { return false }
            case .silent:
                reset()
                notice = Notice(
                    kind: .error, title: "The editor did not answer",
                    message: "Nothing was changed. Open the note again.")
                page.restart()
                return false
            }
        }
        notice = Notice(
            kind: .warning, title: "The note is still being typed in",
            message: "Try again when you pause.")
        return false
    }

    /// Forgets the open note. Text kept from a failed save stays: it is still owed to a recovery copy.
    private func reset() {
        open = nil
        reported = 0
        clean = 0
        looksChanged = false
        looksTaken = nil
        looksSeen = nil
    }

    // MARK: Messages from the page

    /// The page's text changed. Messages from any session but the current one are ignored.
    func pageChanged(session: String, revision: Int) {
        typed()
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

    /// A preview of looks: `held` returns once what was owed is saved and the page's looks are no longer written.
    struct LooksPreview {
        let id: Int
        let held: Task<Void, Never>
    }

    /// Starts a preview, or takes over one whose end has not been asked for. The hold is queued at once, so it
    /// is carried out before this preview's end and before anything asked for later.
    func beginLooksPreview() -> LooksPreview {
        looksPreviews += 1
        let held: Task<Void, Never>
        if looksPreview != nil, let looksHolding {
            held = looksHolding
        } else {
            held = submit {
                _ = await self.performSave()
                self.looksHeld = true
            }
            looksHolding = held
        }
        looksPreview = looksPreviews
        return LooksPreview(id: looksPreviews, held: held)
    }

    /// The preview is ending: `sent` returns once the page has the chosen or restored look. The end is queued at
    /// once, so whatever is asked for afterwards finds the look in place. Only the current preview can be ended.
    func endLooksPreview(_ id: Int, after sent: @escaping () async -> Void) {
        guard id == looksPreview else { return }
        looksPreview = nil
        looksEnded = id
        var arrived = false
        let sending = Task {
            await sent()
            arrived = true
        }
        submit {
            // The page's time runs from the queue reaching an ending, since `sent` may wait for the queued hold.
            // Endings already in line behind it share that time, so they are not waited for one after another.
            if self.looksClock.map({ id > $0.through }) ?? true {
                self.looksClock = (
                    self.looksEnded, Task { [sleep = self.sleep] in try? await sleep(AppConfig.pageAnswer) }
                )
            }
            var inTime = arrived
            if !inTime, let limit = self.looksClock?.limit {
                inTime = await self.answered(sending, before: limit)
            }
            if inTime { return await self.finishPreview() }
            // The page may still show the preview, so its looks stay held: none of them is written as a choice.
            let session = self.open?.session
            self.looksStuck = (id, session)
            self.looksHeld = true
            self.notice = Notice(
                kind: .warning, title: Self.unconfirmedLooks,
                message:
                    "The editor has not confirmed it, so it was not saved. Check it after reopening the note."
            )
            Task {
                await sending.value
                self.submit {
                    // A late answer speaks for its own preview only, never once a newer one has begun.
                    guard let stuck = self.looksStuck, stuck.preview == id,
                        stuck.session == self.open?.session,
                        self.looksPreviews == id
                    else { return }
                    await self.finishPreview()
                }
            }
        }
    }

    private static let unconfirmedLooks = "Your last look may not be saved"

    /// The page shows the file's looks again, or nothing, so what it never confirmed is gone.
    private func dropStuckLooks() {
        guard looksStuck != nil else { return }
        looksStuck = nil
        looksSeen = nil
        if looksPreview == nil { looksHeld = false }
        looksDropped = true
    }

    /// Told after the job that dropped it, so that job's own message cannot hide it.
    private func tellDroppedLooks() {
        guard looksDropped else { return }
        looksDropped = false
        let lost = "Your last look change was not saved."
        if let shown = notice, shown.title != Self.unconfirmedLooks {
            notice = Notice(
                kind: shown.kind == .error ? .error : .warning, title: shown.title,
                message: shown.message.isEmpty ? lost : shown.message + " " + lost,
                undo: shown.undo, reveal: shown.reveal)
        } else {
            notice = Notice(
                kind: .warning, title: "Your looks were not saved",
                message: "The editor never confirmed your last change. Choose it again.")
        }
    }

    /// The page has confirmed the end. What it shows is collected before anything is taken for a choice, since what
    /// was seen may still be the preview, and written at once: a page restart queued next would drop it.
    private func finishPreview() async {
        _ = await performSave()
        adoptLooks()
        // What was said about an unconfirmed end no longer holds once its look is written.
        if await performSave().isSafe, looksPending == nil, notice?.title == Self.unconfirmedLooks {
            notice = nil
        }
    }

    /// Whether `sending` finished before the time the page has to answer ran out. Nothing queued is waited for here.
    private func answered(_ sending: Task<Void, Never>, before limit: Task<Void, Never>) async -> Bool {
        await withCheckedContinuation { done in
            var waiting: CheckedContinuation<Bool, Never>? = done
            Task {
                await limit.value
                waiting?.resume(returning: false)
                waiting = nil
            }
            Task {
                await sending.value
                waiting?.resume(returning: true)
                waiting = nil
            }
        }
    }

    /// The preview is over and the page shows the person's choice again.
    private func adoptLooks() {
        looksHeld = false
        looksStuck = nil
        // The page does not send these again, so unless a newer one follows they are what it shows.
        if let looksSeen { looksTaken = looksSeen }
        looksSeen = nil
        if looksChanged { unsaved() }
    }

    /// The title field holds a name the page has not reported yet.
    func titleIsHalfTyped() async -> Bool {
        var half = false
        await enqueue {
            guard let session = self.open?.session,
                let reply = await self.page.take(session: session), self.open?.session == session
            else { return }
            // The page will not send these looks twice: the next save writes them.
            if let looks = reply.looks { self.keepTaken(looks) }
            half = reply.title != nil
        }
        return half
    }

    /// Looks from a reply, set aside while a choice is being previewed.
    private func keepTaken(_ looks: String) {
        if looksHeld { looksSeen = looks } else { looksTaken = looks }
    }

    /// The person finished editing the title. The title travels with the next `take`, so this only asks for a save.
    func pageTitled(session: String) {
        guard session == open?.session else { return }
        Task {
            // A rename is the person's own action: it goes ahead of an automatic sync.
            await goFirst()
            await enqueue {
                guard self.open?.session == session else { return }
                _ = await self.performSave()
            }
        }
    }

    /// The page asks for a file to be kept; the answer says where it went.
    func pageAttach(_ file: AttachRequest) {
        guard file.session == open?.session else { return }
        Task {
            await act {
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
        guard let session = open?.session else { return }
        state = .saving
        pause?.cancel()
        pause = Task { [sleep] in
            try? await sleep(AppConfig.autosavePause)
            if !Task.isCancelled { await self.autosave(session) }
        }
        if longest == nil {
            longest = Task { [sleep] in
                try? await sleep(AppConfig.autosaveLongest)
                if !Task.isCancelled { await self.autosave(session) }
            }
        }
    }

    private func autosave(_ session: String) async {
        await enqueue {
            guard self.open?.session == session else { return }
            // A title is half typed while the person is still writing it: only finishing it, leaving, quitting or
            // saving by hand applies it.
            _ = await self.performSave(applyingTitle: false)
        }
    }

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
        await enqueue {
            outcome = await self.performSave()
            if !outcome.isSafe, self.store.gate.isHeld {
                self.notice = Self.busyNotice("Your text is not saved yet. It saves by itself in a moment.")
            }
        }
        return outcome
    }

    /// Asks the page for the text, the title and the place and makes them safe: text first, then the title,
    /// then looks. Always asks, whatever the app believes has changed: its record can lag behind the page.
    private func performSave(forQuit: Bool = false, applyingTitle: Bool = true) async -> SaveOutcome {
        cancelTimers()
        guard let current = open else { return .clean }
        let failedBefore = state == .failed
        // A reply from before changes we know of means typing went on while it was made: ask again. An empty reply
        // for a note nobody changed is not the text.
        var reply: Taken?
        for _ in 0..<AppConfig.leaveAttempts {
            guard let answer = await page.take(session: current.session), open?.session == current.session
            else {
                guard open?.session == current.session else { return .clean }
                if forQuit {
                    state = .failed
                    return .unanswered
                }
                await pageNotAnswering()
                return .unanswered
            }
            // Even from a reply that is asked again: the page will not send these looks twice.
            if let looks = answer.looks { keepTaken(looks) }
            if answer.revision >= reported,
                !(answer.text.isEmpty && answer.revision == 0 && !current.text.isEmpty)
            {
                reply = answer
                break
            }
        }
        guard let taken = reply else {
            state = .failed
            notice = Notice(
                kind: .error, title: "Not saved yet",
                message:
                    "The editor sent something unexpected, so nothing was written. Your text is still in the editor."
            )
            return .unanswered
        }
        reported = max(reported, taken.revision)
        if let place = taken.place { places.save(LastPlace(id: current.meta.id, place: place)) }

        var outcome = SaveOutcome.clean
        if same(taken.text, current.text) {
            if !store.gate.isHeld { store.dropHeldCopy(id: current.meta.id) }
            clean = taken.revision
            if unsavedCopy?.session == current.session { unsavedCopy = nil }
        } else {
            outcome = await writeNote(current, taken)
        }
        guard outcome.isSafe else {
            // A title typed during a hold is renamed to on release, after the text.
            if applyingTitle, store.gate.isHeld, taken.title != nil { titleUnwritten = true }
            return outcome
        }
        let moved = outcome == .saved && open?.meta.id != current.meta.id
        if applyingTitle {
            titleUnwritten = false
            if let title = taken.title, !(await applyTitle(title)) {
                outcome = .failed
                titleUnwritten = true
            }
        }
        // The looks just taken name the old id. The page is asked again, and now files them under the new one. Only
        // after the title: a take marks what the title field holds as told, and a rename would then replace it.
        if moved, let looks = await page.take(session: current.session)?.looks,
            open?.session == current.session
        {
            keepTaken(looks)
        }
        // Neither of these is ever a preview, so a choice owed from before one is written during it too.
        if outcome.isSafe, let looks = looksTaken ?? looksPending {
            looksTaken = nil
            saveLooks(looks)
        }
        if !looksHeld { looksChanged = false }
        if outcome.isSafe, !titleUnwritten, looksPending == nil, !(looksStuck != nil && looksSeen != nil) {
            quitWarned = false
        }
        if outcome.isSafe, reported <= clean { savedSince(main: true, quick: false) }
        if outcome != .failed {
            state = reported > clean ? .saving : (outcome == .conflict ? .conflict : .saved)
            if failedBefore, notice?.kind == .error { notice = nil }
        }
        return outcome
    }

    /// Moves what the app keeps under a note's id to the one its `id:` line now names. The core keeps the old id when a
    /// note it knows of holds the typed one. An entry already kept under the new id is still left as it is.
    private func follow(_ old: Open, to id: String, place: Place?) async {
        if !detailsUnreadable {
            writeDetails("The note’s sticky setting was not kept") {
                try LibraryDetails.text($0, moving: old.meta.id, to: id)
            }
        }
        // The core leaves out a pin whose note is gone, so only the new one is written.
        let owed = owedPins.remove(old.meta.id) != nil
        var unpinned: (any Error)?
        if owed || pinned.contains(old.meta.id) {
            do { try store.pin(id) } catch {
                owedPins.insert(id)
                unpinned = error
            }
        }
        if let place { places.save(LastPlace(id: id, place: place)) }
        attempt("Your notes could not be listed") { try reloadList() }
        // Said last: a list that also failed shows that itself, and must not hide that the pin was not moved.
        if let unpinned {
            notice = Notice(kind: .error, title: Self.pinNotMoved, message: describe(unpinned))
        }
    }

    /// Renames the open note to a title the person typed. A failure is told, and the title is left in the field.
    private func applyTitle(_ title: String) async -> Bool {
        guard let current = open, title != current.meta.title else { return true }
        do {
            let meta = try store.rename(current.meta.id, to: title)
            open?.meta = meta
            await page.adopt(session: current.session, id: meta.id, title: meta.title, hash: current.hash)
            updateRow(meta)
            // Its tasks and any waiting reminder name the note.
            tasksChanged(meta.id)
            return true
        } catch is LibraryBusy {
            state = .failed
            return false
        } catch let held as SyncHold {
            // The text is saved; only the name waits. The field goes back, so leaving the note is not blocked.
            notice = Notice(kind: .warning, title: "The note was not renamed", message: held.reason)
            await page.adopt(
                session: current.session, id: current.meta.id, title: current.meta.title, hash: current.hash)
            return true
        } catch {
            notice = Notice(kind: .error, title: "The note was not renamed", message: describe(error))
            state = .failed
            return false
        }
    }

    private func writeNote(_ current: Open, _ taken: Taken) async -> SaveOutcome {
        do {
            putBackBeforeSaving(current.meta.path)
            switch try store.save(current.meta.id, text: taken.text, baseHash: current.hash) {
            case .saved(let note):
                store.dropHeldCopy(id: current.meta.id)
                open?.meta = note.meta
                open?.hash = note.hash
                open?.text = note.text
                clean = taken.revision
                if unsavedCopy?.session == current.session { unsavedCopy = nil }
                let renamed = note.meta.id != current.meta.id
                if renamed {
                    // An edit to the `id:` line. The page refuses a reply for an id it does not hold, so it takes the new
                    // one first. The name is unchanged, so a title still being typed stays.
                    await page.adopt(
                        session: current.session, id: note.meta.id, title: note.meta.title, hash: note.hash)
                }
                await page.saved(
                    session: current.session, revision: taken.revision, id: note.meta.id, hash: note.hash,
                    text: same(note.text, taken.text) ? nil : note.text)
                if renamed {
                    await follow(current, to: note.meta.id, place: taken.place)
                } else {
                    updateRow(note.meta)
                }
                tasksSaved(note, was: current.meta.id)
                return .saved
            case .conflict(let copy):
                store.dropHeldCopy(id: current.meta.id)
                open = Open(
                    meta: copy.meta, hash: copy.hash, text: copy.text, session: current.session,
                    notebook: current.notebook)
                clean = taken.revision
                if unsavedCopy?.session == current.session { unsavedCopy = nil }
                await page.adopt(
                    session: current.session, id: copy.meta.id, title: copy.meta.title, hash: copy.hash)
                await page.saved(
                    session: current.session, revision: taken.revision, id: copy.meta.id, hash: copy.hash,
                    text: same(copy.text, taken.text) ? nil : copy.text)
                // Removed by the sync and not put back: nothing is there to have been left as it is.
                let gone =
                    removedBySync[current.meta.path] != nil && (try? store.read(current.meta.id)) == nil
                let rest =
                    gone
                    ? "“\(current.meta.title)” was deleted on another device and is in Removed by sync."
                    : "“\(current.meta.title)” was left as it is."
                notice = Notice(
                    kind: .warning,
                    title: "This note changed outside the app",
                    message: "Your version was saved as a separate note, “\(copy.meta.title)” "
                        + "(file \(copy.meta.path)). \(rest)")
                attempt("Your notes could not be listed") { try reloadList() }
                tasksChanged(current.meta.id, copy.meta.id)
                return .conflict
            }
        } catch is LibraryBusy {
            // Not a failure to tell of: the text waits in memory, marked unsaved, and saves on release.
            unsavedCopy = UnsavedCopy(session: current.session, text: taken.text)
            // On disk too, so a crash during a long sync loses at most one autosave pause.
            store.keepHeldCopy(taken.text, id: current.meta.id)
            state = .failed
            return .failed
        } catch {
            unsavedCopy = UnsavedCopy(session: current.session, text: taken.text)
            state = .failed
            notice = Notice(
                kind: .error, title: "Not saved yet. Press ⌘S to try again", message: describe(error))
            return .failed
        }
    }

    // Looks never hold up the text: a failure here is told, and tried again with the next save.
    private func saveLooks(_ text: String) {
        // After a failed read the page holds no one's looks but its own: writing them would replace the rest.
        guard looksReadable, !looksStale else { return }
        do {
            let base = try looksBase ?? store.readLooks().hash
            switch try store.saveLooks(text, baseHash: base) {
            case .saved(let file):
                looksBase = file.hash
                looksPending = nil
                looksText = text
                refreshPapers()
            case .changed:
                // The base stays where it was: moving it to the new file would let the next save write this note's
                // whole file over the other device's entries. Looks are written again after the file is read again.
                looksPending = nil
                looksStale = true
                // A file that is not synced changed during a hold: what was chosen here is kept aside.
                let kept = releasing ? (try? store.keepRecoveryCopy(text)) : nil
                notice = Notice(
                    kind: .warning, title: "The looks file changed outside the app",
                    message: kept.map { "Your looks were kept as “\($0)” in the recovery folder. " }
                        .map { $0 + "Open another note and come back to continue." }
                        ?? "Looks changed in this note since then are not kept. "
                        + "Open another note and come back to continue.")
            }
        } catch is LibraryBusy {
            looksPending = text
        } catch {
            looksPending = text
            notice = Notice(kind: .warning, title: "Looks could not be saved", message: describe(error))
        }
    }

    private func loadLooks() -> String {
        // Looks still waiting for the hold to end are newer than the file.
        if store.gate.isHeld, let looksPending { return looksPending }
        do {
            let file = try store.readLooks()
            looksBase = file.hash
            looksPending = nil
            looksReadable = true
            looksStale = false
            looksText = file.text
            return file.text
        } catch {
            looksBase = nil
            looksPending = nil
            looksReadable = false
            notice = Notice(
                kind: .warning, title: "Looks could not be read",
                message: "Looks are not saved until they can be read. " + describe(error))
            return ""
        }
    }

    /// The page did not answer. Keep what an earlier failed save could not write, then reopen the note from disk.
    private func pageNotAnswering() async {
        state = .failed
        await recoverPage(
            message: "The editor stopped answering, so the last moments you typed may be missing.")
    }

    private func recoverPage(
        message: String = "The editor restarted, so the last moments you typed may be missing."
    ) async {
        guard let current = open else { return }
        // Text from a failed save is in no file: it goes to a recovery copy before anything is reset.
        let owed = store.gate.isHeld ? unsavedCopy?.text : nil
        let kept = writeRecoveryCopy()
        if let owed { heldTexts.append((current, owed)) }
        page.restart()
        dropStuckLooks()
        var note: NoteContent?
        do { note = try store.read(current.meta.id) } catch { note = nil }
        reset()
        guard let note else {
            notice = Notice(
                kind: .error, title: "The note could not be reopened", message: "Open it again from the list."
            )
            return
        }
        if await show(note, place: places.load()?.place), unsavedCopy == nil {
            let location = kept.map { " Your unsaved text was kept as “\($0)” in the recovery folder." } ?? ""
            notice = Notice(kind: .warning, title: "The editor restarted", message: message + location)
        }
    }

    /// Writes text a failed save left behind to a recovery copy. The file's name, or nil if there was none or
    /// it could not be written (the text is then still held and an error is shown).
    private func writeRecoveryCopy() -> String? {
        guard let copy = unsavedCopy else { return nil }
        do {
            let name = try store.keepRecoveryCopy(copy.text)
            unsavedCopy = nil
            return name
        } catch {
            notice = Notice(
                kind: .error, title: "Your text could not be kept",
                message: "Nothing was saved. Copy your text somewhere safe before quitting.")
            return nil
        }
    }

    /// Last resort when quitting after a failed save. False, with an error
    /// notice, if even this fails: the app must then stay open.
    func keepRecoveryCopy() -> Bool {
        unsavedCopy == nil || writeRecoveryCopy() != nil
    }

    /// The Quick Sticky problem is gone or its capture ended: the next one holds a quit again.
    func quickStickyResolved() {
        quickStickyWarned = false
        savedSince(main: false, quick: true)
    }

    /// An editor saved with nothing outstanding, outside a quit: a waiting quit that needed it is over.
    private func savedSince(main: Bool, quick: Bool) {
        guard quitUnsettled, !quitting else { return }
        unsettledSaved = (unsettledSaved.main || main, unsettledSaved.quick || quick)
        if (!unsettledNeeds.main || unsettledSaved.main) && (!unsettledNeeds.quick || unsettledSaved.quick) {
            quitUnsettled = false
        }
    }

    /// The whole quit: Quick Sticky saves, then the main editor, in up to `AppConfig.quitPasses` passes. It ends
    /// at the first pass in which neither editor reported typing, so typing in either one during a save is saved
    /// by the next. If the last pass still saw typing, the quit waits once with a message; asking again goes ahead,
    /// so typing cannot hold a quit for ever.
    func quit(typed: () -> Int, saveQuickSticky: () async -> Notice?) async -> (allowed: Bool, held: Notice?)
    {
        // A sync that does not stop in time leaves the hold in place, and the quit says so.
        await stopSync()
        var held: Notice?
        var needs = (main: false, quick: false)
        quitting = true
        defer { quitting = false }
        for _ in 0..<AppConfig.quitPasses {
            let quickBefore = typed()
            let mainBefore = (open?.session, reported)
            held = await saveQuickSticky()
            guard await prepareToQuit(quickSticky: held) else { return (false, held) }
            needs = (open?.session != mainBefore.0 || reported != mainBefore.1, typed() != quickBefore)
            if !needs.main, !needs.quick {
                quitUnsettled = false
                return (true, held)
            }
        }
        if quitUnsettled { return (true, held) }
        quitUnsettled = true
        unsettledNeeds = needs
        unsettledSaved = (false, false)
        let notice = Notice(
            kind: .warning, title: "Still saving what you typed",
            message: "Quit again in a moment. Quitting now may lose the last words.")
        self.notice = notice
        // Quick Sticky is brought forward only when it was one of the editors still typing.
        return (false, needs.quick ? notice : nil)
    }

    /// Saves what is open. True when quitting loses nothing, or the text was kept in a recovery copy. A page that
    /// does not answer cancels quitting once, with an explanation; asking again goes ahead. So does Quick Sticky's
    /// own reason, when it has one.
    func prepareToQuit(quickSticky: Notice? = nil) async -> Bool {
        var allowed = true
        // From the first step: adding the new task reads the list again, which can drop a title.
        collectingLost = true
        defer { collectingLost = false }
        // Words still in the new task row or in a title field go into their notes first.
        _ = await addingDraft?.value
        if taskDraft?.hasWords == true { _ = await addDraft() }
        // By key: a row can move while the one before it is written.
        for key in taskRenames.values.map(\.key) {
            if let id = taskRenames.row(of: key) { await commitRename(id) }
        }
        await enqueue {
            if quickSticky == nil { self.quickStickyWarned = false }
            let outcome = await self.performSave(forQuit: true)
            // Edits held only in memory: the person is told once and a second quit goes ahead.
            let held: Notice? =
                if outcome == .unanswered {
                    Notice(
                        kind: .error, title: "The editor is not answering",
                        message:
                            "What you typed in the last moments may not be saved. Quit again to leave anyway."
                    )
                } else if self.store.gate.isHeld, self.unsavedCopy != nil || !self.heldTexts.isEmpty {
                    Notice(
                        kind: .warning, title: Self.busyTitle,
                        message: "What you typed is not in the note yet. Quit again to leave anyway; "
                            + "a copy is kept in the recovery folder."
                    )
                } else if self.titleUnwritten {
                    Notice(
                        kind: .error, title: "The new title was not saved",
                        message: "The note keeps its old name. Quit again to leave anyway.")
                } else if self.looksPending != nil || self.looksTaken != nil
                    || (self.looksStuck != nil && self.looksSeen != nil)
                {
                    Notice(
                        kind: .error, title: "Your looks were not saved",
                        message: (outcome.isSafe
                            ? "The text is saved, but the looks you changed are not."
                            : "The looks you changed are not saved, and neither is the text.")
                            + " Quit again to leave anyway."
                    )
                } else {
                    nil
                }
            // The task words have their own memory: a safe save of the open note must not ask about them again.
            let words: Notice? =
                if let draft = self.taskDraft, draft.hasWords, self.warnedDraft != draft {
                    Notice(
                        kind: .error, title: "The new task was not added",
                        message: "What you typed is still in Tasks. Quit again to leave anyway.")
                } else if !self.lostAtQuit.isEmpty {
                    Self.lostTitles(self.lostAtQuit, then: " Quit again to leave anyway.")
                } else if !self.taskRenames.isEmpty, self.warnedRenames != self.taskRenames {
                    Notice(
                        kind: .error, title: "A task title was not saved",
                        message: "What you typed is still in Tasks. Quit again to leave anyway.")
                } else {
                    nil
                }
            // Each is told once, and only the one shown is used up; with both, the quit waits twice.
            if let held, !self.quitWarned {
                self.quitWarned = true
                self.notice = held
                allowed = false
            } else if let words {
                if self.taskDraft?.hasWords == true, self.warnedDraft != self.taskDraft {
                    self.warnedDraft = self.taskDraft
                } else if !self.lostAtQuit.isEmpty {
                    self.lostAtQuit = []
                } else {
                    self.warnedRenames = self.taskRenames
                }
                self.notice = words
                allowed = false
            } else if let quickSticky, !self.quickStickyWarned {
                self.quickStickyWarned = true
                self.notice = quickSticky
                allowed = false
            } else {
                allowed = self.keepRecoveryCopy()
            }
        }
        return allowed
    }

    // MARK: Delete, restore

    /// Moves the open note to Recently Deleted at once, with a message that offers Undo. It acts on the note that
    /// was open when it was asked for, never on whichever is open when its turn comes.
    func deleteOpenNote() async {
        let session = open?.session
        await act {
            guard !self.refusedWhileHeld() else { return }
            guard let session, let gone = await self.deleteOpen(session) else { return }
            self.attempt("Your notes could not be listed") { try self.reloadList() }
            self.notice = Notice(
                kind: .info, title: "Moved “\(gone.title)” to Recently Deleted", message: "",
                undo: .delete(deletionIds: [gone.deletionId]))
        }
    }

    /// Deletes the given notes from the list, with one message whose Undo brings them all back. The open note is
    /// saved and closed first, as for a single delete; the others are moved straight to Recently Deleted.
    func deleteNotes(_ ids: [String]) async {
        await act {
            guard !self.refusedWhileHeld() else { return }
            let paths = ids.compactMap { try? self.store.read($0).meta.path }
            if let reason = paths.lazy.compactMap({ self.store.syncHold($0, isFolder: false, deletion: true) }
            ).first {
                self.notice = Notice(kind: .warning, title: "Nothing was deleted", message: reason)
                return
            }
            var gone: [DeletedNote] = []
            var failure: Error?
            for id in ids {
                if let session = self.open?.session, id == self.openID {
                    if let entry = await self.deleteOpen(session) { gone.append(entry) }
                } else {
                    do { gone.append(try self.store.delete(id)) } catch { failure = failure ?? error }
                }
            }
            guard !gone.isEmpty else {
                if let failure {
                    self.notice = Notice(
                        kind: .error, title: "The note was not deleted", message: self.describe(failure))
                }
                return
            }
            self.attempt("Your notes could not be listed") { try self.reloadList() }
            self.tasksChanged()
            let undo = Notice.Undo.delete(deletionIds: gone.map(\.deletionId))
            if let failure {
                self.notice = Notice(
                    kind: .error, title: "Some notes were not deleted", message: self.describe(failure),
                    undo: undo)
            } else {
                let title =
                    gone.count == 1
                    ? "Moved “\(gone[0].title)” to Recently Deleted"
                    : "Moved \(gone.count) notes to Recently Deleted"
                self.notice = Notice(kind: .info, title: title, message: "", undo: undo)
            }
        }
    }

    // MARK: Deleting a binder or book

    /// What "Delete Section…" asks about. Nil, with the reason told, when it cannot be said which folder is meant or
    /// what is inside it.
    func folderDeletion(_ path: String) -> FolderDeletion? {
        let failed = "The folder can’t be deleted"
        guard let path = store.diskSpelling(path) else {
            notice = Notice(
                kind: .error, title: failed,
                message:
                    "Two folders have names that differ only in accents or capitals, so it is not clear which is meant."
            )
            return nil
        }
        guard let inside = notesInside(path) else {
            notice = Notice(kind: .error, title: failed, message: "The library could not be listed.")
            return nil
        }
        return FolderDeletion(
            path: path, isBook: roles.isBook(path), notes: inside.map(\.id).sorted(),
            hasOtherFiles: store.holdsFiles(path, besides: Set(inside.map(\.path))))
    }

    /// Moves every note in the folder to Recently Deleted, then removes the folders left empty. Returns a new
    /// question, with nothing deleted, when the folder's notes are no longer the ones that were counted.
    @discardableResult func deleteFolder(_ plan: FolderDeletion) async -> FolderDeletion? {
        var again: FolderDeletion?
        await act { again = await self.performDeleteFolder(plan) }
        return again
    }

    private func performDeleteFolder(_ plan: FolderDeletion) async -> FolderDeletion? {
        guard !refusedWhileHeld() else { return nil }
        let path = plan.path
        let failed = "Nothing was deleted"
        func refuse(_ message: String) -> FolderDeletion? {
            notice = Notice(kind: .error, title: failed, message: message)
            return nil
        }
        guard store.diskSpelling(path) == path else { return refuse("The folder’s name is no longer clear.") }
        if let reason = store.syncHold(path, isFolder: true, deletion: true) { return refuse(reason) }
        guard await finishPendingMove() else { return nil }
        // The roles are rewritten afterwards, so the file must be readable whole before anything goes.
        do { _ = try LibraryRoles.whole(text: store.readRoles()) } catch {
            return refuse("The library’s own files could not be read completely.")
        }
        guard await leave() else { return refuse("What you typed could not be saved.") }
        guard let first = notesInside(path) else { return refuse("The library could not be listed.") }
        if first.map(\.id).sorted() != plan.notes { return changed(path) }
        // Every window showing one of these notes saves it and lets go, or nothing is deleted.
        for note in first {
            if let refusal = await claim(note.id) { return refuse(refusal.title + ". " + refusal.message) }
        }
        guard let inside = notesInside(path) else { return refuse("The library could not be listed.") }
        if inside.map(\.id).sorted() != plan.notes { return changed(path) }

        var gone: [DeletedNote] = []
        // The open note goes first: if it cannot, nothing else has gone.
        let ordered = inside.sorted {
            ($0.id == openID ? 0 : 1, $0.path) < ($1.id == openID ? 0 : 1, $1.path)
        }
        for note in ordered {
            var reason: String?
            if note.id == openID, let session = open?.session {
                if let entry = await deleteOpen(session) {
                    gone.append(entry)
                } else {
                    reason = notice?.message ?? ""
                }
            } else {
                do { gone.append(try store.delete(note.id)) } catch { reason = describe(error) }
            }
            guard let reason else { continue }
            attempt("Your notes could not be listed") { try self.reloadList() }
            tasksChanged()
            notice = Notice(
                kind: .error, title: "The folder was not deleted",
                message:
                    "\(gone.count) of \(inside.count) notes were moved to Recently Deleted. “\(note.title)” was kept, "
                    + "and so was everything after it. \(reason)",
                undo: gone.isEmpty ? nil : .delete(deletionIds: gone.map(\.deletionId)))
            return nil
        }

        let folders = store.removeEmptyFolders(path)
        let removedRoles = dropRoles(under: path)
        leaveRemovedPlaces(under: path)
        attempt("Your notes could not be listed") { try self.reloadList() }
        tasksChanged()
        let kind = plan.isBook ? "notebook" : "section"
        let undo = Notice.Undo.folderDelete(
            FolderRemoval(deletionIds: gone.map(\.deletionId), folders: folders, roles: removedRoles ?? [:]))
        if store.folderState(path) != .no {
            notice = Notice(
                kind: .warning, title: "The \(kind) “\(FolderPaths.name(path))” was kept",
                message: (gone.isEmpty ? "" : "Its notes are in Recently Deleted. ")
                    + "The folder still holds files, so it was not removed.",
                undo: undo)
        } else if removedRoles == nil {
            notice = Notice(
                kind: .warning,
                title: "Deleted “\(FolderPaths.name(path))”, but the library’s roles were not updated",
                message: "It may still show as an empty \(kind).", undo: undo)
        } else {
            notice = Notice(
                kind: .info, title: "Deleted the \(kind) “\(FolderPaths.name(path))”", message: "", undo: undo
            )
        }
        return nil
    }

    private func changed(_ path: String) -> FolderDeletion? {
        var next = folderDeletion(path)
        next?.changed = true
        return next
    }

    /// Drops the roles of the folders under `path` that are no longer there, keeping a copy in the app's preferences.
    /// Colors and saved order stay in the library file. Nil when the roles file could not be written.
    private func dropRoles(under path: String) -> [String: LibraryRoles.Role]? {
        var removed: [String: LibraryRoles.Role] = [:]
        do {
            _ = try changeRoles { current in
                var next = current
                removed = [:]
                for folder in current.folders
                where FolderPaths.isInside(folder, path) && store.folderState(folder) == .no {
                    removed[folder] = current[folder]
                    next.set(folder, nil)
                }
                // Remembered before the file is written, so a crash in between loses nothing.
                remember(removed)
                return next
            }
            return removed
        } catch {
            return nil
        }
    }

    private func remember(_ removed: [String: LibraryRoles.Role]) {
        guard !removed.isEmpty else { return }
        places.saveRemovedRoles(places.removedRoles().merging(removed) { _, new in new })
    }

    /// The list and Back and Forward do not stay in a folder that is gone.
    private func leaveRemovedPlaces(under path: String) {
        func gone(_ place: Scope) -> Bool {
            switch place {
            case .binder(let folder), .book(let folder):
                FolderPaths.isInside(folder, path) && store.folderState(folder) == .no
            case .all, .loose: false
            }
        }
        if gone(scope) {
            let parent = FolderPaths.parent(path)
            scope = parent.isEmpty ? .all : .binder(parent)
        }
        backVisits.removeAll { gone($0.scope) }
        forwardVisits.removeAll { gone($0.scope) }
    }

    /// Gives roles back to folders that have none. A role set since is kept.
    private func giveBack(_ roles: [String: LibraryRoles.Role]) {
        guard !roles.isEmpty else { return }
        attempt("The section or notebook was not brought back") {
            _ = try self.changeRoles { current in
                var next = current
                for (folder, role) in roles where current[folder] == nil { next.set(folder, role) }
                return next
            }
            // Given back once: a role removed later stays removed.
            self.places.saveRemovedRoles(self.places.removedRoles().filter { roles[$0.key] == nil })
        }
    }

    private func undoFolderDelete(_ removal: FolderRemoval) async {
        await act {
            guard !self.refusedWhileHeld(keeping: .folderDelete(removal)) else { return }
            // A folder that cannot be made again is made by its notes' restore, or stays gone.
            for folder in removal.folders.reversed() { try? self.store.ensureFolder(folder) }
            var failed = 0
            for id in removal.deletionIds {
                do { self.tasksChanged(try self.store.restore(id).id) } catch { failed += 1 }
            }
            self.giveBack(removal.roles)
            self.attempt("Your notes could not be listed") {
                try self.reloadDeleted()
                try self.reloadList()
            }
            self.tasksChanged()
            if failed > 0 {
                self.notice = Notice(
                    kind: .error,
                    title: failed == 1 ? "1 note was not restored" : "\(failed) notes were not restored",
                    message: "They are still in Recently Deleted.")
            }
        }
    }

    /// Saves and closes the open note of `session`, then moves it to Recently Deleted. Returns its entry; on a
    /// failure it says why and leaves the note open or shows it again. Runs inside the queue.
    private func deleteOpen(_ session: String) async -> DeletedNote? {
        guard open?.session == session else { return nil }
        var closed = false
        for _ in 0..<AppConfig.leaveAttempts {
            let outcome = await performSave()
            guard outcome == .clean || outcome == .saved, let current = open,
                current.session == session
            else { return nil }
            let leaving = Leaving(session: session, revision: clean, title: current.meta.title)
            switch await page.close(session: session, leaving: leaving) {
            case .ready: closed = true
            case .behind: continue
            case .silent:
                await pageNotAnswering()
                return nil
            }
            break
        }
        guard closed, let target = open?.meta.id else { return nil }
        do {
            let gone = try store.delete(target)
            reset()
            dropStuckLooks()
            places.save(nil)
            tasksChanged(target)
            return gone
        } catch {
            notice = Notice(
                kind: .error, title: "The note was not deleted", message: describe(error))
            // The page was closed: show the note again from disk, where its text was just saved.
            if let note = try? store.read(target) {
                reset()
                _ = await show(note, place: places.load()?.place)
            }
            return nil
        }
    }

    /// Pins or unpins a note; the list shows it at once. A failure says so and changes nothing. A note whose file has no id
    /// line is first given that one line (and nothing else), only because it is being pinned.
    func setPinned(_ id: String, _ pin: Bool) async {
        await act {
            guard !self.refusedWhileHeld() else { return }
            self.owedPins.remove(id)
            var wroteID = false
            // The menu can name the open note, or one the list is not showing: its file says whether it has an id.
            if pin,
                let meta = self.notes.first(where: { $0.meta.id == id })?.meta
                    ?? (self.open?.meta.id == id ? self.open?.meta : (try? self.store.read(id))?.meta),
                !meta.hasStableId
            {
                guard await self.writeID(of: id, for: .pin) else { return }
                wroteID = true
            }
            // The id stays once it is written, so pinning again works.
            self.attempt(
                pin
                    ? (wroteID ? "The note was given its id but not pinned" : "The note was not pinned")
                    : "The note was not unpinned"
            ) {
                if pin { try self.store.pin(id) } else { try self.store.unpin(id) }
                self.pinned = (try? self.store.pinned()) ?? []
            }
        }
    }

    /// Writes the id line of a note that has none, through the core's one function for it, so it can be pinned. The open note's
    /// typing is saved first through the ordinary save, and the page is told of the line the way it is after any save. False
    /// (with a message, and nothing pinned) when the note could not be saved, the file changed elsewhere, or its front matter
    /// cannot take an id. Nothing is keyed by a new id: the line holds the id the note already has.
    enum IDUse { case pin, mention }

    func writeID(of id: String, for use: IDUse) async -> Bool {
        let title = use == .pin ? "The note was not pinned" : "The note was not mentioned"
        if let current = open, current.meta.id == id {
            let mark = messages.showing
            let outcome = await performSave()
            guard outcome == .saved || outcome == .clean, let saved = open, saved.meta.id == id else {
                // A save that failed or made a conflict copy has already said why.
                if messages.showing == mark {
                    notice = Notice(
                        kind: .error, title: title,
                        message: "The note could not be saved first, so it was left as it is.")
                }
                return false
            }
            if saved.meta.hasStableId { return true }
            // The page must hold exactly what the file does, so the line can be applied to it as the first save's id is.
            guard let taken = await page.take(session: saved.session), open?.session == saved.session,
                same(taken.text, saved.text)
            else {
                notice = Notice(
                    kind: .warning, title: title,
                    message: use == .pin
                        ? "Typing went on while the note was being saved. Pin it again."
                        : "Typing went on while the note was being saved. Choose it again.")
                return false
            }
            reported = max(reported, taken.revision)
            do {
                let note = try store.ensureID(id, baseHash: saved.hash)
                guard note.meta.hasStableId else { return refuseCopy(title) }
                open?.meta = note.meta
                open?.hash = note.hash
                open?.text = note.text
                clean = taken.revision
                await page.saved(
                    session: saved.session, revision: taken.revision, id: id, hash: note.hash,
                    text: same(note.text, taken.text) ? nil : note.text)
                finishID(note)
                return true
            } catch {
                notice =
                    error is LibraryBusy
                    ? Self.busyNotice() : Notice(kind: .error, title: title, message: idFailure(error))
                return false
            }
        }
        // Quick Sticky lets go of the note first, so it is not changed under its typing.
        if let refusal = await claim(id) {
            notice = refusal
            return false
        }
        do {
            // A note that is not open has no text held by the app: the version read now is the base, and the core refuses if the
            // file is anything else when it writes.
            let read = try store.read(id)
            if read.meta.hasStableId { return true }
            let note = try store.ensureID(id, baseHash: read.hash)
            guard note.meta.hasStableId else { return refuseCopy(title) }
            finishID(note)
            return true
        } catch {
            // A sync can take the files between the choice and this write.
            notice =
                error is LibraryBusy
                ? Self.busyNotice() : Notice(kind: .error, title: title, message: idFailure(error))
            return false
        }
    }

    /// The core leaves a note unwritten when its `id:` line is also another note's.
    private func refuseCopy(_ title: String) -> Bool {
        notice = Notice(
            kind: .error, title: title,
            message: "It is a copy of another note and has the same id line, so it was left as it is.")
        return false
    }

    private func finishID(_ note: NoteContent) {
        updateRow(note.meta)
        tasksSaved(note, was: note.meta.id)
        // New Task knew this note by its path while it had no id line.
        if tasksNoteID() == Self.rememberedPath + note.meta.path { rememberTasksNote(note.meta.id) }
    }

    private func idFailure(_ error: any Error) -> String {
        switch error as? VaultError {
        case .Conflict: "The note changed outside the app, so it was left as it is. Try again."
        case .InvalidName(let reason): "The note's front matter cannot take an id: \(reason)."
        default: describe(error)
        }
    }

    /// Searching is of the notes, so the list shows them rather than the deleted ones.
    func hideDeletedIfShowing() { if showingDeleted { Task { await hideDeleted() } } }

    /// Deletes a note from the list: it is opened first (its text saved as for any leaving), then moved to Recently Deleted
    /// with the same Undo message.
    func deleteNote(_ id: String) async {
        if openID != id { await openNote(id) }
        guard openID == id else { return }
        await deleteOpenNote()
    }

    /// Opens a note and puts the caret in its title, which is where a note is renamed.
    func renameNote(_ id: String) async {
        if openID != id { await openNote(id) }
        guard openID == id else { return }
        titleFocus += 1
        await page.focusTitle()
    }

    /// Brings back a deleted note; `thenOpen` also shows it. Only a plain open can be replaced by a later one.
    func restore(_ deletionId: String, thenOpen: Bool) async {
        await act {
            guard !self.refusedWhileHeld() else { return }
            await self.performRestore(deletionId, thenOpen: thenOpen)
        }
    }

    private func performRestore(_ deletionId: String, thenOpen: Bool) async {
        // Only a folder the restore makes again takes its role back: one already there is the person's own now.
        let entry = (try? self.store.listDeleted())?.first { $0.deletionId == deletionId }
        let names = entry.map { NoteFolders(path: $0.path).names } ?? []
        let missing = Set(
            names.indices.map { names[...$0].joined(separator: "/") }
                .filter { self.store.folderState($0) == .no })
        var meta: NoteMeta?
        self.attempt("The note was not restored") { meta = try self.store.restore(deletionId) }
        if meta != nil { self.giveBack(self.places.removedRoles().filter { missing.contains($0.key) }) }
        self.attempt("Your notes could not be listed") {
            try self.reloadDeleted()
            try self.reloadList()
        }
        if let meta { self.tasksChanged(meta.id) }
        self.dropFromUndo(deletionId)
        guard thenOpen, let meta else { return }
        self.showingDeleted = false
        await self.performOpen(meta.id, place: nil)
    }

    /// The Undo drops an entry that has left Recently Deleted; it stays while others of its batch are there.
    private func dropFromUndo(_ deletionId: String) {
        if case .delete(var pending)? = notice?.undo {
            pending.removeAll { $0 == deletionId }
            notice?.undo = pending.isEmpty ? nil : .delete(deletionIds: pending)
        }
        if case .folderDelete(var removal)? = notice?.undo {
            removal.deletionIds.removeAll { $0 == deletionId }
            notice?.undo = .folderDelete(removal)
        }
    }

    func undoDelete() async {
        guard case .delete(let ids)? = notice?.undo, !ids.isEmpty else { return }
        // Cleared first, so a second click restores nothing more while these run.
        notice = nil
        await act {
            guard !self.refusedWhileHeld(keeping: .delete(deletionIds: ids)) else { return }
            for (index, id) in ids.enumerated() {
                await self.performRestore(id, thenOpen: index == ids.count - 1)
            }
        }
    }

    /// Removes a deleted note for good. The caller asks the user first.
    func purge(_ deletionId: String) async {
        await act {
            guard !self.refusedWhileHeld() else { return }
            self.attempt("The note was not permanently deleted") {
                try self.store.purge(deletionId)
                self.dropFromUndo(deletionId)
            }
            self.attempt("Recently Deleted could not be listed") { try self.reloadDeleted() }
        }
    }

    func showDeleted() async {
        await enqueue {
            guard await self.leave() else { return }
            self.performShowDeleted()
        }
    }

    private func performShowDeleted() {
        showingTasks = false
        showingDeleted = true
        attempt("Recently Deleted could not be listed") { try reloadDeleted() }
    }

    /// Shows one binder, the loose notes, or the whole library.
    func showScope(_ next: Scope) async {
        await enqueue { self.performShow(next) }
    }

    func retryList() async {
        await enqueue {
            self.attempt("Your notes could not be listed") { try self.reloadList() }
        }
    }

    func setIncludesNested(_ include: Bool) async {
        await enqueue {
            self.includesNested = include
            self.attempt("Your notes could not be listed") { try self.reloadList() }
        }
    }

    func hideDeleted() async {
        await enqueue {
            self.showingDeleted = false
            self.attempt("Your notes could not be listed") { try self.reloadList() }
        }
    }

    // MARK: Books and filing

    /// Makes a book inside `binder` ("" for the root) and shows it. Its path, or nil when nothing was made.
    @discardableResult func createBook(
        named name: String, under binder: String = "", appearance: BookAppearance = BookAppearance()
    ) async -> String? {
        guard let made = await create(.book, named: name, under: binder) else { return nil }
        if appearance != BookAppearance() { await setAppearance(appearance, book: made) }
        return made
    }

    /// Keeps a book's symbol and color. False when the library file could not take them.
    /// With `was`, the look the person started from, only what they changed is written.
    @discardableResult func setAppearance(
        _ look: BookAppearance, was: BookAppearance? = nil, book path: String
    ) async -> Bool {
        var saved = false
        await act { saved = self.performSetAppearance(look, was: was, book: path) }
        return saved
    }

    private func performSetAppearance(_ look: BookAppearance, was: BookAppearance?, book path: String) -> Bool
    {
        writeDetails("The notebook’s symbol and color were not saved") {
            try LibraryDetails.text($0, setting: look, was: was, book: path)
        }
    }

    /// Makes a note a sticky, or a sticky a note again. Only the library file changes.
    func setSticky(_ id: String, _ sticky: Bool) async {
        await act {
            guard self.performSetSticky(id, sticky) else { return }
            self.attempt("Your notes could not be listed") { try self.reloadList() }
            let title = sticky ? "Made a sticky" : "Converted to a note"
            let hidden = !self.typeFilter.includes(sticky: sticky)
            self.notice = Notice(
                kind: .info, title: title,
                message: hidden ? "It is hidden by \(self.typeFilter.rawValue)." : "",
                undo: .sticky(id: id, was: !sticky))
        }
    }

    @discardableResult private func performSetSticky(_ id: String, _ sticky: Bool) -> Bool {
        writeDetails(sticky ? "The note was not made a sticky" : "The sticky was not converted") {
            try LibraryDetails.text($0, sticky: sticky, note: id)
        }
    }

    /// For Quick Sticky's own note. Not queued, because a hand-over runs inside the queue; it shows no message and
    /// offers no Undo in the main window.
    func markQuickSticky(_ id: String, tint: String?) -> Bool {
        // Tried again with Quick Sticky's next save.
        guard !store.gate.isHeld else { return false }
        guard performSetSticky(id, true) else { return false }
        guard let tint else { return true }
        return writeDetails("The sticky’s color was not saved") {
            try LibraryDetails.text($0, tint: tint, note: id)
        }
    }

    /// Nil is Use Inherited.
    func setTint(_ tint: String?, of id: String) async {
        await act {
            let saved = self.writeDetails("The sticky’s color was not saved") {
                try LibraryDetails.text($0, tint: tint, note: id)
            }
            guard saved, let shown = self.colorFilter else { return }
            self.attempt("Your notes could not be listed") { try self.reloadList() }
            // Why the row left, with the way back in the filter button above the list.
            if self.details.stickies[id]?.hex != shown.hex {
                self.notice = Notice(
                    kind: .info, title: "Sticky color changed", message: "It is hidden by \(shown.name).")
            }
        }
    }

    func setTypeFilter(_ filter: TypeFilter) async {
        await enqueue {
            self.typeFilter = filter
            if filter != .stickies { self.colorFilter = nil }
            self.attempt("Your notes could not be listed") { try self.reloadList() }
        }
    }

    /// View Options › Color, in Stickies Only.
    func setColorFilter(_ paper: Sticky.Paper?) async {
        await enqueue {
            self.colorFilter = self.typeFilter == .stickies ? paper : nil
            self.attempt("Your notes could not be listed") { try self.reloadList() }
        }
    }

    /// Reads book and sticky details apart from the lists, which do not depend on them. A file that cannot be read
    /// keeps the last good details and is said once; `writeDetails` refuses to change it.
    private func readDetails() {
        do {
            details = try LibraryDetails(reading: store.readLibrary().text)
            detailsUnreadable = false
            refreshPapers()
        } catch {
            if !detailsUnreadable {
                notice = Notice(
                    kind: .warning, title: "Notebook and sticky details can’t be read",
                    message:
                        "The library file is damaged, unreadable or from a newer version. It is left unchanged."
                )
            }
            detailsUnreadable = true
        }
    }

    /// One change to the library file. False when the file could not take it.
    @discardableResult private func writeDetails(_ failed: String, _ change: (String) throws -> String)
        -> Bool
    {
        do {
            // Changed meanwhile: the one change is applied again to what the file holds now.
            for _ in 0..<2 {
                let file = try store.readLibrary()
                let next = try change(file.text)
                if next == file.text {
                    details = LibraryDetails(text: file.text)
                    refreshPapers()
                    refreshStickyLines()
                    return true
                }
                if case .saved(let current) = try store.saveLibrary(next, baseHash: file.hash) {
                    details = LibraryDetails(text: current.text)
                    refreshPapers()
                    refreshStickyLines()
                    return true
                }
            }
            notice = Notice(kind: .error, title: failed, message: "The library file kept changing.")
        } catch is LibraryDetails.Unwritable {
            notice = Notice(
                kind: .error, title: failed,
                message: "The library file is damaged or from a newer version, so it was left unchanged.")
        } catch {
            notice = Notice(kind: .error, title: failed, message: describe(error))
        }
        return false
    }

    /// Every note in a binder or book, including those in folders inside it.
    func noteCount(in path: String) -> Int {
        (try? store.search(""))?.count { $0.meta.path.hasPrefix(path + "/") } ?? 0
    }

    /// Makes an empty binder and shows it.
    @discardableResult func createBinder(named name: String, under binder: String = "") async -> String? {
        await create(.binder, named: name, under: binder)
    }

    private func create(_ role: LibraryRoles.Role, named name: String, under binder: String) async -> String?
    {
        var made: String?
        await act { made = await self.performCreate(role, named: name, under: binder) }
        return made
    }

    private func performCreate(_ role: LibraryRoles.Role, named name: String, under binder: String) async
        -> String?
    {
        guard !refusedWhileHeld() else { return nil }
        let kind = role == .book ? "notebook" : "section"
        let failed = "The \(kind) was not created"
        guard let folder = LibraryRoles.folderName(name) else {
            notice = Notice(
                kind: .error, title: "That name can't be used",
                message: "Use a name with no slash, and not one starting with a dot.")
            return nil
        }
        let parent = binder.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let path = parent.isEmpty ? folder : parent + "/" + folder
        // A kept record is finished first. If it cannot be, nothing is made at the folder it is about to relabel (or
        // inside it), and nothing at all while the record cannot be read: a new place there would be taken over.
        if !(await finishPendingMove()) {
            let kept = (try? store.readPendingMove()).flatMap { $0 }.flatMap(PendingMove.init(text:))
            if kept == nil || FolderPaths.isInside(path, kept!.from) || FolderPaths.isInside(path, kept!.to) {
                notice = Notice(
                    kind: .error, title: failed,
                    message:
                        "An earlier folder move is not finished, so nothing could be made there. Finish or forget it first."
                )
                return nil
            }
        }
        // The file may have changed since launch: this change is applied to what it holds now,
        // and a file that cannot be read whole is left alone.
        func current() -> LibraryRoles? {
            do {
                return try LibraryRoles.whole(text: store.readRoles())
            } catch {
                notice = Notice(
                    kind: .error, title: failed,
                    message:
                        "The list of sections and notebooks (\(AppConfig.rolesFile)) could not be read completely, "
                        + "so it was left unchanged.")
                return nil
            }
        }
        // A folder that is already there is never given a new role by making something with its name.
        func isTaken(_ next: LibraryRoles) -> Bool {
            guard
                let taken = (binders + next.paths).first(where: {
                    $0.caseInsensitiveCompare(path) == .orderedSame
                })
            else { return false }
            roles = next
            attempt("Your notes could not be listed") { try reloadList() }
            let what = next.isBook(taken) ? "notebook" : "section"
            notice = Notice(
                kind: .info, title: "There is already a \(what) called “\(folder)” here", message: "")
            return true
        }
        guard let first = current(), !isTaken(first) else { return nil }
        // Before anything is written: the place being left records how far into its note the reader was.
        guard await leave() else { return nil }
        // Leaving took time and the file belongs to the person too: the change is applied to what it holds now.
        guard var next = current(), !isTaken(next) else { return nil }
        // A book needs a binder above it; only an explicit role makes one.
        if !parent.isEmpty, next[parent] == nil { next.set(parent, .binder) }
        next.set(path, role)
        do {
            try store.saveRoles(next.text())
        } catch {
            notice = Notice(kind: .error, title: failed, message: describe(error))
            return nil
        }
        roles = next
        // The new place is a step like any jump, so Back returns to where the person was.
        let from = visit()
        query = ""
        performShow(role == .book ? .book(path) : .binder(path))
        backVisits.append(from)
        forwardVisits = []
        return path
    }

    /// Where a binder or book can be made: the root and every binder.
    var containerDestinations: [String] {
        [""] + Set(binders).union(roles.folders).filter { !$0.isEmpty && !roles.isBook($0) }.sorted()
    }

    /// One place a note can be filed: Loose Notes (the root) or a folder.
    struct MoveDestination: Identifiable, Equatable {
        let path: String
        let role: LibraryRoles.Role?
        /// The note is filed here already, so the menu cannot choose it.
        let isCurrent: Bool
        var id: String { path }
        /// The full path, so two books with one name can be told apart.
        var title: String {
            path.isEmpty ? "Loose Notes" : path.split(separator: "/").joined(separator: " › ")
        }
    }

    /// Where this note can go, its current place included (the menu disables that one).
    func moveDestinations(for id: String) -> [MoveDestination] {
        let current = meta(id).map { NoteFolders(path: $0.path).names.joined(separator: "/") }
        var paths = Set(binders)
        paths.insert("")
        if let current { paths.insert(current) }
        return paths.sorted().map { MoveDestination(path: $0, role: roles[$0], isCurrent: $0 == current) }
    }

    private func meta(_ id: String) -> NoteMeta? {
        if openID == id { return open?.meta }
        return notes.first { $0.meta.id == id }?.meta
    }

    /// A drop from the list. Only one note is ever filed this way: more are refused whole, never a part of them.
    func drop(_ decision: NoteDrop, on destination: String) async {
        switch decision {
        case .move(let id): await moveNote(id, to: destination)
        case .several(let count):
            notice = Notice(
                kind: .warning, title: "Move one note at a time",
                message: "\(count) notes were dragged. Nothing was moved.")
        case .foreign: return
        }
    }

    /// Files one note elsewhere. The open note stays open with the same session and reading place;
    /// a name already taken at the destination is never replaced, and a failed move changes nothing.
    func moveNote(_ id: String, to destination: String) async {
        await act { await self.performMove(id, to: destination) }
    }

    /// Where the last move put its note, so Undo never moves a note that has since gone elsewhere.
    @ObservationIgnored private var lastMove: (id: String, destination: String)?

    /// `undoing` is set when this move takes an earlier one back; its offer stays if this one does not happen.
    private func performMove(_ id: String, to destination: String, undoing: Notice.Undo? = nil) async {
        guard !refusedWhileHeld(keeping: undoing) else { return }
        let wasOpen = openID == id
        // A warning from the save before the move (such as the looks not being written) is not replaced by success.
        var earlier: Notice?
        if wasOpen {
            let before = notice
            let outcome = await performSave()
            // After a conflict the typed text is in a copy, which is now the open note: the original stays put.
            guard outcome == .clean || outcome == .saved, openID == id else {
                if outcome == .conflict, let told = notice {
                    notice = Notice(
                        kind: told.kind, title: told.title, message: told.message + " Nothing was moved.")
                }
                notice?.undo = undoing
                return
            }
            if let told = notice, told != before, told.kind != .info { earlier = told }
        }
        // The source comes from the library, never from the list: the list may not hold this note (another place
        // or a search), and a guess would send Undo to the wrong folder.
        let from: String
        do {
            from = NoteFolders(path: try store.read(id).meta.path).names.joined(separator: "/")
        } catch {
            notice = Notice(
                kind: .error, title: "The note was not moved", message: describe(error), undo: undoing)
            return
        }
        if undoing != nil, lastMove?.id != id || lastMove?.destination != from {
            notice = Notice(
                kind: .warning, title: "The move was not undone",
                message: "The note has been moved since, so it was left where it is.")
            return
        }
        guard from != destination else { return }
        let moved: NoteMeta
        do {
            moved = try store.move(id, to: destination)
        } catch {
            notice = Notice(
                kind: .error, title: "The note was not moved", message: describe(error), undo: undoing)
            return
        }
        lastMove = (id, destination)
        tasksChanged(id)
        if wasOpen, open?.meta.id == id { open?.meta = moved }
        updateRow(moved)
        let place =
            destination.isEmpty ? "Loose Notes" : destination.split(separator: "/").joined(separator: " › ")
        let done = "Moved “\(moved.title)” to \(place)"
        let undo = Notice.Undo.move(id: id, to: from)
        do {
            try reloadList()
        } catch {
            notice = Notice(
                kind: .error, title: done,
                message: "The list could not be refreshed. " + describe(error)
                    + (earlier.map { " \($0.title). \($0.message)" } ?? ""),
                undo: undo)
            return
        }
        if let earlier {
            notice = Notice(
                kind: earlier.kind, title: earlier.title, message: earlier.message + " " + done + ".",
                undo: undo)
        } else {
            notice = Notice(kind: .info, title: done, message: "", undo: undo)
        }
    }

    // MARK: Moving and renaming binders and books

    /// A folder move whose labels (roles, book entries, order) are still to be written.
    private(set) var unfinishedMove: PendingMove?
    /// A record is there that could not be read or decided, which blocks new moves the same way.
    private(set) var moveRecordUnreadable = false

    /// Moves a binder or book, with everything in it, under `parent` as `name` ("" is the library); a rename keeps the
    /// parent. True when the folder moved. Every editor holding a note inside is saved first, or nothing moves.
    @discardableResult func moveContainer(_ path: String, toParent parent: String, as name: String) async
        -> Bool
    {
        var moved = false
        await act { moved = await self.performMoveContainer(path, toParent: parent, as: name) }
        return moved
    }

    /// Nil when the library could not be listed: a folder is never moved on a guess about what is inside it.
    private func notesInside(_ folder: String) -> [NoteMeta]? {
        guard let listed = try? store.search("") else { return nil }
        return listed.map(\.meta).filter {
            FolderPaths.isInside(NoteFolders(path: $0.path).names.joined(separator: "/"), folder)
        }
    }

    /// A name is taken whatever its capitals, as when something is created.
    private static func isInsideIgnoringCase(_ path: String, _ folder: String) -> Bool {
        path.caseInsensitiveCompare(folder) == .orderedSame
            || path.lowercased().hasPrefix(folder.lowercased() + "/")
    }

    private func performMoveContainer(_ path: String, toParent parent: String, as name: String) async -> Bool
    {
        guard !refusedWhileHeld() else { return false }
        defer { refreshMoveRecord() }
        // The core compares names by bytes, so the folders are named as the disk spells them ("Café" can be written two
        // ways; Swift treats them as equal, the core does not).
        let failed = "The folder was not moved"
        guard let path = store.diskSpelling(path), let parent = store.diskSpelling(parent) else {
            notice = Notice(
                kind: .error, title: failed,
                message:
                    "Two folders have names that differ only in accents or capitals, so it is not clear which is meant. Nothing was moved."
            )
            return false
        }
        if let reason = store.syncHold(path, isFolder: true, deletion: false) {
            notice = Notice(kind: .warning, title: failed, message: reason)
            return false
        }
        guard let folder = LibraryRoles.folderName(name) else {
            notice = Notice(
                kind: .error, title: "That name can't be used",
                message: "Use a name with no slash, and not one starting with a dot.")
            return false
        }
        let to = FolderPaths.join(parent, folder)
        if to == path { return true }
        if FolderPaths.isInside(parent, path) {
            notice = Notice(
                kind: .error, title: failed, message: "A section or notebook cannot go inside itself.")
            return false
        }
        guard await finishPendingMove() else { return false }
        // What exists is read from the library, not from the sidebar, which may be a moment behind.
        let stored: LibraryRoles
        do { stored = try LibraryRoles.whole(text: store.readRoles()) } catch {
            notice = Notice(
                kind: .error, title: failed,
                message: "The library’s own files could not be read completely, so nothing was moved.")
            return false
        }
        let holdsRole = { (folder: String) in stored.paths.contains(folder) }
        // An empty binder or book can be only a stored role, with no folder yet: that is a place like any other.
        let caseOnly = to.caseInsensitiveCompare(path) == .orderedSame
        switch store.folderState(to) {
        case .unknown:
            notice = Notice(
                kind: .error, title: failed,
                message: "The destination could not be checked, so nothing was moved.")
            return false
        case .yes:
            // Names are listed exactly, so for a change of capitals only this is a second, separate folder.
            notice = Notice(
                kind: .error, title: failed, message: "There is already a folder with that name there.")
            return false
        case .no
        where caseOnly
            ? stored.paths.contains(where: { FolderPaths.isInside($0, to) && !FolderPaths.isInside($0, path) }
            )
            : stored.paths.contains(where: { Self.isInsideIgnoringCase($0, to) }):
            // A stored role other than the folder's own already sits at the new name.
            notice = Notice(
                kind: .error, title: failed, message: "There is already a folder with that name there.")
            return false
        case .no: break
        }
        do {
            for folder in [path, parent] where !folder.isEmpty {
                switch store.folderState(folder) {
                case .yes: continue
                case .unknown:
                    notice = Notice(
                        kind: .error, title: failed,
                        message: "The folder could not be checked, so nothing was moved.")
                    return false
                case .no:
                    guard holdsRole(folder) else {
                        notice = Notice(
                            kind: .error, title: failed, message: "The folder is no longer there.")
                        return false
                    }
                    try store.ensureFolder(folder)
                }
            }
        } catch {
            notice = Notice(kind: .error, title: failed, message: describe(error))
            return false
        }
        // Both label files must be writable before anything moves: a half-finished move is the thing to avoid.
        do {
            _ = try LibraryRoles.whole(text: store.readRoles())
            _ = try LibraryDetails.text(try store.readLibrary().text, folderFrom: path, to: to)
        } catch {
            notice = Notice(
                kind: .error, title: failed,
                message: "The library’s own files could not be read completely, so nothing was moved.")
            return false
        }
        // The open note is saved first, then Quick Sticky lets go of every note inside, or the move is refused. After
        // the last wait below nothing suspends until the folder has moved, so no editor can take a note in between.
        guard await leave() else { return false }
        guard let inside = notesInside(path) else {
            notice = Notice(
                kind: .error, title: failed, message: "The library could not be listed, so nothing was moved."
            )
            return false
        }
        for note in inside {
            if let refusal = await claim(note.id) {
                notice = Notice(kind: .error, title: failed, message: refusal.title + ". " + refusal.message)
                return false
            }
        }
        guard respellLabels(of: path, failed: failed) else { return false }
        // The destination is known to be free: labels left there belong to nothing and go before the folder arrives, so
        // a crash after the move cannot bring them back onto it. Nothing is written if the file cannot be read whole.
        guard writeDetails(failed, { try LibraryDetails.text($0, clearingBelow: to) }) else { return false }
        let record = PendingMove(from: path, to: to)
        do {
            try store.savePendingMove(record.text())
        } catch {
            notice = Notice(kind: .error, title: failed, message: describe(error))
            return false
        }
        do {
            _ = try store.moveFolder(path, toParent: parent, name: folder)
        } catch {
            var message = describe(error)
            do { try store.savePendingMove(nil) } catch {
                // Left as it is: the next launch sees the folder still at its old place and drops it.
                unfinishedMove = record
                message += " Its record could not be removed and will be dropped next time."
            }
            notice = Notice(kind: .error, title: failed, message: message)
            return false
        }
        followFolder(from: path, to: to)
        let labels = writeFolderLabels(record)
        if let id = openID, let meta = notesInside(to)?.first(where: { $0.id == id }) { open?.meta = meta }
        tasksMayHaveChanged?()
        let place = to.split(separator: "/").joined(separator: " › ")
        let undo = Notice.Undo.folder(
            path: to, toParent: FolderPaths.parent(path), name: FolderPaths.name(path))
        attempt("Your notes could not be listed") {
            try self.reloadList()
            if self.showingTasks { try self.reloadTasks() }
        }
        if labels {
            notice = Notice(
                kind: .info, title: "Moved “\(FolderPaths.name(path))” to \(place)", message: "", undo: undo)
        } else {
            notice = Notice(
                kind: .warning, title: "Moved “\(FolderPaths.name(path))”, but its labels were not updated",
                message:
                    "It will be finished the next time Commonplace starts, or when you move something again.",
                undo: nil)
        }
        return true
    }

    /// Applies a change to the roles file as it is now. The file belongs to the person too: it is read again just
    /// before writing, and the change is made again on what it holds if it moved on meanwhile.
    private func changeRoles(_ change: (LibraryRoles) -> LibraryRoles) throws -> LibraryRoles {
        for _ in 0..<3 {
            let before = try store.readRoles()
            let current = try LibraryRoles.whole(text: before)
            let next = change(current)
            if next == current {
                roles = next
                return next
            }
            guard try store.readRoles() == before else { continue }
            try store.saveRoles(next.text())
            roles = next
            return next
        }
        throw LibraryRoles.Incomplete()
    }

    /// Brings labels kept under another spelling of the folder's name (capitals or accents) to the disk's, as a step of
    /// its own before anything moves. Only when no separate folder with that spelling is on the disk: otherwise they
    /// are that folder's and stay untouched. A spelling that cannot be checked refuses, with nothing written.
    private func respellLabels(of path: String, failed: String) -> Bool {
        do {
            var spellings = try LibraryRoles.whole(text: store.readRoles()).spellings(ofFolder: path)
            spellings.formUnion(try LibraryDetails.spellings(ofFolder: path, in: store.readLibrary().text))
            var mine: [String] = []
            for spelling in spellings.sorted() {
                switch store.folderState(spelling) {
                case .no: mine.append(spelling)
                case .yes: continue
                case .unknown:
                    notice = Notice(
                        kind: .error, title: failed,
                        message: "The folder’s labels could not be matched to its name, so nothing was moved."
                    )
                    return false
                }
            }
            for spelling in mine {
                _ = try changeRoles { $0.respelling(spelling, as: path) }
                guard writeDetails(failed, { try LibraryDetails.text($0, respelling: spelling, as: path) })
                else { return false }
                followFolder(from: spelling, to: path)
            }
            return true
        } catch {
            notice = Notice(
                kind: .error, title: failed,
                message: "The library’s own files could not be read completely, so nothing was moved.")
            return false
        }
    }

    /// Writes what follows a moved folder into the roles and the library file, then drops the record. Safe to repeat.
    private func writeFolderLabels(_ move: PendingMove) -> Bool {
        do {
            // The file belongs to the person too: it is read again just before writing, and the change is made
            // again on what it holds now if it moved on meanwhile.
            _ = try changeRoles { $0.following(from: move.from, to: move.to) }
        } catch {
            unfinishedMove = move
            return false
        }
        guard
            writeDetails(
                "The library’s labels were not updated",
                { try LibraryDetails.text($0, folderFrom: move.from, to: move.to) })
        else {
            unfinishedMove = move
            return false
        }
        do { try store.savePendingMove(nil) } catch {
            unfinishedMove = move
            notice = Notice(
                kind: .warning, title: "A folder move is not marked finished", message: describe(error))
            return false
        }
        unfinishedMove = nil
        return true
    }

    /// Finishes or drops a move left by an earlier run, deciding only from what is on disk: the folder is at the new
    /// place and not the old one (finish), the reverse (nothing happened), or neither (left alone and told).
    /// False when something is still unfinished, which stops further moves.
    @discardableResult func finishPendingMove() async -> Bool {
        defer { refreshMoveRecord() }
        let text: String?
        do { text = try store.readPendingMove() } catch {
            notice = Notice(
                kind: .error, title: "An earlier folder move could not be checked", message: describe(error))
            return false
        }
        guard let text else { return true }
        guard let move = PendingMove(text: text), LibraryRoles.isPlainFolder(move.from),
            LibraryRoles.isPlainFolder(move.to)
        else {
            notice = Notice(
                kind: .error, title: "An earlier folder move could not be checked",
                message: "Its record could not be read, so nothing was changed.")
            moveRecordUnreadable = true
            return false
        }
        switch move.verdict(from: store.folderState(move.from), to: store.folderState(move.to)) {
        case .drop:
            do { try store.savePendingMove(nil) } catch {
                notice = Notice(
                    kind: .error, title: "An earlier folder move could not be cleared",
                    message: describe(error))
                return false
            }
            return true
        case .unknown:
            unfinishedMove = move
            notice = Notice(
                kind: .warning, title: "An earlier folder move could not be checked",
                message:
                    "The folders could not be listed, so nothing was changed. It is checked again next time.")
            return false
        case .unclear:
            unfinishedMove = move
            notice = Notice(
                kind: .warning, title: "An earlier folder move was not finished",
                message: "“\(move.from)” and “\(move.to)” both exist or neither does, so nothing was changed."
            )
            return false
        case .finish:
            let done = writeFolderLabels(move)
            attempt("Your notes could not be listed") { try reloadList() }
            return done
        }
    }

    /// True while a record is kept that blocks new moves, read from where it is kept.
    private(set) var moveRecordKept = false
    var hasUnfinishedMove: Bool { moveRecordKept }

    private func refreshMoveRecord() {
        do {
            moveRecordKept = try store.readPendingMove() != nil
        } catch {
            // Not knowing is not "nothing there".
            moveRecordKept = true
        }
    }

    /// One way out of an unfinished or unreadable record: forgetting it, on the person's explicit choice. Nothing else
    /// changes, so a folder that moved without its labels stays listed under its old name until it is set again.
    func forgetUnfinishedMove() async {
        await act {
            defer { self.refreshMoveRecord() }
            do {
                try self.store.savePendingMove(nil)
                self.unfinishedMove = nil
                self.moveRecordUnreadable = false
                self.notice = Notice(
                    kind: .info, title: "The unfinished folder move was forgotten",
                    message:
                        "Folders and labels were left as they are. A folder that had moved can show under its old name."
                )
            } catch {
                self.notice = Notice(
                    kind: .error, title: "The record could not be removed", message: self.describe(error))
            }
        }
    }

    /// The other way out: writes the labels of a move whose folder is at its new place. Both folders being there is
    /// allowed, on the person's explicit choice.
    func finishUnfinishedMove(replacingLabelsAtOldPlace: Bool = false) async {
        await act {
            guard !self.refusedWhileHeld() else { return }
            defer { self.refreshMoveRecord() }
            guard let text = (try? self.store.readPendingMove()) ?? nil, let move = PendingMove(text: text),
                LibraryRoles.isPlainFolder(move.from), LibraryRoles.isPlainFolder(move.to)
            else {
                self.notice = Notice(
                    kind: .error, title: "The record could not be read", message: "Nothing was changed.")
                return
            }
            // Labels go only to a place that is there: for a folder that never moved, or one that cannot be listed,
            // the record is kept and nothing is changed.
            switch self.store.folderState(move.to) {
            case .yes: break
            case .no:
                self.notice = Notice(
                    kind: .error, title: "The folder move was not finished",
                    message: "“\(move.to)” is not there, so no labels were moved. The record was kept.")
                return
            case .unknown:
                self.notice = Notice(
                    kind: .error, title: "The folder move was not finished",
                    message: "“\(move.to)” could not be checked, so nothing was changed. The record was kept."
                )
                return
            }
            // With the old folder still there, finishing takes its labels away and puts them on the new one: only on the
            // person's say-so, asked with both names (see `unfinishedMoveWithBothFolders`).
            if !replacingLabelsAtOldPlace {
                switch self.store.folderState(move.from) {
                case .no: break
                case .yes:
                    self.notice = Notice(
                        kind: .error, title: "The folder move was not finished",
                        message:
                            "“\(move.from)” is still there too, so nothing was changed. The record was kept.")
                    return
                case .unknown:
                    self.notice = Notice(
                        kind: .error, title: "The folder move was not finished",
                        message:
                            "“\(move.from)” could not be checked, so nothing was changed. The record was kept."
                    )
                    return
                }
            }
            if self.writeFolderLabels(move) {
                self.attempt("Your notes could not be listed") { try self.reloadList() }
                self.notice = Notice(kind: .info, title: "The folder move was finished", message: "")
            }
        }
    }

    /// The kept record when both of its folders are there, for the question put before finishing: the labels of the
    /// old folder would move to the new one and replace the labels already there.
    func unfinishedMoveWithBothFolders() -> PendingMove? {
        guard let text = (try? store.readPendingMove()) ?? nil, let move = PendingMove(text: text),
            LibraryRoles.isPlainFolder(move.from), LibraryRoles.isPlainFolder(move.to),
            store.folderState(move.from) == .yes, store.folderState(move.to) == .yes
        else { return nil }
        return move
    }

    /// The place being browsed, and the places Back and Forward return to, follow a moved folder.
    private func followFolder(from: String, to: String) {
        func follow(_ place: Scope) -> Scope {
            switch place {
            case .binder(let path): .binder(FolderPaths.following(path, from: from, to: to) ?? path)
            case .book(let path): .book(FolderPaths.following(path, from: from, to: to) ?? path)
            case .all, .loose: place
            }
        }
        scope = follow(scope)
        backVisits = backVisits.map {
            var visit = $0
            visit.scope = follow(visit.scope)
            return visit
        }
        forwardVisits = forwardVisits.map {
            var visit = $0
            visit.scope = follow(visit.scope)
            return visit
        }
    }

    /// Undoes the move or delete the current message offers.
    func undoLast() async {
        switch notice?.undo {
        case .delete: await undoDelete()
        case .sticky(let id, let was):
            notice = nil
            await act {
                guard !self.refusedWhileHeld(keeping: .sticky(id: id, was: was)) else { return }
                if self.performSetSticky(id, was) {
                    self.attempt("Your notes could not be listed") { try self.reloadList() }
                }
            }
        case .taskTitle(let note, let line, let before, let after):
            notice = nil
            await undoRename(note, line: line, before: before, after: after)
        case .taskDelete(let note, let removal):
            notice = nil
            await undoTaskDelete(note, removal)
        case .task(let note, let before, let after):
            notice = nil
            await undoTask(note, before: before, after: after)
        case .folder(let path, let parent, let name):
            notice = nil
            await act {
                guard !self.refusedWhileHeld(keeping: .folder(path: path, toParent: parent, name: name))
                else { return }
                _ = await self.performMoveContainer(path, toParent: parent, as: name)
            }
        case .folderDelete(let removal):
            notice = nil
            await undoFolderDelete(removal)
        case .move(let id, let to):
            let offer = notice?.undo
            // Cleared first, so a second click does nothing more while this runs.
            notice = nil
            await act { await self.performMove(id, to: to, undoing: offer) }
        case nil: return
        }
    }

    // MARK: Search and refresh

    /// Shows the notes holding every word of `text`; an empty text shows all of them.
    func search(_ text: String) {
        query = text
        if text.isEmpty { searchesEverywhere = false }
        searching?.cancel()
        searching = Task { [sleep] in
            if !text.isEmpty { try? await sleep(AppConfig.searchPause) }
            guard !Task.isCancelled else { return }
            await enqueue { await self.searchAgain() }
        }
    }

    /// Switches a search between the place on screen and every note, keeping the words.
    func searchEverywhere(_ everywhere: Bool) async {
        await enqueue {
            self.searchesEverywhere = everywhere
            await self.searchAgain()
        }
    }

    /// Picks up changes made outside the app.
    func refresh() async {
        await enqueue {
            await self.readAgain("Your notes could not be refreshed")
            // The page is asked first: typing it has not told us of yet is saved (as a copy if the file changed),
            // and nothing is loaded over it.
            guard self.open != nil, await self.performSave() == .clean else { return }
            await self.reloadOpenNote()
        }
    }

    private func searchAgain() async {
        do { try await reloadListAway() } catch {
            notice = Notice(kind: .error, title: "Search failed", message: describe(error))
        }
    }

    /// Reads the library again after changes from elsewhere: details, lists and reminders.
    private func readAgain(_ failureTitle: String) async {
        // Even if the list below is dropped or fails, tasks and reminders must not come from the old listing.
        libraryChanged()
        readDetails()
        do {
            try await reloadListAway()
            if showingDeleted { try reloadDeleted() }
            if showingTasks { try await reloadTasksAway() }
        } catch {
            notice = Notice(kind: .error, title: failureTitle, message: describe(error))
        }
        tasksMayHaveChanged?()
    }

    /// Loads the open note again if its file changed, and closes it if it is gone. Only with nothing unsaved.
    private func reloadOpenNote() async {
        guard let current = open else { return }
        do {
            let latest = try self.store.read(current.meta.id)
            if latest.hash != current.hash {
                _ = await self.show(latest, place: self.places.load()?.place, replacing: true)
            } else if latest.meta.path != current.meta.path {
                // Moved or renamed outside the app: the window's path follows.
                self.open?.meta = latest.meta
                if latest.meta.title != current.meta.title {
                    await self.page.adopt(
                        session: current.session, id: latest.meta.id, title: latest.meta.title,
                        hash: latest.hash)
                }
            } else if latest.meta.title != current.meta.title {
                self.open?.meta = latest.meta
                await self.page.adopt(
                    session: current.session, id: latest.meta.id, title: latest.meta.title,
                    hash: latest.hash)
            } else if latest.meta.modifiedMs != current.meta.modifiedMs {
                // Only the date: a sync brought the one the note was last edited on.
                self.open?.meta = latest.meta
            }
        } catch VaultError.NotFound {
            await self.closeGone(current)
        } catch {
            self.notice = Notice(
                kind: .error, title: "The open note could not be read", message: self.describe(error))
        }
    }

    /// The open note's file is gone. The page is closed only if it holds nothing newer than was saved: otherwise that
    /// is saved first (the core makes a separate note of it) and nothing typed since the last take is dropped.
    private func closeGone(_ gone: Open) async {
        var current = gone
        for _ in 0..<AppConfig.leaveAttempts {
            let leaving = Leaving(session: current.session, revision: clean, title: current.meta.title)
            switch await page.close(session: current.session, leaving: leaving) {
            case .ready:
                reset()
                dropStuckLooks()
                if let id = removedBySync[gone.meta.path] {
                    notice = Notice(
                        kind: .warning, title: "Sync", message: SyncMessages.removedElsewhere,
                        action: .restoreRemoved(id))
                } else {
                    notice = Notice(
                        kind: .warning, title: "The open note is gone",
                        message: "“\(gone.meta.title)” was moved or deleted outside the app.")
                }
                return
            case .behind:
                guard await performSave().isSafe, let now = open else { return }
                current = now
            case .silent:
                await pageNotAnswering()
                return
            }
        }
    }

    // MARK: Helpers

    /// While the pointer is over a message it stays; the time starts again when the pointer leaves.
    func holdNotice(_ hold: Bool) { messages.hold(hold) }

    /// The open note's path inside the library (for Show in Finder).
    var openPath: String? { open?.meta.path }

    /// Notes holding the words, for the command palette. The list on screen does not change.
    func findNotes(_ text: String) -> [NoteHit] { (try? store.search(text)) ?? [] }

    // Byte for byte: `==` calls differently encoded accents equal.
    private func same(_ a: String, _ b: String) -> Bool {
        a.utf8.elementsEqual(b.utf8)
    }

    private func reloadList() throws {
        listFailed = true
        let listed = try store.search(query)
        show(listed: listed)
    }

    /// `reloadList`, reading away from the main thread. A result that a newer search, list or write has overtaken is
    /// dropped, so an older list never replaces a newer one.
    private func reloadListAway() async throws {
        for _ in 0..<2 {
            let words = query
            let asked = listVersion
            let listed: [NoteHit]
            do { listed = try await store.searchAway(words) } catch {
                listFailed = true
                throw error
            }
            // Newer words have their own search coming.
            guard words == query else { return }
            if asked == listVersion { return show(listed: listed) }
        }
        // Written to again and again: read here, where nothing can come between.
        try reloadList()
    }

    private func show(listed: [NoteHit]) {
        libraryChanged()
        listFailed = false
        // The sidebar's binders come from the whole library, so a search does not empty them.
        // A book with no notes is shown too, from its stored role.
        if query.isEmpty {
            binders = Array(Set(Self.folders(of: listed)).union(roles.paths)).sorted()
        }
        notes = searchesEverywhere && !query.isEmpty ? listed : listed.filter(inScope)
        notes = notes.filter { typeFilter.includes(sticky: details.stickies[$0.meta.id] != nil) }
        if let colorFilter { notes = notes.filter { details.stickies[$0.meta.id]?.hex == colorFilter.hex } }
        containers = childContainers(of: listed)
        // The pins are only a way of showing the list: a pins file that cannot be read means nothing is pinned and never
        // stops the list or a note from opening.
        // A pin that could not be moved to a note's new id is tried again, quietly: it was told when it failed.
        for id in owedPins where (try? store.pin(id)) != nil {
            owedPins.remove(id)
            if owedPins.isEmpty, notice?.title == Self.pinNotMoved { notice = nil }
        }
        pinned = (try? store.pinned()) ?? []
        refreshStickyLines()
        mentionsChanged()
    }

    // MARK: Sticky paper

    /// The colours of the page's palettes, so a fixed writing palette can colour the stickies that follow it.
    func setPalettes(_ palettes: [String: [UInt32]]) {
        paletteColors = palettes
        refreshPapers()
    }

    private func stickyScheme() -> StickyScheme {
        if looksText == nil { looksText = try? store.readLooks().text }
        return StickyScheme(looks: looksText ?? "", palettes: paletteColors)
    }

    private func inheritedPaper(_ id: String?) -> UInt32? { stickyScheme().paper(note: id) }

    /// The paper of a sticky that may not be listed yet, for Quick Sticky.
    func stickyPaper(tint: String?, note id: String?) -> Sticky {
        Sticky(tint: tint, inherited: inheritedPaper(id))
    }

    private func inheritPapers() {
        let scheme = stickyScheme()
        details.inherit { scheme.paper(note: $0) }
    }

    /// Works the inherited papers out again and tells the open page if its own changed.
    private func refreshPapers() {
        inheritPapers()
        papersChanged()
        guard let current = open else { return }
        let paper = details.stickies[current.meta.id]?.css
        guard paper != current.paper else { return }
        open?.paper = paper
        Task { await self.page.setPaper(session: current.session, paper: paper, strong: false) }
    }

    /// The colors of the book a note is directly in, for the page; nil outside a book, and for a color that gives the page
    /// none (Automatic, an earlier ink, a name this version does not know).
    private func notebookColors(of meta: NoteMeta) -> NotebookColors? {
        let folder = NoteFolders(path: meta.path).names.joined(separator: "/")
        guard !folder.isEmpty, roles.isBook(folder), let colors = details[folder].pageColors else {
            return nil
        }
        return NotebookColors(cover: colors.cover, band: colors.band)
    }

    /// Tells the open page when its note's notebook colors are not the ones it shows: the note moved, the book was moved,
    /// renamed or stopped being one, or its color changed. Nothing is sent when nothing changed, and only to the open session.
    private func refreshNotebook() {
        guard let current = open else { return }
        let notebook = notebookColors(of: current.meta)
        guard notebook != current.notebook else { return }
        open?.notebook = notebook
        Task {
            guard self.open?.session == current.session else { return }
            await self.page.setNotebook(session: current.session, notebook: notebook)
        }
    }

    /// The open sticky's paper, so the window around the page keeps the plain colour.
    var openPaper: String? { open?.paper }

    /// The notebook colors the open page shows, nil outside a notebook.
    var openNotebook: NotebookColors? { open?.notebook }

    /// Reads the text of each listed sticky that is new or has changed, for the lines that name it.
    private func refreshStickyLines() {
        for hit in notes
        where details.stickies[hit.meta.id] != nil && stickyRead[hit.meta.id] != hit.meta.modifiedMs {
            // A note that cannot be read keeps its file name.
            guard let note = try? store.read(hit.meta.id) else { continue }
            stickyLines[hit.meta.id] = StickyLines.of(note.text)
            stickyRead[hit.meta.id] = hit.meta.modifiedMs
        }
    }

    /// Something was written or listed: a read begun before this is out of date, and the task listing with it.
    private func libraryChanged() {
        listVersion += 1
        taskListing = nil
    }

    /// Another program may have changed the library unannounced: the next task read lists it again.
    func listAgainForTasks() { libraryChanged() }

    /// After a save or rename only this note's row changes: its title and place in the list. Its preview is
    /// read again with the whole list, when the app becomes active, the person searches or a note is made.
    private func updateRow(_ meta: NoteMeta) {
        listVersion += 1
        guard let index = notes.firstIndex(where: { $0.meta.id == meta.id }) else { return }
        notes[index] = NoteHit(meta: meta, preview: notes[index].preview)
        notes = notes.enumerated().sorted {
            ($0.element.meta.modifiedMs, $1.offset) > ($1.element.meta.modifiedMs, $0.offset)
        }.map(\.element)
        refreshStickyLines()
        mentionsChanged()
    }

    /// A note was renamed, moved, made or deleted: the open page's mentions follow, and the next list reads again.
    private func mentionsChanged() {
        mentions.listed = nil
        if !mentions.asked.isEmpty { Task { await self.tellMentionTitles() } }
    }

    private func childContainers(of listed: [NoteHit]) -> [ContainerRow] {
        guard query.isEmpty, case .binder(let path) = scope else { return [] }
        let parent = path.split(separator: "/").map(String.init)
        let folders = listed.map { NoteFolders(path: $0.meta.path).names }
        return binders.compactMap { child -> ContainerRow? in
            let parts = child.split(separator: "/").map(String.init)
            guard parts.count == parent.count + 1, parts.starts(with: parent) else { return nil }
            return ContainerRow(
                path: child, name: parts[parent.count], isBook: roles.isBook(child),
                count: folders.filter { $0.starts(with: parts) }.count)
        }
        .sorted { a, b in
            if a.isBook != b.isBook { return !a.isBook }
            let names = details.ordered([a.name, b.name], in: path)
            return names.first == a.name
        }
    }

    // MARK: Order of binders and books

    /// The folders directly inside `parent` ("" is the library), in the order the sidebar shows them.
    func siblings(in parent: String) -> [String] {
        let names = binders.filter { FolderPaths.parent($0) == parent }.map(FolderPaths.name)
        return details.ordered(names, in: parent)
    }

    func canMoveSibling(_ path: String, by step: Int) -> Bool {
        let names = siblings(in: FolderPaths.parent(path))
        guard let index = names.firstIndex(of: FolderPaths.name(path)) else { return false }
        return names.indices.contains(index + step)
    }

    /// Moves a binder or book one place up (-1) or down (1) among its neighbours. Only the order changes.
    func moveSibling(_ path: String, by step: Int) async {
        await act {
            let parent = FolderPaths.parent(path)
            var names = self.siblings(in: parent)
            guard let index = names.firstIndex(of: FolderPaths.name(path)),
                names.indices.contains(index + step)
            else { return }
            names.swapAt(index, index + step)
            guard
                self.writeDetails(
                    "The order was not saved", { try LibraryDetails.text($0, order: names, in: parent) })
            else { return }
            self.attempt("Your notes could not be listed") { try self.reloadList() }
        }
    }

    /// A binder's icon color, by its Wada name; nil is Automatic.
    @discardableResult func setBinderColor(_ color: String?, binder path: String) async -> Bool {
        var saved = false
        await act {
            saved = self.writeDetails("The section’s color was not saved") {
                try LibraryDetails.text($0, binderColor: color, binder: path)
            }
        }
        return saved
    }

    /// Whether a note belongs to the place the list shows.
    private func inScope(_ hit: NoteHit) -> Bool {
        let folders = NoteFolders(path: hit.meta.path).names
        switch scope {
        case .all: return true
        case .loose: return folders.isEmpty
        case .binder(let path), .book(let path):
            // A binder or book holds its own notes and everything under it; a binder can be asked for its own only.
            let parts = path.split(separator: "/").map(String.init)
            // A search always reaches into the folders inside, whatever browsing shows.
            if case .binder = scope, !includesNested, query.isEmpty { return folders == parts }
            return folders.count >= parts.count && Array(folders.prefix(parts.count)) == parts
        }
    }

    /// Every folder and its parents, once, in order, from the notes' paths.
    static func folders(of notes: [NoteHit]) -> [String] {
        var seen = Set<String>()
        for hit in notes {
            let names = NoteFolders(path: hit.meta.path).names
            guard !names.isEmpty else { continue }
            for end in 1...names.count { seen.insert(names.prefix(end).joined(separator: "/")) }
        }
        return seen.sorted()
    }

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
        if error is LibraryBusy { return "Your notes are busy. Try again in a moment." }
        if let held = error as? SyncHold { return held.reason }
        return switch error as? VaultError {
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

/// What a sync pass brought that the open note has to answer to.
struct SyncArrived {
    /// The note's path and the path of the copy holding this device's version.
    var conflicted: [String: String] = [:]
    /// Notes removed here because they were deleted elsewhere: path and entry id.
    var removed: [String: String] = [:]
    /// Puts one of those back where it was, never over another file.
    var putBack: (_ entry: String) -> Void = { _ in }
}
