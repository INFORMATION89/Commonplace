import Foundation
@preconcurrency import PSC

/// One pair of files PSC recorded as a conflict, however many times it recorded it.
struct Conflict: Equatable {
    var path: String
    var copyPath: String
    var pending: Bool
    var records: Int
}

/// The conflicts the person has decided. PSC keeps listing them, so the app remembers the choice.
struct ConflictDecisions {
    private struct Decision: Codable {
        var path: String
        var copyPath: String
        var records: Int
        var fingerprint: String
    }

    let file: URL
    let library: URL

    static func recorded(_ list: [ConflictInfo]) -> [Conflict] {
        var found: [Conflict] = []
        for info in list {
            if let index = found.firstIndex(where: { $0.path == info.path && $0.copyPath == info.copyPath }) {
                found[index].pending = found[index].pending || info.pending
                found[index].records += 1
            } else {
                found.append(
                    Conflict(path: info.path, copyPath: info.copyPath, pending: info.pending, records: 1))
            }
        }
        return found
    }

    /// Those still to decide. A decision lasts only while the copy stays as it was.
    func waiting(_ conflicts: [Conflict]) -> [Conflict] {
        let decisions = load()
        return conflicts.filter { conflict in
            conflict.pending
                || !decisions.contains {
                    $0.path == conflict.path && $0.copyPath == conflict.copyPath
                        && $0.records == conflict.records && $0.fingerprint == fingerprint(conflict.copyPath)
                }
        }
    }

    func record(_ conflict: Conflict) throws {
        var decisions = load().filter { $0.path != conflict.path || $0.copyPath != conflict.copyPath }
        decisions.append(
            Decision(
                path: conflict.path, copyPath: conflict.copyPath, records: conflict.records,
                fingerprint: fingerprint(conflict.copyPath)))
        try SyncFile.store(decisions, to: file)
    }

    private func load() -> [Decision] { SyncFile.load([Decision].self, from: file) ?? [] }

    private func fingerprint(_ path: String) -> String {
        let copy = library.appending(path: path)
        guard FileManager.default.fileExists(atPath: copy.path(percentEncoded: false)) else {
            return "absent"
        }
        guard let data = try? Data(contentsOf: copy) else { return "unreadable" }
        return Digest.hex(data)
    }
}
