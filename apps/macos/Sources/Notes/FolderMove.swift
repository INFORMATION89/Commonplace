import Foundation

/// Library-relative folder paths, and what moving one folder does to the paths around it.
enum FolderPaths {
    static func parent(_ path: String) -> String {
        path.split(separator: "/").dropLast().joined(separator: "/")
    }

    static func name(_ path: String) -> String { path.split(separator: "/").last.map(String.init) ?? path }

    static func join(_ parent: String, _ name: String) -> String { parent.isEmpty ? name : parent + "/" + name }

    /// `path` as it reads after the folder `from` became `to`, or nil when `path` is not that folder or inside it.
    static func following(_ path: String, from: String, to: String) -> String? {
        if path == from { return to }
        guard path.hasPrefix(from + "/") else { return nil }
        return to + path.dropFirst(from.count)
    }

    /// True when `path` is the folder or inside it.
    static func isInside(_ path: String, _ folder: String) -> Bool {
        path == folder || path.hasPrefix(folder + "/")
    }
}

/// Whether a folder is there, found by listing its parent: a listing that fails says nothing either way.
enum FolderPresence: Equatable {
    case yes, no, unknown
}

extension LibraryRoles {
    /// The roles after the folder `from` became `to`: its own role and those of everything inside follow it.
    /// `clearingDestination` drops roles already at the new place (the place was free, so they belong to nothing).
    func following(from: String, to: String, clearingDestination: Bool = false) -> LibraryRoles {
        var next = LibraryRoles()
        // What stays is set first, so a stale role already at the new place never beats the folder that arrived.
        for folder in folders where FolderPaths.following(folder, from: from, to: to) == nil
            && !(clearingDestination && FolderPaths.isInside(folder, to)) {
            if let role = self[folder] { next.set(folder, role) }
        }
        for folder in folders {
            if let moved = FolderPaths.following(folder, from: from, to: to), let role = self[folder] { next.set(moved, role) }
        }
        return next
    }
}

extension LibraryDetails {
    /// `text` after the folder `from` became `to`: book entries, binder colors and saved order follow it. Applying it
    /// again to a result changes nothing, so a move that was interrupted can be finished. Anything not known stays.
    static func text(_ text: String, folderFrom from: String, to: String, clearingDestination: Bool = false) throws -> String {
        var file = try object(text)
        for key in ["books", "binders", "order"] where file[key] != nil && !(file[key] is [String: Any]) {
            throw Unwritable()
        }
        if var books = file["books"] as? [String: Any] {
            // A leftover entry for a place a moved book arrives at belongs to a folder that is gone. When the place was
            // known to be free, every leftover at or below it goes, even if the arriving folder has no entry.
            let arriving = Set(books.values.compactMap { ($0 as? [String: Any])?["path"] as? String }
                .compactMap { FolderPaths.following($0, from: from, to: to) })
            for (key, value) in books {
                guard let path = (value as? [String: Any])?["path"] as? String, FolderPaths.following(path, from: from, to: to) == nil,
                    arriving.contains(path) || (clearingDestination && FolderPaths.isInside(path, to))
                else { continue }
                books[key] = nil
            }
            for (key, value) in books {
                guard var entry = value as? [String: Any], let path = entry["path"] as? String,
                    let moved = FolderPaths.following(path, from: from, to: to)
                else { continue }
                entry["path"] = moved
                books[key] = entry
            }
            file["books"] = books
        }
        if let binders = file["binders"] as? [String: Any] {
            file["binders"] = Self.following(binders, from: from, to: to, clearing: clearingDestination)
        }
        if var order = file["order"] as? [String: Any] {
            // The lists of what is inside the moved folder travel with it.
            order = Self.following(order, from: from, to: to, clearing: clearingDestination)
            let (oldParent, newParent) = (FolderPaths.parent(from), FolderPaths.parent(to))
            let (oldName, newName) = (FolderPaths.name(from), FolderPaths.name(to))
            if oldParent == newParent, oldName != newName, var names = order[oldParent] as? [String], names.contains(oldName) {
                // A rename keeps the place in line, and a name already listed is not listed twice.
                var seen = false
                names = names.compactMap { name in
                    let renamed = name == oldName ? newName : name
                    if renamed == newName {
                        if seen { return nil }
                        seen = true
                    }
                    return renamed
                }
                order[oldParent] = names
            }
            // A move to another parent touches neither list: a name with no folder is ignored, so Undo finds its place
            // in line again, and a folder arriving under a name already listed simply takes that place.
            file["order"] = order
        }
        let next = try write(file)
        // A file that already said it keeps its own bytes.
        return NSDictionary(dictionary: (try? object(next)) ?? [:]).isEqual(to: (try? object(text)) ?? [:]) ? text : next
    }
}

extension LibraryDetails {
    /// A dictionary keyed by folder path after `from` became `to`: what moved always wins over a leftover entry already
    /// at the new place, whatever the order the dictionary is read in.
    fileprivate static func following(_ entries: [String: Any], from: String, to: String, clearing: Bool) -> [String: Any] {
        var result = entries.filter { FolderPaths.following($0.key, from: from, to: to) == nil && !FolderPaths.isInside($0.key, to) }
        for (key, value) in entries {
            if let moved = FolderPaths.following(key, from: from, to: to) { result[moved] = value }
        }
        // Entries already inside the new place that did not come from the moved folder are kept only if nothing moved there.
        for (key, value) in entries where !clearing && FolderPaths.following(key, from: from, to: to) == nil && FolderPaths.isInside(key, to) {
            if result[key] == nil && !entries.keys.contains(where: { FolderPaths.following($0, from: from, to: to) == key }) {
                result[key] = value
            }
        }
        return result
    }
}

/// The record kept while a folder move is unfinished, so that the next launch can finish it or drop it, never guess.
struct PendingMove: Codable, Equatable {
    var from: String
    var to: String

    init(from: String, to: String) { (self.from, self.to) = (from, to) }

    init?(text: String) {
        guard let value = try? JSONDecoder().decode(PendingMove.self, from: Data(text.utf8)) else { return nil }
        self = value
    }

    func text() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return String(decoding: (try? encoder.encode(self)) ?? Data(), as: UTF8.self) + "\n"
    }

    enum Verdict: Equatable {
        /// The folder moved: finish writing the labels.
        case finish
        /// The folder never moved: nothing to finish.
        case drop
        /// Both places exist or neither does: something else changed them, so nothing is done.
        case unclear
        /// A listing failed, so neither place is known: the record is kept and nothing is done.
        case unknown
    }

    func verdict(from: FolderPresence, to: FolderPresence) -> Verdict {
        switch (from, to) {
        case (.unknown, _), (_, .unknown): .unknown
        case (.no, .yes): .finish
        case (.yes, .no): .drop
        default: .unclear
        }
    }
}
