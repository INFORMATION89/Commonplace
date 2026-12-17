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
}

/// The page's answer to `take`.
struct Taken: Equatable, Sendable {
    let revision: Int
    let text: String
    /// The looks file's new text, or nil if looks did not change.
    let looks: String?
    let place: Place?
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
    /// True once the page has the note and answers revision 0.
    func open(_ request: OpenRequest) async -> Bool
    /// nil: the page did not answer, or answered for another session.
    func take(session: String) async -> Taken?
    func saved(session: String, revision: Int, id: String, hash: String, text: String?) async
    func adopt(session: String, id: String, title: String, hash: String) async
    func close(session: String) async
    /// The answer to an `attach` message: the link to insert, or why there is none.
    func attached(request: Int, link: String?, message: String?) async
    func focusTitle() async
    /// Starts the page afresh after it stopped or stopped answering.
    func restart()
}
