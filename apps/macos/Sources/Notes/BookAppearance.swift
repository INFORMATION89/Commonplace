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
        Symbol(id: plain, name: "Notebook", systemName: "book.pages"),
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

    /// A Wada pair, the choice for a book's color: a cover and the band printed on it (D-032 addendum, "Book colors are Wada
    /// pairs"). The stored name is `id`, one portable name per pair; both values are Wada's, from `editor/assets/palettes/wada.json`.
    struct Pair: Identifiable, Equatable {
        let id: String
        let name: String
        let cover: UInt32
        let band: UInt32
    }

    static let pairs = [
        Pair(id: "pair-deep-lyons-blue", name: "Deep Lyons Blue", cover: 0x1c4286, band: 0xebd3a2),
        Pair(id: "pair-dusky-green", name: "Dusky Green", cover: 0x004f46, band: 0xebd3a2),
        Pair(id: "pair-pansy-purple", name: "Pansy Purple", cover: 0x7d133a, band: 0xf9c1ce),
        Pair(id: "pair-hays-russet", name: "Hay's Russet", cover: 0x793327, band: 0xffefae),
        Pair(id: "pair-brick-red", name: "Brick Red", cover: 0xa84222, band: 0xf5ecc2),
        Pair(id: "pair-antwarp-blue", name: "Antwarp Blue", cover: 0x007190, band: 0xffefae),
        Pair(id: "pair-apricot-yellow", name: "Apricot Yellow", cover: 0xffdd00, band: 0x1c4286),
        Pair(id: "pair-orange", name: "Orange", cover: 0xf37420, band: 0x12354e),
    ]

    var systemName: String { (Self.symbols.first { $0.id == symbol } ?? Self.symbols[0]).systemName }
    /// The pair chosen, or nil for Automatic, an earlier ink or a name this version does not know.
    var pair: Pair? { Self.pairs.first { $0.id == color } }
    /// The pair's cover and band as `#rrggbb`, for the page. Nil for Automatic, an earlier ink or an unknown name: they give the
    /// page no notebook color.
    var pageColors: (cover: String, band: String)? {
        pair.map { (String(format: "#%06x", $0.cover), String(format: "#%06x", $0.band)) }
    }

    /// An ink picked before pairs: still stored, drawn and shown as the current choice, never converted.
    var ink: Ink? { Self.inks.first { $0.id == color } }
}

/// What `.commonplace/library.json` says about books and stickies. Everything this app does not know in the file is kept.
struct LibraryDetails: Equatable {
    static let format = 1

    private(set) var books: [String: BookAppearance] = [:]
    /// By note id.
    private(set) var stickies: [String: Sticky] = [:]
    /// A binder's icon color, by path. Binders have no symbol of their own.
    private(set) var binderColors: [String: String] = [:]
    /// The saved order of the binders and books inside each folder ("" is the library), first to last.
    private(set) var order: [String: [String]] = [:]

    init() {}

    /// A damaged or newer file gives plain books.
    init(text: String) {
        self = (try? LibraryDetails(reading: text)) ?? LibraryDetails()
    }

    /// As `init(text:)`, but a damaged or newer file is an error.
    init(reading text: String) throws {
        let file = try Self.object(text)
        for (id, value) in file["stickies"] as? [String: Any] ?? [:] {
            guard let entry = value as? [String: Any], entry["type"] as? String == "sticky" else { continue }
            stickies[id] = Sticky(tint: entry["tint"] as? String)
        }
        for (path, value) in file["binders"] as? [String: Any] ?? [:] {
            if let color = (value as? [String: Any])?["color"] as? String { binderColors[path] = color }
        }
        for (parent, value) in file["order"] as? [String: Any] ?? [:] {
            if let names = value as? [String] { order[parent] = names }
        }
        let stored = file["books"] as? [String: Any] ?? [:]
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

    /// `names` (the folders directly inside `parent`) in the saved order; the ones not saved come after, A to Z.
    func ordered(_ names: [String], in parent: String) -> [String] {
        let saved = order[parent] ?? []
        let known = saved.filter(names.contains)
        let rest = names.filter { !saved.contains($0) }.sorted {
            $0.localizedStandardCompare($1) == .orderedAscending
        }
        return known + rest
    }

    /// `text` with a binder's color set (nil is Automatic).
    static func text(_ text: String, binderColor color: String?, binder path: String) throws -> String {
        var file = try object(text)
        if file["binders"] != nil, !(file["binders"] is [String: Any]) { throw Unwritable() }
        var binders = file["binders"] as? [String: Any] ?? [:]
        if binders[path] != nil, !(binders[path] is [String: Any]) { throw Unwritable() }
        var entry = binders[path] as? [String: Any] ?? [:]
        let old = entry
        entry["color"] = color
        if NSDictionary(dictionary: old).isEqual(to: entry) { return text }
        binders[path] = entry.isEmpty ? nil : entry
        file["binders"] = binders
        return try write(file)
    }

    /// `text` with the order of the folders inside `parent` set.
    static func text(_ text: String, order names: [String], in parent: String) throws -> String {
        var file = try object(text)
        if file["order"] != nil, !(file["order"] is [String: Any]) { throw Unwritable() }
        var order = file["order"] as? [String: Any] ?? [:]
        if order[parent] as? [String] == names { return text }
        order[parent] = names
        file["order"] = order
        return try write(file)
    }

    /// The file is damaged or from a newer version, so it is left as it is.
    struct Unwritable: Error {}

    static func object(_ text: String) throws -> [String: Any] {
        // Only a missing or empty file is new. Anything else that is not the file we know is left alone.
        if text.isEmpty { return ["format": format] }
        guard let file = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any],
            let version = file["format"] as? Int, version <= format
        else { throw Unwritable() }
        return file
    }

