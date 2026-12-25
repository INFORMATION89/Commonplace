import Foundation

/// Library-relative folder paths, and what moving one folder does to the paths around it.
enum FolderPaths {
    static func parent(_ path: String) -> String {
        path.split(separator: "/").dropLast().joined(separator: "/")
    }

    static func name(_ path: String) -> String { path.split(separator: "/").last.map(String.init) ?? path }

    static func join(_ parent: String, _ name: String) -> String {
        parent.isEmpty ? name : parent + "/" + name
    }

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

/// How a folder name is spelled on the disk. The core compares names by bytes, while Swift (and a person) treat
/// "Café" written two ways as one name, so the name handed to the core is the listing's own.
enum DiskSpelling {
    enum Resolved: Equatable {
        case name(String)
        /// Two or more listed names are the same once accents and capitals are ignored: which is meant is not known.
        case ambiguous
    }

    static func resolve(_ part: String, listed: [String]) -> Resolved {
        if listed.contains(where: { Array($0.utf8) == Array(part.utf8) }) { return .name(part) }
        let like = listed.filter { $0 == part || $0.caseInsensitiveCompare(part) == .orderedSame }
        switch like.count {
        case 0: return .name(part)
        case 1: return .name(like[0])
        default: return .ambiguous
        }
    }
}

/// Whether a folder is there, found by listing its parent: a listing that fails says nothing either way.
enum FolderPresence: Equatable {
    case yes, no, unknown
}

extension LibraryRoles {
    /// The roles after the folder `from` became `to`: its own role and those of everything inside follow it.
    func following(from: String, to: String) -> LibraryRoles {
        var next = LibraryRoles()
        // What stays is set first, so a stale role already at the new place never beats the folder that arrived.
        for folder in folders where FolderPaths.following(folder, from: from, to: to) == nil {
            if let role = self[folder] { next.set(folder, role) }
        }
        for folder in folders {
            if let moved = FolderPaths.following(folder, from: from, to: to), let role = self[folder] {
                next.set(moved, role)
            }
        }
        return next
    }
}

extension LibraryDetails {
    /// `text` after the folder `from` became `to`: book entries, binder colors and saved order follow it. Applying it
    /// again to a result changes nothing, so a move that was interrupted can be finished. Anything not known stays.
    static func text(_ text: String, folderFrom from: String, to: String) throws -> String {
        var file = try object(text)
        for key in ["books", "binders", "order"] where file[key] != nil && !(file[key] is [String: Any]) {
            throw Unwritable()
        }
        if var books = file["books"] as? [String: Any] {
            // A leftover entry for a place a moved book arrives at belongs to a folder that is gone.
            let arriving = Set(
                books.values.compactMap { ($0 as? [String: Any])?["path"] as? String }
                    .compactMap { FolderPaths.following($0, from: from, to: to) })
            for (key, value) in books {
                guard let path = (value as? [String: Any])?["path"] as? String,
                    FolderPaths.following(path, from: from, to: to) == nil,
                    arriving.contains(path)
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
            file["binders"] = Self.following(binders, from: from, to: to)
        }
        if var order = file["order"] as? [String: Any] {
            // The lists of what is inside the moved folder travel with it.
            order = Self.following(order, from: from, to: to)
            let (oldParent, newParent) = (FolderPaths.parent(from), FolderPaths.parent(to))
            let (oldName, newName) = (FolderPaths.name(from), FolderPaths.name(to))
            if oldParent == newParent, oldName != newName, var names = order[oldParent] as? [String],
                names.contains(oldName)
            {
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
        return NSDictionary(dictionary: (try? object(next)) ?? [:]).isEqual(to: (try? object(text)) ?? [:])
            ? text : next
    }
}

extension LibraryDetails {
    /// `text` without any book entry, binder color or saved order at or below `folder`. Used before a folder moves
    /// there, while the place is known to be free: whatever is labelled there belongs to nothing, and removing it
    /// first means a crash between the move and its labels cannot bring it back onto the arriving folder.
    static func text(_ text: String, clearingBelow folder: String) throws -> String {
        var file = try object(text)
        for key in ["books", "binders", "order"] where file[key] != nil && !(file[key] is [String: Any]) {
            throw Unwritable()
        }
        if let books = file["books"] as? [String: Any] {
            file["books"] = books.filter { entry in
                guard let path = (entry.value as? [String: Any])?["path"] as? String else { return true }
                return !FolderPaths.isInside(path, folder)
            }
        }
        for key in ["binders", "order"] {
            if let entries = file[key] as? [String: Any] {
                file[key] = entries.filter { !FolderPaths.isInside($0.key, folder) }
            }
        }
        let next = try write(file)
        return NSDictionary(dictionary: (try? object(next)) ?? [:]).isEqual(to: (try? object(text)) ?? [:])
            ? text : next
    }

    /// A dictionary keyed by folder path after `from` became `to`: what moved always wins over a leftover entry already
    /// at the new place, whatever the order the dictionary is read in.
    fileprivate static func following(_ entries: [String: Any], from: String, to: String) -> [String: Any] {
        var result = entries.filter {
            FolderPaths.following($0.key, from: from, to: to) == nil && !FolderPaths.isInside($0.key, to)
        }
        for (key, value) in entries {
            if let moved = FolderPaths.following(key, from: from, to: to) { result[moved] = value }
        }
        // Entries already inside the new place that did not come from the moved folder are kept only if nothing moved there.
        for (key, value) in entries
        where FolderPaths.following(key, from: from, to: to) == nil && FolderPaths.isInside(key, to) {
            if result[key] == nil
                && !entries.keys.contains(where: { FolderPaths.following($0, from: from, to: to) == key })
            {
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
        guard let value = try? JSONDecoder().decode(PendingMove.self, from: Data(text.utf8)) else {
            return nil
        }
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

/// Labels kept under another spelling of a folder's name. The disk may spell a folder "Travel" while the files say
/// "travel" (after a change of capitals made outside the app). Matching is never loosened: before a move, labels that
/// belong to the folder are brought to the disk's spelling as a step of their own, and only when no separate folder
/// with the stored spelling is on the disk.
enum FolderSpelling {
    /// How `key` spells `folder` (or a folder inside it) when it differs from `folder` only in capitals or accents.
    static func stored(in key: String, forFolder folder: String) -> String? {
        let count = folder.split(separator: "/").count
        let parts = key.split(separator: "/").map(String.init)
        guard count > 0, parts.count >= count else { return nil }
        let prefix = parts.prefix(count).joined(separator: "/")
        return prefix != folder && prefix.caseInsensitiveCompare(folder) == .orderedSame ? prefix : nil
    }

    /// `key` with the folder part `stored` written as `folder`.
    static func respelled(_ key: String, stored: String, as folder: String) -> String {
        folder + key.dropFirst(stored.count)
    }
}

extension LibraryRoles {
    /// The spellings, other than the disk's own, under which a stored role names `folder` or something inside it.
    func spellings(ofFolder folder: String) -> Set<String> {
        Set(folders.compactMap { FolderSpelling.stored(in: $0, forFolder: folder) })
    }

    /// The roles with `stored` written as `folder`. A role the disk's spelling already has is not replaced, and the
    /// entry under the other spelling stays where it is.
    func respelling(_ stored: String, as folder: String) -> LibraryRoles {
        var next = self
        for key in folders where FolderPaths.isInside(key, stored) {
            let target = FolderSpelling.respelled(key, stored: stored, as: folder)
            guard next[target] == nil, let role = self[key] else { continue }
            next.set(target, role)
            next.set(key, nil)
        }
        return next
    }
}

extension LibraryDetails {
    /// The spellings, other than the disk's own, under which book entries, binder colors and saved order name `folder`.
    static func spellings(ofFolder folder: String, in text: String) throws -> Set<String> {
        let file = try object(text)
        var found = Set<String>()
        for value in (file["books"] as? [String: Any] ?? [:]).values {
            if let path = (value as? [String: Any])?["path"] as? String,
                let spelling = FolderSpelling.stored(in: path, forFolder: folder)
            {
                found.insert(spelling)
            }
        }
        for key in ["binders", "order"] {
            for path in (file[key] as? [String: Any] ?? [:]).keys {
                if let spelling = FolderSpelling.stored(in: path, forFolder: folder) {
                    found.insert(spelling)
                }
            }
        }
        return found
    }

    /// `text` with `stored` written as `folder` in book entries, binder colors and saved order. An entry the disk's
    /// spelling already has wins and the other is left where it is: nothing is thrown away.
    static func text(_ text: String, respelling stored: String, as folder: String) throws -> String {
        var file = try object(text)
        for key in ["books", "binders", "order"] where file[key] != nil && !(file[key] is [String: Any]) {
            throw Unwritable()
        }
        if var books = file["books"] as? [String: Any] {
            let taken = Set(books.values.compactMap { ($0 as? [String: Any])?["path"] as? String })
            for key in books.keys.sorted() {
                guard var entry = books[key] as? [String: Any], let path = entry["path"] as? String,
                    FolderPaths.isInside(path, stored)
                else { continue }
                let target = FolderSpelling.respelled(path, stored: stored, as: folder)
                guard !taken.contains(target) else { continue }
                entry["path"] = target
                books[key] = entry
            }
            file["books"] = books
        }
        for key in ["binders", "order"] {
            guard var entries = file[key] as? [String: Any] else { continue }
            for path in entries.keys.sorted() where FolderPaths.isInside(path, stored) {
                let target = FolderSpelling.respelled(path, stored: stored, as: folder)
                guard entries[target] == nil else { continue }
                entries[target] = entries[path]
                entries[path] = nil
            }
            file[key] = entries
        }
        // The name in its parent's saved order is written as the disk spells it, unless that name is already listed.
        if var order = file["order"] as? [String: Any], FolderPaths.name(stored) != FolderPaths.name(folder) {
            for parent in Set([FolderPaths.parent(stored), FolderPaths.parent(folder)]) {
                guard var names = order[parent] as? [String], names.contains(FolderPaths.name(stored)),
                    !names.contains(FolderPaths.name(folder))
                else { continue }
                names = names.map { $0 == FolderPaths.name(stored) ? FolderPaths.name(folder) : $0 }
                order[parent] = names
            }
            file["order"] = order
        }
        let next = try write(file)
        return NSDictionary(dictionary: (try? object(next)) ?? [:]).isEqual(to: (try? object(text)) ?? [:])
            ? text : next
    }
}
