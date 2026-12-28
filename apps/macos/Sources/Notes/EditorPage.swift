import Foundation

/// Where the person was in a note: the caret, and the line at the top of the window.
struct Place: Codable, Equatable, Sendable {
    struct Anchor: Codable, Equatable, Sendable {
        var from: Int
        var offset: Double
    }

    var head: Int
    var top: Anchor?
}

/// What the app last made safe for the note being left. A page holding anything newer answers `behind`.
struct Leaving: Equatable, Sendable {
    let session: String
    let revision: Int
    let title: String
}

/// How the page answered a call that may leave a note.
enum PageAnswer: Equatable, Sendable {
    case ready
    /// The note holds something newer than `leaving`; nothing was changed.
    case behind
    /// No answer, or an answer for another session.
    case silent
}

/// The two cover colors of a note's notebook, each as `#rrggbb`. The page derives its own tint and ink from them.
struct NotebookColors: Equatable, Sendable {
    let cover: String
    let band: String
}

/// Everything the page needs to show a note.
struct OpenRequest: Equatable, Sendable {
    let session: String
    let id: String
    let title: String
    /// Exactly as the file holds it, with its own line endings.
    let text: String
    let hash: String
    /// The looks file's text.
    let looks: String
    let place: Place?
    /// The note being left, if any.
    var leaving: Leaving?
    /// A sticky's paper as `#rrggbb`; nil for a note.
    var paper: String? = nil
    /// Quick Sticky's slightly stronger tint.
    var strong = false
    /// The colors of the note's notebook; nil outside one.
    var notebook: NotebookColors? = nil
    /// This app answers the page's questions about note mentions.
    var mentions = false
}

/// The page's answer to `take`.
struct Taken: Equatable, Sendable {
    let revision: Int
    let text: String
    /// The looks file's new text, or nil if looks did not change.
    let looks: String?
    let place: Place?
    /// A title the person typed that the app has not been told of.
    var title: String?
}

/// A file the page asks the app to keep.
struct AttachRequest: Equatable, Sendable {
    let session: String
    let request: Int
    let name: String
    let data: Data
}

/// The app's side of the page: the calls of docs/specs/EDITOR_HOST.md. Every call
/// carries the session it is about. The page answers nothing for any other.
@MainActor
protocol EditorPage: AnyObject {
    /// `.ready` once the page has the note and answers revision 0.
    func open(_ request: OpenRequest) async -> PageAnswer
    /// nil: the page did not answer, or answered for another session.
    func take(session: String) async -> Taken?
    func saved(session: String, revision: Int, id: String, hash: String, text: String?) async
    func adopt(session: String, id: String, title: String, hash: String) async
    func close(session: String, leaving: Leaving?) async -> PageAnswer
    /// The answer to an `attach` message: the link to insert, or why there is none.
    func attached(request: Int, link: String?, message: String?) async
    func focusTitle() async
    /// The answers about mentions. None edits the note; `mentioned` asks the page to insert what the person chose.
    func found(session: String, request: Int, notes: [MentionHit]) async
    func mentioned(session: String, request: Int, id: String, title: String) async
    /// nil: no note has that id.
    func titles(session: String, titles: [String: String?]) async
    /// False when that line changed or reads like another, or the page did not answer. Nothing is edited.
    func revealTask(session: String, line: Int, text: String) async -> Bool
    /// The open sticky's paper changed, or the note stopped being a sticky. Changes no text.
    func setPaper(session: String, paper: String?, strong: Bool) async
    /// The open note moved to another notebook, or its notebook changed color. Changes no text.
    func setNotebook(session: String, notebook: NotebookColors?) async
    /// Replaces one checkbox line with `replacement`, which differs only in its box or its date text. The change is
    /// reported and saved like typing. `undo` puts back a line as it was before such a change.
    /// A `replacement` equal to `text` changes nothing: it tells a page that asked to complete the line that it won't be.
    /// `request` is the id of the `complete` message this answers, nil for any other edit. The page refuses an
    /// answer to a request it no longer waits for.
    func setTaskLine(
        session: String, revision: Int, line: Int, text: String, replacement: String, undo: Bool,
        request: String?
    )
        async -> TaskEdit
    /// Starts the page afresh after it stopped or stopped answering.
    func restart()
}

extension EditorPage {
    /// An edit that answers no request from the page.
    func setTaskLine(session: String, revision: Int, line: Int, text: String, replacement: String, undo: Bool)
        async -> TaskEdit
    {
        await setTaskLine(
            session: session, revision: revision, line: line, text: text, replacement: replacement,
            undo: undo,
            request: nil)
    }
}

enum TaskEdit: Sendable {
    case changed
    /// The request this answers is no longer waiting: nothing was edited.
    case expired
    /// The page declined: nothing was edited.
    case refused
    /// No answer came, so the edit may or may not have been made.
    case unanswered
}
