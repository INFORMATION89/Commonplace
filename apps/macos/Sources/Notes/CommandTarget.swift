import Foundation

/// The notes a command was offered for, fixed when the command palette opened. A command chosen later acts on
/// exactly these notes, or on none.
struct CommandTarget: Equatable {
    /// Where the keyboard was when the palette opened.
    let focus: CommandFocus
    /// The notes the commands were offered for: never a note the person was not looking at.
    let ids: [String]
    /// The open note at that moment.
    let open: String?

    init(focus: CommandFocus, selected: [String], open: String?) {
        self.focus = focus
        ids = focus.targets(selected: selected, open: open)
        self.open = open
    }

    /// Offers no note command.
    static let none = CommandTarget(focus: .aside, selected: [], open: nil)

    enum Verdict: Equatable {
        case run
        case stale
    }

    /// Whether the offered command still means what it did. `open` is the open note now; `exists` says whether a
    /// note is still in the library.
    func verdict(open now: String?, exists: (String) -> Bool) -> Verdict {
        // Nothing was offered, so nothing is run on whichever note is open now.
        guard !ids.isEmpty, ids.allSatisfy(exists) else { return .stale }
        // From the note itself the command means the note then open.
        if focus == .note, now != open { return .stale }
        return .run
    }

    /// The name the command wears now is the one it was offered under: Pin Note never runs as Unpin Note.
    static func agrees(offered: String, now: String) -> Bool { offered == now }

    static var staleMessage: Notice {
        Notice(
            kind: .warning, title: "That command was not run",
            message: "The notes changed after you chose it. Choose it again.")
    }
}
