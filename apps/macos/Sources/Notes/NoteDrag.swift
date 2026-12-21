import Foundation

/// The note drag this app itself has in progress. Any app can put any type or text on the drag
/// pasteboard, so what is dropped proves nothing by itself: the notes are remembered here when the
/// list starts a drag, and a drop counts only when it carries that drag's token.
@MainActor
final class NoteDragSession {
    static let shared = NoteDragSession()
    /// Declared in Info.plist.
    static let type = "org.commonplace.mac.note-row"

    struct Drag: Equatable, Sendable {
        let token: String
        let ids: [String]
    }

    private(set) var current: Drag?
    /// Written on each dragged row; new for every drag.
    private(set) var token = UUID().uuidString

    func begin(_ ids: [String]) { current = Drag(token: token, ids: ids) }

    func end() {
        current = nil
        token = UUID().uuidString
    }
}

/// What a drop on the sidebar amounts to.
enum NoteDrop: Equatable {
    case move(String)
    /// More than one note: refused whole.
    case several(Int)
    /// Not from a drag this app started.
    case foreign

    static func decide(_ drag: NoteDragSession.Drag?, tokens: [String]) -> NoteDrop {
        guard let drag, !drag.ids.isEmpty, !tokens.isEmpty, tokens.allSatisfy({ $0 == drag.token })
        else { return .foreign }
        let count = max(drag.ids.count, tokens.count)
        return count == 1 ? .move(drag.ids[0]) : .several(count)
    }
}
