import CommonplaceCore
import Foundation

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

/// Time that only moves when a test says so.
@MainActor
final class ManualClock {
    private struct Waiter {
        let id: Int
        let deadline: Duration
        let wake: CheckedContinuation<Void, any Error>
    }

    private var waiters: [Waiter] = []
    private var now = Duration.zero
    private var next = 0

    var sleeping: Int { waiters.count }

    func sleep(_ duration: Duration) async throws {
        let id = next
        next += 1
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { wake in
                waiters.append(Waiter(id: id, deadline: now + duration, wake: wake))
            }
        } onCancel: {
            Task { @MainActor in self.cancel(id) }
        }
    }

    private func cancel(_ id: Int) {
        guard let index = waiters.firstIndex(where: { $0.id == id }) else { return }
        waiters.remove(at: index).wake.resume(throwing: CancellationError())
    }

    /// How often the woken tasks are given the main actor, so each runs to its next wait.
    private static let hops = 8

    /// Lets every task that is about to sleep begin, then moves time, wakes every sleeper whose time has
    /// come and lets what they start run as far as it can.
    func advance(_ duration: Duration) async {
        for _ in 0..<Self.hops { await Task.yield() }
        now += duration
        let due = waiters.filter { $0.deadline <= now }
        waiters.removeAll { $0.deadline <= now }
        for waiter in due { waiter.wake.resume() }
        for _ in 0..<Self.hops { await Task.yield() }
    }
}

struct Failure: Error {}

/// The note library in memory, with failures on demand.
@MainActor
final class FakeStore: NoteStoring {
    let gate = LibraryGate()
    struct Entry {
        var meta: NoteMeta
        var text: String
    }

    var notes: [String: Entry] = [:]
    var trash: [String: Entry] = [:]
    var looks = LooksFile(text: "", hash: FakeStore.hash(""))
    /// Every looks text that reached the file, in order.
    var savedLooks: [String] = []
    var library = LooksFile(text: "", hash: FakeStore.hash(""))
    /// The folder each new note was asked for.
    var createdIn: [String] = []
    var attachments: [String: Data] = [:]
    var pins: [String] = []
    var recovered: [String] = []
    /// Operations that fail the next time they are called, by name.
    var failing: Set<String> = []
    /// Operations that fail every time.
    var broken: Set<String> = []
    /// Runs inside `save`, as if typing went on while the file was being written.
    var duringSave: (() -> Void)?
    /// The core adds the id line to a note that has none, on its first save.
    var addsIdLine = false
    var saves: [(id: String, text: String)] = []
    /// Writes in the order they happened.
    var log: [String] = []
    var writes = 0
    /// How often the whole library was listed.
    var listings = 0
    /// Runs once, after the next listing read away from the main thread and before it is handed back.
    var duringSearchAway: (() -> Void)?
    private var counter = 0
    private(set) var reads = 0
    private var clock: Int64 = 1_000_000

    static func hash(_ text: String) -> String {
        "h" + String(text.utf8.reduce(UInt64(5381)) { ($0 &* 33) &+ UInt64($1) })
    }

    @discardableResult
    func add(_ id: String, title: String, text: String, hasId: Bool = true, modified: Int64? = nil)
        -> NoteContent
    {
        clock += 1
        let meta = NoteMeta(
            id: id, path: "\(title).md", title: title, modifiedMs: modified ?? clock, hasStableId: hasId)
        notes[id] = Entry(meta: meta, text: text)
        return NoteContent(meta: meta, text: text, hash: Self.hash(text))
    }

    /// Someone else changes the file.
    func changeOutside(_ id: String, text: String) {
        notes[id]?.text = text
        clock += 1
        notes[id]?.meta.modifiedMs = clock
    }

    func removeOutside(_ id: String) { notes[id] = nil }

    /// Someone moves the file into another folder (or renames it) outside the app; its text is unchanged.
    func moveOutside(_ id: String, to path: String) {
        guard var entry = notes[id] else { return }
        entry.meta.path = path
        entry.meta.title = String((path.split(separator: "/").last ?? "").dropLast(3))
        notes[id] = entry
    }

