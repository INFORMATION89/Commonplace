import CommonplaceCore
import Foundation

/// One Quick Sticky capture and the page that writes it (LIBRARY_UI "Mac Quick Sticky"). The page holds only the
/// body; the note's front matter stays here. One piece of work runs at a time, so a later text is never overtaken.
@MainActor final class QuickSession {
    enum Outcome: Equatable {
        case saved
        /// The page did not give its text: what it showed last may be newer than what was kept.
        case silent(kept: Bool)
        /// The text is not in the note. `kept`: it is in the private draft.
        case failed(titleTaken: Bool, kept: Bool)
        /// Writes are held: the text is not in the note yet, and saves by itself on release.
        case busy(kept: Bool)

        /// What was taken is in the note or in the draft file.
        var isKept: Bool {
            switch self {
            case .saved: true
            case .silent(let kept), .failed(_, let kept), .busy(let kept): kept
            }
        }

        /// The page did not give its text.
        var isSilent: Bool { if case .silent = self { true } else { false } }

        /// What the window says, or nil.
        var message: String? {
            let nowhere =
                "This Quick Sticky is not saved anywhere yet. Keep this window open; Done tries again."
            return switch self {
            case .saved: nil
            case .silent(kept: true): "The editor is not answering. What you typed last may not be saved."
            case .silent(kept: false):
                "The editor is not answering, and this Quick Sticky is not saved anywhere yet."
            case .failed(titleTaken: true, kept: true):
                "Another note has that title. Change the title to finish saving."
            case .failed(titleTaken: true, kept: false):
                "Another note has that title, and this Quick Sticky is not saved anywhere yet. Change the title."
            case .failed(titleTaken: false, kept: true):
                "This Quick Sticky is not saved to Loose Notes yet. Its text is kept on this Mac; Done tries again."
            case .failed(titleTaken: false, kept: false): nowhere
            case .busy(kept: true):
                "Your notes are busy. This Quick Sticky is kept on this Mac and saves by itself in a moment."
            case .busy(kept: false): nowhere
            }
        }

        /// Told when the main window takes the note over.
        var handOverMessage: String? {
            switch self {
            case .saved: nil
            case .silent(kept: true):
                "The editor did not answer, so your last words may be missing from the note."
            case .failed(_, kept: true), .busy(kept: true):
                "Some of it is not in the note yet. It is kept on this Mac, under File › Unfinished Quick Stickies."
            case .silent(kept: false), .failed(_, kept: false), .busy(kept: false):
                "Some of it is not saved anywhere yet. It is still in the Quick Sticky window."
            }
        }

        /// Why quitting waits once: words that would be lost. A draft that is kept does not hold it.
        var quitNotice: Notice? {
            let message: String? =
                switch self {
                case .silent:
                    "What you typed last in Quick Sticky may not be saved. Quit again to leave anyway."
                case .failed(_, kept: false), .busy(kept: false):
                    "Its text is not saved anywhere yet. Quit again to leave anyway."
                case .saved, .failed, .busy: nil
                }
            return message.map { Notice(kind: .error, title: "Check your Quick Sticky", message: $0) }
        }

        /// `typing`: the page answers and has newer words than were taken, so another save is due.
        enum Closing { case end, stay, hide, typing }

        /// What closing the window does. It stays while the text is in neither place, and once for a silent page.
        func closing(warned: Bool) -> Closing {
            switch self {
            case .saved: .end
            case _ where !isKept: .stay
            case .silent where !warned: .stay
            default: .hide
            }
        }
    }

    let capture: QuickCapture
    private(set) var session = UUID().uuidString
    private let page: any EditorPage
    /// Marks the capture's note as a sticky with this paper. False when the details file could not take it.
    private let mark: (String, String?) -> Bool
    private var marked: String?
    /// The paper the page shows.
    private(set) var paper: String?
    /// The capture's note has been marked as a sticky.
    var isMarked: Bool { marked != nil }
    private var isOpen = false
    /// Changes the page has reported, and how many of them the last take covered.
    private var edits = 0
    private var covered = 0
    /// The page reported a change that has not been taken.
    var isBehind: Bool { edits != covered }
    private var last: Task<Void, Never>?

    init(capture: QuickCapture, page: any EditorPage, mark: @escaping (String, String?) -> Bool) {
        self.capture = capture
        self.page = page
        self.mark = mark
    }

    private func inOrder<T: Sendable>(_ work: @escaping @MainActor () async -> T) async -> T {
        let before = last
        let next = Task { @MainActor in
            await before?.value
            return await work()
        }
        last = Task { _ = await next.value }
        return await next.value
    }

    /// Shows the draft in the page. Called again, under a new session, after the page had to be reloaded.
    func open() async -> Bool {
        await inOrder { await self.performOpen() }
    }

