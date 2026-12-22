import CommonplaceCore
import Foundation

/// One Quick Sticky capture and the page that writes it (LIBRARY_UI "Mac Quick Sticky"). The page holds only the
/// body; the note's front matter stays here. One piece of work runs at a time, so a later text is never overtaken.
@MainActor final class QuickSession {
    enum Outcome: Equatable {
        case saved
        /// The page did not give its text: what it showed last may be newer than the draft.
        case silent
        /// The text is in the private draft and not yet in the note.
        case failed(titleTaken: Bool)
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
        await inOrder {
            self.session = UUID().uuidString
            let draft = self.capture.draft
            let request = OpenRequest(
                session: self.session, id: draft.noteID ?? "", title: draft.title ?? "", text: draft.body,
                hash: draft.baseHash, looks: "", place: nil, leaving: nil, paper: self.paper, strong: true)
            self.isOpen = await self.page.open(request) == .ready
            return self.isOpen
        }
    }

    /// Takes what the page holds into the private draft. False when it could not be had or kept.
    @discardableResult func take() async -> Bool {
        await inOrder { await self.performTake() }
    }

    private func performTake() async -> Bool {
        // Nothing was ever shown: there is nothing the draft does not have.
        guard isOpen else { return true }
        guard let taken = await page.take(session: session) else { return false }
        do {
            try capture.type(taken.text)
            try capture.set(title: taken.title)
        } catch { return false }
        return true
    }

    /// Takes the page's text and puts it in the note.
    func save() async -> Outcome {
        await inOrder {
            let taken = await self.performTake()
            do { try self.capture.save() } catch {
                self.markNote()
                // A page that gave nothing matters more: the draft may be behind what was typed.
                guard taken else { return .silent }
                var titleTaken = false
                if case VaultError.AlreadyExists = error { titleTaken = true }
                return .failed(titleTaken: titleTaken)
            }
            self.markNote()
            return taken ? .saved : .silent
        }
    }

    /// The page asks to complete a repeating task in the draft. False when nothing was changed. The page itself
    /// refuses a text that moved on since it asked.
    func complete(revision: Int, line: Int, text: String) async -> Bool {
        await inOrder {
            let next = TaskLine(text, number: line)?.completion(now: Date(), calendar: Day.calendar())
            let edit = await self.page.setTaskLine(
                session: self.session, revision: revision, line: line, text: text, replacement: next ?? text, undo: false)
            return next != nil && edit == .changed
        }
    }

    /// The paper to show, now or at the next `open`.
    func show(paper: String?) {
        guard paper != self.paper else { return }
        self.paper = paper
        guard isOpen else { return }
        Task { await inOrder { await self.page.setPaper(session: self.session, paper: self.paper, strong: true) } }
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

    /// The page's process ended: the next `open` starts from the draft.
    func pageStopped() { isOpen = false }
}