    /// A note inside folders of the library.
    @discardableResult
    func add(_ id: String, title: String, in folders: String, text: String) -> NoteContent {
        add(id, title: title, text: text)
        notes[id]?.meta.path = folders + "/" + title + ".md"
        return NoteContent(meta: notes[id]!.meta, text: text, hash: Self.hash(text))
    }

    private static let writes: Set<String> = [
        "pin", "ensureID", "unpin", "create", "moveFolder", "savePendingMove", "ensureFolder", "saveLibrary",
        "save",
        "rename", "move", "saveRoles", "delete", "restore", "purge", "saveLooks", "addAttachment",
    ]

    private func check(_ operation: String) throws {
        // As the real store: a write is refused while the gate is held.
        if gate.isHeld, Self.writes.contains(operation) { throw LibraryBusy() }
        if broken.contains(operation) { throw Failure() }
        if failing.remove(operation) != nil { throw Failure() }
    }

    func pinned() throws -> [String] {
        try check("pinned")
        return pins.filter { notes[$0] != nil }
    }
    func pin(_ id: String) throws {
        try check("pin")
        if !pins.contains(id) { pins.append(id) }
    }
    /// The id lines written by `ensureID`, in order.
    var idsWritten: [String] = []
    /// Someone else changes the file just before `ensureID` writes, as the core finds out when it compares hashes.
    var changeOutsideOnNextEnsure: String?
    /// The core refuses the note's front matter.
    var refusesID = false
    /// Notes whose `id:` line is another note's too: `ensureID` hands them back unwritten.
    var copies: Set<String> = []
    /// Runs as an id write starts, as when a sync takes the files just then.
    var beforeEnsure: (() -> Void)?
    func ensureID(_ id: String, baseHash: String) throws -> NoteContent {
        beforeEnsure?()
        try check("ensureID")
        guard var entry = notes[id] else { throw VaultError.NotFound }
        if refusesID { throw VaultError.InvalidName(reason: "the note's front matter is never closed") }
        if let text = changeOutsideOnNextEnsure {
            changeOutsideOnNextEnsure = nil
            changeOutside(id, text: text)
            entry = notes[id]!
        }
        if Self.hash(entry.text) != baseHash { throw VaultError.Conflict }
        if !entry.meta.hasStableId, !copies.contains(id) {
            entry.text = "---\nid: \(id)\n---\n" + entry.text
            entry.meta.hasStableId = true
            clock += 1
            entry.meta.modifiedMs = clock
            notes[id] = entry
            idsWritten.append(id)
            log.append("ensureID")
        }
        return NoteContent(meta: entry.meta, text: entry.text, hash: Self.hash(entry.text))
    }
    func unpin(_ id: String) throws {
        try check("unpin")
        pins.removeAll { $0 == id }
    }

    func noteFiles() throws -> [String] {
        try check("noteFiles")
        return notes.values.map(\.meta.path)
    }

    func searchAway(_ query: String) async throws -> [NoteHit] {
        let hits = try search(query)
        let meanwhile = duringSearchAway
        duringSearchAway = nil
        meanwhile?()
        return hits
    }

    func search(_ query: String) throws -> [NoteHit] {
        try check("search")
        listings += 1
        let words = query.lowercased().split(separator: " ")
        return notes.values
            .filter { entry in
                words.allSatisfy {
                    entry.text.lowercased().contains($0) || entry.meta.title.lowercased().contains($0)
                }
            }
            .sorted { $0.meta.modifiedMs > $1.meta.modifiedMs }
            .map { NoteHit(meta: $0.meta, preview: String($0.text.prefix(40))) }
    }

    func read(_ id: String) throws -> NoteContent {
        try check("read")
        reads += 1
        guard let entry = notes[id] else { throw VaultError.NotFound }
        return NoteContent(meta: entry.meta, text: entry.text, hash: Self.hash(entry.text))
    }

    func create(title: String?, folder: String) throws -> NoteContent {
        try check("create")
        counter += 1
        createdIn.append(folder)
        let id = "new-\(counter)"
        let text = "---\nid: \(id)\n---\n"
        return folder.isEmpty
            ? add(id, title: title ?? "Untitled", text: text)
            : add(id, title: title ?? "Untitled", in: folder, text: text)
    }

