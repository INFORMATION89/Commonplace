import Foundation

/// Where a note is, for the window's title: its folders inside the library, then its name. Built only from the
/// library-relative path, so nothing above the library root and no filesystem path can appear.
struct Breadcrumb: Equatable {
    let folders: [String]
    let name: String

    static let separator = " › "
    static let ellipsis = "…"

    init(path: String, title: String) {
        var parts = path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
            .filter { $0 != "." && $0 != ".." }
        if !parts.isEmpty { parts.removeLast() }  // the file itself: the name is the title
        folders = parts
        name = title.isEmpty ? AppConfig.untitledName : title
    }

    /// The whole path as one line.
    var full: String { (folders + [name]).joined(separator: Self.separator) }

    /// What VoiceOver reads: the whole path, whatever is drawn.
    var spoken: String { (folders + [name]).joined(separator: ", ") }

    /// The three pieces of the title as they are drawn, left to right.
    struct Parts: Equatable {
        /// The folders (possibly shortened), or "" for a note at the root.
        var folders: String
        /// The separator and the note's name: shown only while the page's own title is out of view.
        var name: String
        /// The dash and the save state: always shown, with no dash when nothing comes before it.
        var state: String
        /// What the eye reads when the name is shown or not.
        func text(nameVisible: Bool) -> String { folders + (nameVisible ? name : "") + state }
    }

    /// Lays the title out. Nothing is shortened while the whole text fits: when it does not, middle folders give way
    /// first (first › … › last, then … › last, then …). The name is never part of what gives way.
    func parts(nameVisible: Bool, state: String, fits: (String) -> Bool) -> Parts {
        let name = (folders.isEmpty ? "" : Self.separator) + self.name
        let dash = (nameVisible || !folders.isEmpty) && !state.isEmpty ? " — " : ""
        var options = [folders.joined(separator: Self.separator)]
        if folders.count > 2 {
            options.append(
                [folders[0], Self.ellipsis, folders[folders.count - 1]].joined(separator: Self.separator))
        }
        if folders.count > 1 {
            options.append([Self.ellipsis, folders[folders.count - 1]].joined(separator: Self.separator))
        }
        if !folders.isEmpty { options.append(Self.ellipsis) }
        let tail = dash + state
        let chosen =
            options.first {
                fits(Parts(folders: $0, name: name, state: tail).text(nameVisible: nameVisible))
            } ?? options[options.count - 1]
        return Parts(folders: chosen, name: name, state: tail)
    }
}
