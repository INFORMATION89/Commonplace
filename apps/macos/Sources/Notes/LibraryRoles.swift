import Foundation

/// Explicit roles for library folders, kept in `.commonplace/roles.json`
/// beside the looks file (D-010 addendum). A folder is a binder or a book only
/// because the person said so: its depth never decides.
struct LibraryRoles: Equatable {
    enum Role: String, Codable {
        case binder
        case book
    }

    private(set) var roles: [String: Role] = [:]

    init(roles: [String: Role] = [:]) {
        self.roles = roles.filter { Self.isPlainFolder($0.key) }
    }

    subscript(folder: String) -> Role? { roles[folder] }
    func isBook(_ folder: String) -> Bool { roles[folder] == .book }

    /// Where a note in these folders belongs: the nearest book around it, else its own folder. "" is Loose Notes.
    func place(of folders: [String]) -> String {
        for end in stride(from: folders.count, through: 1, by: -1) {
            let path = folders.prefix(end).joined(separator: "/")
            if isBook(path) { return path }
        }
        return folders.joined(separator: "/")
    }

    /// The folders a person made containers, whether or not they hold notes.
    var folders: [String] { roles.keys.sorted() }

    /// Sets or clears one role. The root is Loose Notes and never a container.
    mutating func set(_ folder: String, _ role: Role?) {
        guard Self.isPlainFolder(folder) else { return }
        roles[folder] = role
    }

    /// Every folder and its parents, for a tree that keeps empty containers.
    var paths: [String] {
        var all = Set<String>()
        for folder in roles.keys {
            let parts = folder.split(separator: "/").map(String.init)
            for end in 1...parts.count { all.insert(parts.prefix(end).joined(separator: "/")) }
        }
        return all.sorted()
    }

    /// A readable folder name, or nil when it cannot be a folder.
    static func folderName(_ name: String) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != ".", trimmed != "..", !trimmed.hasPrefix("."),
            !trimmed.contains("/"), !trimmed.contains("\\"), !trimmed.contains("\0")
        else { return nil }
        return trimmed
    }

    /// A library-relative folder path with no hidden or empty part.
    static func isPlainFolder(_ folder: String) -> Bool {
        guard !folder.isEmpty else { return false }
        return folder.split(separator: "/", omittingEmptySubsequences: false).allSatisfy {
            !$0.isEmpty && $0 != "." && $0 != ".." && !$0.hasPrefix(".") && !$0.contains("\\")
                && !$0.contains("\0")
        }
    }

    /// Reads the stored roles. An empty text is no roles; a damaged entry is
    /// dropped, and a damaged file is an error the caller reports.
    init(text: String) throws {
        let stored: [String: Role]
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            stored = [:]
        } else {
            stored = try JSONDecoder().decode([String: Role].self, from: Data(text.utf8))
        }
        self.init(roles: stored)
    }

    /// The file holds more than this app understands, so rewriting it would lose some of it.
    struct Incomplete: Error {}

    /// The stored roles of a file about to be rewritten: every entry understood, or an error.
    static func whole(text: String) throws -> LibraryRoles {
        let roles = try LibraryRoles(text: text)
        if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            try JSONDecoder().decode([String: Role].self, from: Data(text.utf8)).count != roles.roles.count
        {
            throw Incomplete()
        }
        return roles
    }

    /// The file's text: one sorted key per line, so a diff shows only real changes.
    func text() throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return String(decoding: try encoder.encode(roles), as: UTF8.self) + "\n"
    }
}