    var folders: Set<String> = []
    /// What a move stops on, for the failure tests: the folder move itself, or the record before it.
    var pendingMove: String?

    /// Every folder that exists: those holding notes (and the ones above them) and those made on their own.
    private var allFolders: Set<String> {
        var all = folders
        for entry in notes.values {
            let names = NoteFolders(path: entry.meta.path).names
            for end in stride(from: names.count, to: 0, by: -1) {
                all.insert(names.prefix(end).joined(separator: "/"))
            }
        }
        for folder in folders {
            let parts = folder.split(separator: "/").map(String.init)
            for end in 1..<max(parts.count, 1) { all.insert(parts.prefix(end).joined(separator: "/")) }
        }
        return all
    }

    func moveFolder(_ from: String, toParent: String, name: String) throws -> String {
        try check("moveFolder")
        lastMovedFrom = from
        let to = toParent.isEmpty ? name : toParent + "/" + name
        let existing = allFolders
        func inside(_ path: String) -> Bool { path == from || path.hasPrefix(from + "/") }
        // As the core: the folder and its parent must be there; a role alone is not a folder.
        guard existing.contains(from) else { throw VaultError.NotFound }
        if !toParent.isEmpty, !existing.contains(toParent) { throw VaultError.NotFound }
        if to == from { return to }
        if toParent == from || toParent.hasPrefix(from + "/") {
            throw VaultError.InvalidName(reason: "inside itself")
        }
        let sameFolder = to.caseInsensitiveCompare(from) == .orderedSame
        if !sameFolder, existing.contains(where: { $0.caseInsensitiveCompare(to) == .orderedSame }) {
            throw VaultError.AlreadyExists
        }
        func moved(_ path: String) -> String { to + path.dropFirst(from.count) }
        for (id, entry) in notes where inside(NoteFolders(path: entry.meta.path).names.joined(separator: "/"))
        {
            notes[id]?.meta.path = moved(entry.meta.path)
        }
        folders = Set(folders.map { inside($0) ? moved($0) : $0 })
        return to
    }

    func readPendingMove() throws -> String? {
        try check("readPendingMove")
        return pendingMove
    }

    func savePendingMove(_ text: String?) throws {
        try check("savePendingMove")
        pendingMove = text
    }

    /// What a folder is spelled on the "disk", when that differs from how it was asked for.
    var spellings: [String: String] = [:]
    var lastMovedFrom: String?
    func diskSpelling(_ folder: String) -> String? {
        ambiguous.contains(folder) ? nil : spellings[folder] ?? folder
    }
    var ambiguous: Set<String> = []

    func folderState(_ folder: String) -> FolderPresence {
        if broken.contains("folderState") { return .unknown }
        if let parent = parentsFailing.first(where: { FolderPaths.parent(folder) == $0 }) {
            _ = parent
            return .unknown
        }
        return allFolders.contains(folder) ? .yes : .no
    }

    /// Parents whose listing fails.
    var parentsFailing: Set<String> = []

    func ensureFolder(_ folder: String) throws {
        try check("ensureFolder")
        folders.insert(folder)
    }

    func readLibrary() throws -> LooksFile {
        try check("readLibrary")
        return library
    }

    func saveLibrary(_ text: String, baseHash: String) throws -> LooksSave {
        try check("saveLibrary")
        guard library.hash == baseHash else { return .changed(file: library) }
        library = LooksFile(text: text, hash: Self.hash(text))
        return .saved(file: library)
    }

    /// The id the next save returns, as after an edit to the note's `id:` line.
    var savesUnder: String?

