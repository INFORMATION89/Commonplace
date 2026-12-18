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

    /// The folders as they are drawn, each followed by the separator, or "" for a note at the root. When the whole
    /// list does not fit, middle folders give way first (first › … › last, then … › last, then …); the name is not
    /// part of this and is never shortened here.
    func folderText(fits: (String) -> Bool) -> String {
        guard !folders.isEmpty else { return "" }
        func line(_ parts: [String]) -> String { parts.joined(separator: Self.separator) + Self.separator }
        var options = [line(folders)]
        if folders.count > 2 {
            options.append(line([folders[0], Self.ellipsis, folders[folders.count - 1]]))
        }
        if folders.count > 1 { options.append(line([Self.ellipsis, folders[folders.count - 1]])) }
        options.append(line([Self.ellipsis]))
        return options.first(where: fits) ?? options[options.count - 1]
    }
}
