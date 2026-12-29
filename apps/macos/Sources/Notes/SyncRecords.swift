import Foundation

/// What automatic sync has to remember between runs (docs/specs/SYNC_CONTRACT.md section 9). One private file on this
/// Mac. It is never synced.
struct SyncState: Codable {
    struct Deleted: Codable, Equatable {
        let path: String
        let hash: String
    }

    /// True only after a complete sync with nothing changed since. Missing or unreadable means something is unsent.
    var sent: Bool?
    /// Set by the first Sync now since connecting that finished completely (9.3).
    var armed: Bool?
    var waitUntil: Date?
    /// The provider named the wait, so nothing at all is sent until it ends.
    var waitNamed: Bool?
    var failures: Int?
    /// Problems already said, so each is said once.
    var told: [String]?
    var needsSignIn: Bool?
    var deletionsWaiting: Int?
    /// Notes deleted here that a complete sync has not sent yet.
    var deleted: [Deleted]?
    /// Copies of the roles file this device's own sync made, still to be settled (9.7).
    var rolesCopies: [String]?
    /// Names this device's file of last edited dates (9.12). Made on the first sync after connecting.
    var datesDevice: String?
}

/// The private record of the last sync events (9.10 item 4): no names and no text.
struct SyncEvent: Codable, Equatable {
    enum Trigger: String, Codable {
        case syncNow, afterChange, check, leaving
    }

    let time: Date
    /// "sync", "delete", "restore" or "disconnect".
    var kind = "sync"
    var trigger: Trigger?
    var result: String?
    var uploaded: UInt64?
    var downloaded: UInt64?
    var deleted: UInt64?
    var renamed: UInt64?
    var conflicts: Int?
}

struct SyncHistory {
    let file: URL

    var events: [SyncEvent] { SyncFile.load([SyncEvent].self, from: file) ?? [] }

    func add(_ event: SyncEvent) {
        try? SyncFile.store(Array((events + [event]).suffix(AppConfig.syncHistoryLimit)), to: file)
    }
}

/// Settles two devices' changes to `.commonplace/roles.json` (9.7): this device's own changes go on top of the shared
/// ones, and where both changed the same folder the shared one stays.
enum RolesMerge {
    static func merged(base: LibraryRoles, mine: LibraryRoles, shared: LibraryRoles) -> LibraryRoles {
        var result = shared
        for folder in Set(base.roles.keys).union(mine.roles.keys)
        where mine[folder] != base[folder] && shared[folder] == base[folder] {
            result.set(folder, mine[folder])
        }
        return result
    }

    /// True for a copy PSC made of the roles file.
    static func isCopy(_ path: String) -> Bool {
        path.hasPrefix(AppConfig.appFolder + "/") && path != AppConfig.syncExtraFile
            && !EditDates.isDatesFile(path)
    }
}