    func save(_ id: String, text: String, baseHash: String) throws -> SaveResult {
        try check("save")
        duringSave?()
        guard var entry = notes[id] else { throw VaultError.NotFound }
        if Self.hash(entry.text) != baseHash {
            counter += 1
            // The core gives a conflict copy its own id.
            let own = text.replacingOccurrences(of: "\nid: \(id)\n", with: "\nid: copy-\(counter)\n")
            let copy = add("copy-\(counter)", title: "\(entry.meta.title) (conflict \(counter))", text: own)
            return .conflict(copy: copy)
        }
        var written = text
        if addsIdLine, !entry.meta.hasStableId {
            written = "---\nid: \(id)\n---\n" + text
            entry.meta.hasStableId = true
        }
        saves.append((id, text))
        log.append("save")
        if written != entry.text { writes += 1 }
        entry.text = written
        clock += 1
        entry.meta.modifiedMs = clock
        // The core files a note under the id its saved `id:` line names.
        if let renamed = savesUnder {
            savesUnder = nil
            notes[id] = nil
            entry.meta.id = renamed
        }
        notes[entry.meta.id] = entry
        return .saved(note: NoteContent(meta: entry.meta, text: written, hash: Self.hash(written)))
    }

    func rename(_ id: String, to title: String) throws -> NoteMeta {
        try check("rename")
        guard var entry = notes[id] else { throw VaultError.NotFound }
        if notes.values.contains(where: { $0.meta.title == title && $0.meta.id != id }) {
            throw VaultError.AlreadyExists
        }
        entry.meta.title = title
        entry.meta.path = "\(title).md"
        notes[id] = entry
        return entry.meta
    }

    func move(_ id: String, to destination: String) throws -> NoteMeta {
        try check("move")
        guard var entry = notes[id] else { throw VaultError.NotFound }
        let name = entry.meta.path.split(separator: "/").last.map(String.init) ?? entry.meta.title + ".md"
        let path = destination.isEmpty ? name : destination + "/" + name
        if notes.values.contains(where: {
            $0.meta.id != id && $0.meta.path.caseInsensitiveCompare(path) == .orderedSame
        }) {
            throw VaultError.AlreadyExists
        }
        entry.meta.path = path
        notes[id] = entry
        log.append("move")
        return entry.meta
    }

    var roles = ""
    func readRoles() throws -> String {
        try check("readRoles")
        return roles
    }

    func saveRoles(_ text: String) throws {
        try check("saveRoles")
        roles = text
    }

    func holdsFiles(_ folder: String, besides notes: Set<String>) -> Bool { false }

    func removeEmptyFolders(_ folder: String) -> [String] {
        let empty = allFolders.filter { path in
            FolderPaths.isInside(path, folder)
                && !notes.values.contains {
                    FolderPaths.isInside(NoteFolders(path: $0.meta.path).names.joined(separator: "/"), path)
                }
        }
        folders.subtract(empty)
        return empty.sorted(by: >)
    }

    func delete(_ id: String) throws -> DeletedNote {
        try check("delete")
        guard let entry = notes.removeValue(forKey: id) else { throw VaultError.NotFound }
        counter += 1
        let deletion = "del-\(counter)"
        trash[deletion] = entry
        return DeletedNote(deletionId: deletion, path: entry.meta.path, title: entry.meta.title, deletedMs: 1)
    }

    func listDeleted() throws -> [DeletedNote] {
        try check("listDeleted")
        return trash.map {
            DeletedNote(
                deletionId: $0.key, path: $0.value.meta.path, title: $0.value.meta.title, deletedMs: 1)
        }
    }

    func restore(_ deletionId: String) throws -> NoteMeta {
        try check("restore")
        guard let entry = trash.removeValue(forKey: deletionId) else { throw VaultError.NotFound }
        notes[entry.meta.id] = entry
        return entry.meta
    }

    func purge(_ deletionId: String) throws {
        try check("purge")
        trash[deletionId] = nil
    }

    func readLooks() throws -> LooksFile {
        try check("readLooks")
        return looks
    }

    func saveLooks(_ text: String, baseHash: String) throws -> LooksSave {
        try check("saveLooks")
        if baseHash != looks.hash { return .changed(file: looks) }
        log.append("saveLooks")
        savedLooks.append(text)
        looks = LooksFile(text: text, hash: Self.hash(text))
        return .saved(file: looks)
    }

    func addAttachment(name: String, bytes: Data, noteID: String) throws -> CommonplaceCore.Attachment {
        try check("addAttachment")
        attachments[name] = bytes
        return CommonplaceCore.Attachment(path: "attachments/\(name)", link: "attachments/\(name)")
    }

