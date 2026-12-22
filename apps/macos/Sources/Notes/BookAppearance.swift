import Foundation

/// A book's symbol and color, and the library file that keeps them (D-114, contract C). This is the one place the
/// choices are listed; the file holds the portable names, never a system symbol or a color value.
struct BookAppearance: Equatable {
    static let plain = "book"

    /// The concept name as stored. One this app does not know is kept, and drawn as a book.
    var symbol = BookAppearance.plain
    /// An ink's stored name, or nil for Automatic.
    var color: String?

    struct Symbol: Identifiable, Equatable {
        let id: String
        let name: String
        let systemName: String
    }

    static let symbols = [
        Symbol(id: plain, name: "Book", systemName: "book.pages"),
        Symbol(id: "airplane", name: "Airplane", systemName: "airplane"),
        Symbol(id: "camera", name: "Camera", systemName: "camera"),
        Symbol(id: "briefcase", name: "Briefcase", systemName: "briefcase"),
        Symbol(id: "pencil", name: "Pencil", systemName: "pencil"),
        Symbol(id: "music", name: "Music", systemName: "music.note"),
        Symbol(id: "leaf", name: "Leaf", systemName: "leaf"),
        Symbol(id: "star", name: "Star", systemName: "star"),
    ]

    /// Sanzo Wada inks, with their values from `editor/assets/palettes/wada.json`.
    struct Ink: Identifiable, Equatable {
        let id: String
        let name: String
        let hex: UInt32
    }

    static let inks = [
        Ink(id: "wada-carmine", name: "Carmine", hex: 0xcc1236),
        Ink(id: "wada-english-red", name: "English Red", hex: 0xd96629),
        Ink(id: "wada-olive-green", name: "Olive Green", hex: 0x6b7140),
        Ink(id: "wada-sea-green", name: "Sea Green", hex: 0x00b49b),
        Ink(id: "wada-cerulian-blue", name: "Cerulian Blue", hex: 0x0093a5),
        Ink(id: "wada-aconite-violet", name: "Aconite Violet", hex: 0xa36aa5),
    ]

    var systemName: String { (Self.symbols.first { $0.id == symbol } ?? Self.symbols[0]).systemName }
    var ink: Ink? { Self.inks.first { $0.id == color } }
}

/// What `.commonplace/library.json` says about books. Everything this app does not know in the file is kept.
struct LibraryDetails: Equatable {
    static let format = 1

    private(set) var books: [String: BookAppearance] = [:]

    init() {}

    /// A damaged or newer file gives plain books.
    init(text: String) {
        guard let file = try? Self.object(text), let stored = file["books"] as? [String: Any] else { return }
        // Two entries for one folder: the same one wins every time.
        for key in stored.keys.sorted() {
            guard let entry = stored[key] as? [String: Any], let path = entry["path"] as? String,
                books[path] == nil
            else { continue }
            books[path] = BookAppearance(
                symbol: entry["symbol"] as? String ?? BookAppearance.plain, color: entry["color"] as? String)
        }
    }

    subscript(path: String) -> BookAppearance { books[path] ?? BookAppearance() }

    /// The file is damaged or from a newer version, so it is left as it is.
    struct Unwritable: Error {}

    private static func object(_ text: String) throws -> [String: Any] {
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return ["format": format] }
        guard let file = try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any],
            let version = file["format"] as? Int, version <= format
        else { throw Unwritable() }
        return file
    }

    /// `text` with one book's appearance changed. The same text when there is nothing to change.
    static func text(_ text: String, setting look: BookAppearance, book path: String) throws -> String {
        var file = try object(text)
        if file["books"] != nil, !(file["books"] is [String: Any]) { throw Unwritable() }
        var books = file["books"] as? [String: Any] ?? [:]
        let key = books.keys.sorted().first { (books[$0] as? [String: Any])?["path"] as? String == path }
        if LibraryDetails(text: text)[path] == look { return text }
        var entry = key.flatMap { books[$0] as? [String: Any] } ?? ["path": path]
        entry["symbol"] = look.symbol
        entry["color"] = look.color
        books[key ?? UUID().uuidString.lowercased()] = entry
        file["books"] = books
        let data = try JSONSerialization.data(
            withJSONObject: file, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        return String(decoding: data, as: UTF8.self) + "\n"
    }
}