    /// Shows the note again if a sync changed it, and says if it is gone. Only with nothing untaken or unsaved.
    func reload() async -> QuickCapture.Reload {
        await inOrder {
            guard await self.performTake(), !self.isBehind else { return .unchanged }
            let result = self.capture.reload(ifStill: { !self.isBehind })
            if result == .changed, self.isOpen { _ = await self.performOpen() }
            return result
        }
    }

    private func performOpen() async -> Bool {
        self.session = UUID().uuidString
        let draft = self.capture.draft
        let request = OpenRequest(
            session: self.session, id: draft.noteID ?? "", title: draft.title ?? "", text: draft.body,
            hash: draft.baseHash, looks: "", place: nil, leaving: nil, paper: self.paper, strong: true)
        self.isOpen = await self.page.open(request) == .ready
        return self.isOpen
    }

    /// The page reported a change.
    func edited() { edits += 1 }

    /// What to do with the window after `settle`, before closing it or showing another draft. A silent page
    /// holds it once; newer typing that can still be taken keeps it.
    func closing(after outcome: Outcome, warned: Bool) -> Outcome.Closing {
        isBehind && !outcome.isSilent ? .typing : outcome.closing(warned: warned)
    }

    /// What the window says when it is kept for words not yet taken.
    static let stillSaving = "Still saving what you typed. Try again in a moment."

    /// The outcome a quit is judged by: words still in the page count as not answered.
    func forQuit(_ outcome: Outcome) -> Outcome { isBehind ? .silent(kept: capture.isKept) : outcome }

    /// Takes what the page holds into the private draft. False when it could not be had or kept.
    @discardableResult func take() async -> Bool {
        await inOrder { await self.performTake() && self.capture.isKept }
    }

    private func performTake() async -> Bool {
        // Nothing was ever shown: there is nothing the draft does not have. Reported typing shows that a page
        // whose `open` timed out did open later.
        guard isOpen || isBehind else { return true }
        let seen = edits
        guard let taken = await page.take(session: session) else { return false }
        covered = seen
        isOpen = true
        // A draft that cannot be written is remembered by the capture and tried again.
        try? capture.type(taken.text)
        try? capture.set(title: taken.title)
        return true
    }

    /// `save` before the capture ends: again while the page reports typing newer than what was taken. The caller
    /// ends it only if `isBehind` is still false, with nothing awaited in between.
    func settle() async -> Outcome {
        var outcome = await save()
        for _ in 0..<AppConfig.leaveAttempts where isBehind && outcome == .saved { outcome = await save() }
        return outcome
    }

    /// Takes the page's text and puts it in the note.
    func save() async -> Outcome {
        await inOrder {
            let taken = await self.performTake()
            do { try self.capture.save() } catch {
                self.markNote()
                // A page that gave nothing matters more: the draft may be behind what was typed.
                guard taken else { return .silent(kept: self.capture.isKept) }
                if error is LibraryBusy { return .busy(kept: self.capture.isKept) }
                var titleTaken = false
                if case VaultError.AlreadyExists = error { titleTaken = true }
                return .failed(titleTaken: titleTaken, kept: self.capture.isKept)
            }
            self.markNote()
            return taken ? .saved : .silent(kept: self.capture.isKept)
        }
    }

    /// The page asks to complete a repeating task in the draft. The page itself refuses a text that moved on since
    /// it asked, and an answer it stopped waiting for. Unanswered means the change may or may not have been made.
    func complete(revision: Int, line: Int, text: String, request: String) async -> TaskEdit {
        await inOrder {
            let next = TaskLine(text, number: line)?.completion(now: Date(), calendar: Day.calendar())
            let edit = await self.page.setTaskLine(
                session: self.session, revision: revision, line: line, text: text, replacement: next ?? text,
                undo: false,
                request: request)
            return next == nil && edit == .changed ? .refused : edit
        }
    }

    /// The paper to show, now or at the next `open`.
    func show(paper: String?) {
        guard paper != self.paper else { return }
        self.paper = paper
        guard isOpen else { return }
        Task {
            await inOrder { await self.page.setPaper(session: self.session, paper: self.paper, strong: true) }
        }
    }

    /// Nil is Use Inherited.
    func setTint(_ tint: String?) async {
        await inOrder {
            if let tint { try? self.capture.set(tint: tint) } else { try? self.capture.inheritTint() }
            self.marked = nil
            self.markNote()
        }
    }

    /// A conflict copy is a new note, so it is marked as its own.
    private func markNote() {
        guard let id = capture.draft.noteID, id != marked else { return }
        if mark(id, capture.draft.tint) { marked = id }
    }

    /// The page's process ended: the next `open` starts from the draft, and there is nothing left to take.
    /// True when the page had reported typing that was never taken: those words are gone, and the person is told.
    @discardableResult func pageStopped() -> Bool {
        let lost = isBehind
        // A late change from the dead page no longer matches, so it is not waited for.
        session = UUID().uuidString
        isOpen = false
        covered = edits
        return lost
    }

    /// What is told when the page ended with typing not yet taken.
    static let lostMessage =
        "The editor restarted, so the last words you typed may be missing. Check the text before you go on."
}