    /// `text` with one book's appearance changed. The same text when there is nothing to change. With `was`, only what differs
    /// from it is written, so a value another window changed meanwhile, or one this app cannot read (a `color` that is not
    /// text), stays as the file has it. Without it, both the symbol and the color are written.
    static func text(
        _ text: String, setting look: BookAppearance, was: BookAppearance? = nil, book path: String
    ) throws -> String {
        var file = try object(text)
        if file["books"] != nil, !(file["books"] is [String: Any]) { throw Unwritable() }
        var books = file["books"] as? [String: Any] ?? [:]
        let key = books.keys.sorted().first { (books[$0] as? [String: Any])?["path"] as? String == path }
        if was == nil, LibraryDetails(text: text)[path] == look { return text }
        var entry = key.flatMap { books[$0] as? [String: Any] } ?? ["path": path]
        let old = entry
        if was == nil || was?.symbol != look.symbol { entry["symbol"] = look.symbol }
        if was == nil || was?.color != look.color { entry["color"] = look.color }
        if NSDictionary(dictionary: old).isEqual(to: entry) { return text }
        books[key ?? UUID().uuidString.lowercased()] = entry
        file["books"] = books
        return try write(file)
    }

    /// `text` with a note marked as a sticky or not. The paper stays with the note either way, so converting back
    /// finds it again.
    static func text(_ text: String, sticky: Bool, note id: String) throws -> String {
        try change(text, note: id) { entry in
            // A kind of entry this app does not know is not its to take over or remove.
            let kind = entry["type"]
            if let kind, kind as? String != "sticky" { return false }
            entry["type"] = sticky ? "sticky" : nil
            return true
        }
    }

    /// Fills in what each sticky inherits, for drawing.
    mutating func inherit(_ paper: (String) -> UInt32?) {
        for id in stickies.keys { stickies[id]?.inherited = paper(id) }
    }

    /// Nil removes the choice, so the paper follows the writing palette again.
    static func text(_ text: String, tint: String?, note id: String) throws -> String {
        try change(text, note: id) { entry in
            entry["tint"] = tint
            return true
        }
    }

    /// `text` with a note's entry under its new id. The same text when it has none, or the new id already has one.
    static func text(_ text: String, moving old: String, to new: String) throws -> String {
        var file = try object(text)
        if file["stickies"] != nil, !(file["stickies"] is [String: Any]) { throw Unwritable() }
        guard var stickies = file["stickies"] as? [String: Any], let entry = stickies[old],
            stickies[new] == nil
        else { return text }
        stickies[old] = nil
        stickies[new] = entry
        file["stickies"] = stickies
        return try write(file)
    }

    /// `edit` says false when the entry is not ours to change: the file is then left as it is.
    private static func change(_ text: String, note id: String, _ edit: (inout [String: Any]) -> Bool) throws
        -> String
    {
        var file = try object(text)
        if file["stickies"] != nil, !(file["stickies"] is [String: Any]) { throw Unwritable() }
        var stickies = file["stickies"] as? [String: Any] ?? [:]
        if stickies[id] != nil, !(stickies[id] is [String: Any]) { throw Unwritable() }
        let old = stickies[id] as? [String: Any] ?? [:]
        var entry = old
        guard edit(&entry) else { throw Unwritable() }
        if NSDictionary(dictionary: old).isEqual(to: entry) { return text }
        stickies[id] = entry
        file["stickies"] = stickies
        return try write(file)
    }

    static func write(_ file: [String: Any]) throws -> String {
        let data = try JSONSerialization.data(
            withJSONObject: file, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        return String(decoding: data, as: UTF8.self) + "\n"
    }
}