    func readAttachment(_ path: String) throws -> Data {
        try check("readAttachment")
        guard let data = attachments[String(path.dropFirst("attachments/".count))] else {
            throw VaultError.NotFound
        }
        return data
    }

    func keepRecoveryCopy(_ text: String) throws -> String {
        try check("keepRecoveryCopy")
        recovered.append(text)
        return "unsaved-\(recovered.count).md"
    }
}

/// The page, as the app sees it: it holds the text and counts revisions.
@MainActor
final class FakePage: EditorPage {
    weak var model: NotesModel?
    private(set) var session: String?
    private(set) var id: String?
    private(set) var title = ""
    var text = ""
    var revision = 0
    var looks: String?
    /// As the page does, a looks text is handed over once: not again while it matches the last one sent, or the
    /// file's own text before anything was sent.
    private var sentLooks: String?
    private var fileLooks = ""
    var place: Place? = Place(head: 3, top: nil)
    /// False: it does not answer.
    var answers = true
    /// Runs inside `take`, after the reply is made: typing while the app is saving.
    var afterTake: (() -> Void)?
    var calls: [String] = []
    var openRequests: [OpenRequest] = []
    var foundReplies: [[MentionHit]] = []
    var mentionedReplies: [(request: Int, id: String, title: String)] = []
    var titleReplies: [[String: String?]] = []
    var duringMention: (() -> Void)?
    func found(session: String, request: Int, notes: [MentionHit]) async { foundReplies.append(notes) }
    func mentioned(session: String, request: Int, id: String, title: String) async {
        duringMention?()
        mentionedReplies.append((request, id, title))
    }
    func titles(session: String, titles: [String: String?]) async { titleReplies.append(titles) }
    var savedTexts: [String?] = []
    var attachedReplies: [(request: Int, link: String?, message: String?)] = []
    var restarts = 0
    var titleFocuses = 0
    /// What `take` replies with instead of the text, to try bad replies.
    var forgedText: String?
    var forgedRevision: Int?

    /// The next `open` waits here until `release()`, so a test can queue more work behind it.
    var holdNextOpen = false
    private(set) var held: CheckedContinuation<Void, Never>?

    /// True while a held call waits.
    var isHolding: Bool { held != nil }

    func release() {
        held?.resume()
        held = nil
    }

    /// The next `open` shows the text and reports no answer: it ran after the app stopped waiting.
    var openLate = false

    /// A title the person typed that has not been reported: the page's field holds it.
    var typedTitle: String?

    /// What the page does for `leaving`: it refuses if it holds anything newer.
    private func isBehind(_ leaving: Leaving?) -> Bool {
        guard let leaving, leaving.session == session else { return false }
        return revision != leaving.revision || (typedTitle != nil && typedTitle != leaving.title)
    }

    func open(_ request: OpenRequest) async -> PageAnswer {
        calls.append("open \(request.id)")
        openRequests.append(request)
        takenTitle = nil
        if holdNextOpen {
            holdNextOpen = false
            await withCheckedContinuation { held = $0 }
        }
        guard answers else { return .silent }
        if isBehind(request.leaving) { return .behind }
        typedTitle = nil
        session = request.session
        id = request.id
        title = request.title
        text = request.text
        paper = request.paper
        notebook = request.notebook
        revision = 0
        sentLooks = nil
        fileLooks = request.looks
        if openLate {
            openLate = false
            return .silent
        }
        return .ready
    }

    /// What the title field held at the last take.
    private var takenTitle: String??
    /// The next `take` waits here until `release()`.
    var holdNextTake = false

    func take(session: String) async -> Taken? {
        calls.append("take")
        if holdNextTake {
            holdNextTake = false
            await withCheckedContinuation { held = $0 }
        }
        guard answers, session == self.session else { return nil }
        let pending = looks == (sentLooks ?? fileLooks) ? nil : looks
        if let pending { sentLooks = pending }
        takenTitle = .some(typedTitle)
        let reply = Taken(
            revision: forgedRevision ?? revision, text: forgedText ?? text, looks: pending, place: place,
            title: typedTitle)
        looks = nil
        afterTake?()
        return reply
    }

