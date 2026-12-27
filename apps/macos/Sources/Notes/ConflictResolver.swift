import CommonplaceCore
import Foundation

enum ConflictChoice { case keepBoth, keepThisDevice, keepOther }
enum ConflictResolution: Equatable { case done, changed, failed, held }

/// The two notes of a conflict, as they were when shown.
struct ConflictPair {
    var conflict: Conflict
    // PSC keeps the other device's text under the original name and puts this Mac's in the conflict copy
    // (sync contract, section 5). The screen and the resolver both go by these names.
    var thisMac: NoteContent
    var other: NoteContent
}

/// Carries out the person's choice, and only on the two files they were shown.
@MainActor struct ConflictResolver {
    let paths: AppPaths
    let store: NoteStoring

    private var decisions: ConflictDecisions {
        ConflictDecisions(file: paths.syncDecisions, library: paths.library)
    }

    /// Nil while PSC is still writing the copy, or when either file is gone.
    func open(_ conflict: Conflict) -> ConflictPair? {
        guard !conflict.pending, let original = read(conflict.path), let copy = read(conflict.copyPath) else {
            return nil
        }
        return ConflictPair(conflict: conflict, thisMac: copy, other: original)
    }

    /// Takes a conflict that cannot be shown off the list. No file changes.
    func dismiss(_ conflict: Conflict) -> ConflictResolution {
        if conflict.pending || open(conflict) != nil { return .changed }
        return record(conflict)
    }

    func apply(_ shown: ConflictPair, _ choice: ConflictChoice, held: Bool) -> ConflictResolution {
        if held { return .held }
        guard let current = open(shown.conflict), current.other.hash == shown.other.hash,
            current.thisMac.hash == shown.thisMac.hash
        else { return .changed }
        guard choice != .keepBoth else { return record(shown.conflict) }
        // Both steps or neither: a refused removal must not follow a saved original.
        guard !store.gate.isHeld,
            store.syncHold(current.thisMac.meta.path, isFolder: false, deletion: true) == nil
        else { return .held }
        do {
            if choice == .keepThisDevice {
                guard
                    case .saved = try store.save(
                        current.other.meta.id, text: current.thisMac.text, baseHash: current.other.hash)
                else { return .changed }
            }
            _ = try store.delete(current.thisMac.meta.id)
        } catch {
            return .failed
        }
        return record(shown.conflict)
    }

    private func record(_ conflict: Conflict) -> ConflictResolution {
        do {
            try decisions.record(conflict)
            return .done
        } catch {
            return .failed
        }
    }

    private func read(_ path: String) -> NoteContent? {
        let listed = (try? store.search("")) ?? []
        guard
            let meta = listed.map(\.meta).first(where: {
                $0.path.caseInsensitiveCompare(path) == .orderedSame
            }),
            let note = try? store.read(meta.id), note.meta.path.caseInsensitiveCompare(path) == .orderedSame
        else { return nil }
        return note
    }
}
