import Foundation
@preconcurrency import PSC

/// The conflict copies a sync has already seen on disk. Until the next sync sees a copy, renaming or deleting it
/// could lose it, so it is held.
struct ConflictCopies {
    struct Seen: Codable, Hashable {
        var path: String
        var copyPath: String
        var records: Int
    }

    let file: URL

    func isHeld(_ conflict: Conflict) -> Bool {
        let seen = SyncFile.load(Set<Seen>.self, from: file) ?? []
        return !seen.contains(
            Seen(path: conflict.path, copyPath: conflict.copyPath, records: conflict.records))
    }

    func remember(_ conflicts: [Conflict]) {
        let seen = Set(conflicts.map { Seen(path: $0.path, copyPath: $0.copyPath, records: $0.records) })
        try? SyncFile.store(seen, to: file)
    }
}