    var silentTaskEdit = false
    func revealTask(session: String, line: Int, text wanted: String) async -> Bool {
        calls.append("reveal \(line)")
        return session == self.session && taskLines.indices.contains(line) && taskLines[line] == wanted
    }

    /// The `complete` request the page still waits for.
    var waitingRequest: String?
    func setTaskLine(
        session: String, revision wantedRevision: Int, line: Int, text wanted: String, replacement: String,
        undo: Bool,
        request: String?
    )
        async -> TaskEdit
    {
        calls.append("line \(line)")
        if silentTaskEdit { return .unanswered }
        if let request {
            guard request == waitingRequest else { return .expired }
            waitingRequest = nil
        }
        var lines = taskLines
        guard session == self.session, wantedRevision == revision, lines.indices.contains(line),
            lines[line] == wanted
        else { return .refused }
        // The page makes no edit of a line it would leave as it is, or of one the app may not write.
        guard replacement != wanted, undo ? allowed(replacement, wanted) : allowed(wanted, replacement) else {
            return .refused
        }
        lines[line] = replacement
        text = lines.joined(separator: "\n")
        revision += 1
        model?.pageChanged(session: session, revision: revision)
        return .changed
    }
    private var taskLines: [String] { text.components(separatedBy: "\n") }

    /// `allowed` and `parts` of editor/src/tasks.mjs: only the box differs, or only the marker text at the end, written
    /// the one way the app may write it, where taking the last of it away may also add " #task" after the words.
    private func allowed(_ text: String, _ next: String) -> Bool {
        let (old, new) = (Array(text), Array(next))
        if let box = old.firstIndex(of: "[").map({ $0 + 1 }), old.count == new.count, box < old.count,
            old[..<box] == new[..<box], old[(box + 1)...] == new[(box + 1)...]
        {
            let pair = String([old[box], new[box]].sorted())
            return text != next && !text.contains("✅")
                && (text.contains("🔁") ? pair == " x" : " xX".contains(new[box]))
        }
        guard let was = parts(text), let now = parts(next) else { return false }
        let tagged =
            !was.markers.isEmpty && now.markers.isEmpty && String(now.words) == was.words + " #task"
            && was.words.firstMatch(of: /(^|\s)#task$/) == nil
        let written =
            /(?:\(due (?:[01]\d|2[0-3]):[0-5]\d\)(?=.*📅))?(?: ?⏰ \d{4}-\d\d-\d\d (?:[01]\d|2[0-3]):[0-5]\d)?(?: ?📅 \d{4}-\d\d-\d\d)?(?: ?🔁 [A-Za-z0-9 ,!\-]+)?/
        return (was.words == now.words || tagged) && was.done == now.done && was.trail == now.trail
            && (String(now.words) + " ").firstMatch(of: /^(?:\s*>)*\s*(?:[\-*+]|\d+[.)])\s+\[[ xX]\]\s+/)
                != nil
            && (now.markers.isEmpty || now.markers.wholeMatch(of: written) != nil)
    }

    private func parts(_ line: String) -> (
        words: Substring, markers: Substring, done: Substring, trail: Substring
    )? {
        var words = Substring(line)
        let trail = words.suffix(words.reversed().prefix(while: \.isWhitespace).count)
        words = words.dropLast(trail.count)
        var done: Substring = ""
        if let found = words.firstMatch(of: /\s*✅\s*\d{4}-\d\d-\d\d$/) {
            done = words[found.range]
            words = words[..<found.range.lowerBound]
        }
        let whole = words
        let fields = [
            /\s*📅\s*\d{4}-\d\d-\d\d$/, /\s*⏰\s*\d{4}-\d\d-\d\d (?:[01]\d|2[0-3]):[0-5]\d$/,
            /\s*🔁\s*[A-Za-z0-9, !\-]+$/,
        ]
        var seen: Set<Int> = []
        var again = true
        while again {
            again = false
            for (index, field) in fields.enumerated() {
                guard let found = words.firstMatch(of: field) else { continue }
                guard seen.insert(index).inserted else { return nil }
                words = words[..<found.range.lowerBound]
                again = true
            }
        }
        if seen.contains(0), let found = words.firstMatch(of: /\s*\(due (?:[01]\d|2[0-3]):[0-5]\d\)$/) {
            words = words[..<found.range.lowerBound]
        }
        guard !words.contains(where: { "📅⏰🔁✅".contains($0) }), words.firstMatch(of: /\s\^[\w\-]+$/) == nil
        else {
            return nil
        }
        return (words, whole[words.endIndex...].drop(while: \.isWhitespace), done, trail)
    }

