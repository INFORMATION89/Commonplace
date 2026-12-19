import Foundation

/// The folders a note is in, inside the library. Built only from the library-relative path, so nothing above the
/// library root and no filesystem path can appear. Shown under a note's name in the list and the palette.
struct NoteFolders: Equatable {
    let names: [String]

    static let separator = " › "

    init(path: String) {
        var parts = path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
            .filter { $0 != "." && $0 != ".." }
        if !parts.isEmpty { parts.removeLast() }  // the file itself: the name is the title
        names = parts
    }

    var isEmpty: Bool { names.isEmpty }

    /// The folders as one line, "A › B".
    var line: String { names.joined(separator: Self.separator) }
}
