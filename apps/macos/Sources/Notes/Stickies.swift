import Foundation

/// A sticky is an ordinary note that the library file marks as one (D-032, D-114). Converting it either way changes
/// only that mark, never the note.
struct Sticky: Equatable {
    /// A chosen paper's stored name; nil follows the note's writing palette.
    var tint: String?
    /// The colour of that palette, when it is a fixed one. Never stored.
    var inherited: UInt32?

    /// Sanzo Wada papers, with their values from `editor/assets/palettes/wada.json`. The first is the default.
    struct Paper: Identifiable, Equatable {
        let id: String
        let name: String
        let hex: UInt32
    }

    static let papers = [
        Paper(id: "wada-pale-lemon-yellow", name: "Pale Lemon Yellow", hex: 0xffefae),
        Paper(id: "wada-hermosa-pink", name: "Hermosa Pink", hex: 0xf9c1ce),
        Paper(id: "wada-glaucous-green", name: "Glaucous Green", hex: 0xb4cdc2),
        Paper(id: "wada-pale-kings-blue", name: "Pale King’s Blue", hex: 0xa7d4e4),
        Paper(id: "wada-grayish-lavender-a", name: "Grayish Lavender", hex: 0xb5b1d8),
        Paper(id: "wada-apricot-orange", name: "Apricot Orange", hex: 0xf68c50),
    ]

    /// A tint this app does not know is kept in the file and drawn as the default.
    var paper: Paper { Self.papers.first { $0.id == tint } ?? Self.papers[0] }

    /// The colour the list and the page both use: the chosen paper, else the inherited one, else the fallback.
    var hex: UInt32 { tint == nil ? inherited ?? Self.papers[0].hex : paper.hex }
    var css: String { String(format: "#%06x", hex) }
}

/// The lines that name an untitled sticky in the list. Only for display: the file is never renamed or changed.
struct StickyLines: Equatable {
    var first: String
    var second: String?

    static let empty = "New Sticky"
    private static let maxCharacters = 140

    static func of(_ text: String) -> StickyLines {
        var lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
        if lines.first == "---", let end = lines.dropFirst().firstIndex(of: "---") {
            lines.removeFirst(end + 1)
        }
        var found: [String] = []
        for line in lines {
            let shown = readable(line)
            guard !shown.isEmpty, shown != found.first else { continue }
            found.append(shown)
            if found.count == 2 { break }
        }
        return StickyLines(first: found.first ?? empty, second: found.count > 1 ? found[1] : nil)
    }

    private static func readable(_ line: String) -> String {
        var text = MentionWords.shown(line).trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("```") || text.hasPrefix("~~~") { return "" }
        if text.count >= 3,
            ["-", "*", "_"].contains(where: { mark in text.allSatisfy { String($0) == mark || $0 == " " } })
        {
            return ""
        }
        // Heading, quote, list and checkbox marks at the start.
        text = text.replacing(#/^(?:(?:#{1,6}|>|[-*+]|\d{1,9}[.)])(?:\s+|$))+/#, with: "")
        text = text.replacing(#/^\[[ xX]\](?:\s+|$)/#, with: "")
        // An image is named by its description, a link by its words.
        text = text.replacing(#/!\[([^\]]*)\]\([^)]*\)/#) { $0.1.isEmpty ? "Image" : String($0.1) }
        text = text.replacing(#/\[([^\]]*)\]\([^)]*\)/#) { String($0.1) }
        text = text.replacing(#/\*\*|__|~~|==|`/#, with: "")
        return String(text.trimmingCharacters(in: .whitespaces).prefix(maxCharacters))
    }

    /// Whether the name is one the app gave ("Untitled", "Untitled 2"), so the text names the sticky instead.
    static func isUntitled(_ title: String) -> Bool {
        guard title.hasPrefix(AppConfig.untitledName) else { return false }
        let rest = title.dropFirst(AppConfig.untitledName.count)
        return rest.isEmpty || rest.first == " " && Int(rest.dropFirst()) != nil
    }
}

/// View Options › Show.
enum TypeFilter: String, CaseIterable {
    case all = "All Items"
    case notes = "Notes Only"
    case stickies = "Stickies Only"

    func includes(sticky: Bool) -> Bool { self == .all || (self == .stickies) == sticky }
}