    func saved(session: String, revision taken: Int, id: String, hash: String, text saved: String?) async {
        calls.append("saved \(taken)")
        savedTexts.append(saved)
        // As the page does, a reply for an id it does not hold is refused.
        guard session == self.session, id == self.id else { return }
        if let saved, taken == revision { text = saved }
    }

    func adopt(session: String, id: String, title: String, hash: String) async {
        calls.append("adopt \(id)")
        guard session == self.session else { return }
        // As the page does, the same name under a new id leaves a title being typed, and so does anything typed
        // since the last take.
        let newer = takenTitle.map { $0 != typedTitle } ?? false
        if !newer, id == self.id || title != self.title { typedTitle = nil }
        self.id = id
        self.title = title
    }

    /// The paper the open note shows, as of the last `open` or `setPaper`.
    var paper: String?
    func setPaper(session: String, paper: String?, strong: Bool) async {
        guard session == self.session else { return }
        calls.append("paper \(paper ?? "none")")
        self.paper = paper
    }

    /// The notebook colors the open note shows, as of the last `setNotebook`.
    var notebook: NotebookColors?
    func setNotebook(session: String, notebook: NotebookColors?) async {
        guard session == self.session else { return }
        calls.append("notebook \(notebook?.cover ?? "none")")
        self.notebook = notebook
    }

    func close(session: String, leaving: Leaving?) async -> PageAnswer {
        calls.append("close")
        guard answers, session == self.session else { return .silent }
        if isBehind(leaving) { return .behind }
        self.session = nil
        id = nil
        return .ready
    }

    func attached(request: Int, link: String?, message: String?) async {
        attachedReplies.append((request, link, message))
    }

    func focusTitle() async { titleFocuses += 1 }

    /// A page that answers again once it has been restarted.
    var revives = false

    func restart() {
        restarts += 1
        if revives { answers = true }
    }

    /// The person types, and the page's message has not reached the app yet.
    func typeQuietly(_ more: String) {
        text += more
        revision += 1
    }

    /// The person types.
    func type(_ more: String) {
        text += more
        revision += 1
        if let session { model?.pageChanged(session: session, revision: revision) }
    }
}

@MainActor
final class MemoryPlaces: LastPlaceStoring {
    var value: LastPlace?
    func load() -> LastPlace? { value }
    func save(_ place: LastPlace?) { value = place }
    var roles: [String: LibraryRoles.Role] = [:]
    func removedRoles() -> [String: LibraryRoles.Role] { roles }
    func saveRemovedRoles(_ roles: [String: LibraryRoles.Role]) { self.roles = roles }
}

/// Lets other work run until `condition` holds. For tests that queue work behind a held call.
@MainActor
func waitUntil(_ condition: () -> Bool) async {
    while !condition() { await Task.yield() }
}

/// Everything a model test needs, wired together.
@MainActor
struct Rig {
    let store: FakeStore
    let page = FakePage()
    let clock = ManualClock()
    let places = MemoryPlaces()
    let model: NotesModel

    /// `store` is given to start another run of the app on the same library.
    init(store: FakeStore = FakeStore()) {
        self.store = store
        var count = 0
        let clock = clock
        model = NotesModel(
            store: store, page: page, places: places,
            sleep: { try await clock.sleep($0) },
            makeSession: {
                count += 1
                return "s\(count)"
            })
        page.model = model
    }

    /// A note as the core makes it: its id in front matter.
    @discardableResult
    func note(_ id: String, _ title: String = "Note", body: String = "Body\n") -> NoteContent {
        store.add(id, title: title == "Note" ? "Note \(id)" : title, text: "---\nid: \(id)\n---\n" + body)
    }

    /// Lets the pause after typing run out, and waits for the save it starts.
    func autosave() async {
        await clock.advance(AppConfig.autosavePause)
        await model.idle()
    }
}
