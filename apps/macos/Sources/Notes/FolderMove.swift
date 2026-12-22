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

extension LibraryRoles {
    /// The roles after the folder `from` became `to`: its own role and those of everything inside follow it.
    func following(from: String, to: String) -> LibraryRoles {
        var next = LibraryRoles()
        for folder in folders {
            guard let role = self[folder] else { continue }
            next.set(FolderPaths.following(folder, from: from, to: to) ?? folder, role)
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
            file["binders"] = Dictionary(
                binders.map { (FolderPaths.following($0.key, from: from, to: to) ?? $0.key, $0.value) },
                uniquingKeysWith: { first, _ in first })
        }
        if var order = file["order"] as? [String: Any] {
            // The lists of what is inside the moved folder travel with it.
            order = Dictionary(
                order.map { (FolderPaths.following($0.key, from: from, to: to) ?? $0.key, $0.value) },
                uniquingKeysWith: { first, _ in first })
            let (oldParent, newParent) = (FolderPaths.parent(from), FolderPaths.parent(to))
            let (oldName, newName) = (FolderPaths.name(from), FolderPaths.name(to))
            if var names = order[oldParent] as? [String], names.contains(oldName), oldName != newName || oldParent != newParent {
                if oldParent == newParent {
                    names = names.map { $0 == oldName ? newName : $0 }
                } else {
                    names.removeAll { $0 == oldName }
                }
                order[oldParent] = names
            }
            file["order"] = order
        }
        let next = try write(file)
        // A file that already said it keeps its own bytes.
        return NSDictionary(dictionary: (try? object(next)) ?? [:]).isEqual(to: (try? object(text)) ?? [:]) ? text : next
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
    }

    func verdict(fromExists: Bool, toExists: Bool) -> Verdict {
        switch (fromExists, toExists) {
        case (false, true): .finish
        case (true, false): .drop
        default: .unclear
        }
    }
}
