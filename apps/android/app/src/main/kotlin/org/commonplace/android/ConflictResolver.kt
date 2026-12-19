package org.commonplace.android

import org.commonplace.core.NoteContent
import org.commonplace.core.NoteMeta
import org.commonplace.core.SaveResult
import org.commonplace.core.VaultException
import java.io.IOException

enum class ConflictChoice { KeepBoth, KeepThisDevice, KeepOther }

/**
 * [Changed]: a file changed since it was shown, so show the current texts again.
 * [Held]: the copy has not been through a second sync yet.
 */
enum class Resolution { Done, Changed, Failed, Held }

/**
 * One conflict as shown: [original] holds the shared version, [copy] holds this
 * device's version. [held]: no choice may be applied before one more sync.
 */
data class ConflictPair(
    val info: Conflict,
    val original: NoteContent,
    val copy: NoteContent,
    val held: Boolean = false,
)

/** A conflict with nothing to choose: whichever of the two files can still be read. */
data class IncompleteConflict(val info: Conflict, val original: NoteContent?, val copy: NoteContent?)

/** Applies the user's choice using ordinary saves and deletes. */
class ConflictResolver(private val paths: AppPaths, private val session: NotesSession) {
    /**
     * Both texts as they are now, or null when there is no choice to offer: a
     * file is missing or unreadable, or the copy is not written yet.
     */
    suspend fun open(conflict: Conflict): ConflictPair? = try {
        session.withStore { pair(it, conflict)?.copy(held = ConflictCopies.isHeld(paths, conflict)) }
    } catch (_: VaultException) {
        null
    } catch (_: IOException) {
        null
    }

    suspend fun remaining(conflict: Conflict): IncompleteConflict =
        IncompleteConflict(conflict, readIfThere(conflict.path), readIfThere(conflict.copyPath))

    /** Stops listing a conflict that offers no choice. Changes no file. */
    suspend fun dismiss(conflict: Conflict): Resolution {
        if (session.syncing) return Resolution.Failed
        if (conflict.pending || open(conflict) != null) return Resolution.Changed
        return try {
            session.withStore { ConflictDecisions.record(paths, conflict) }
            Resolution.Done
        } catch (_: IOException) {
            Resolution.Failed
        }
    }

    private suspend fun readIfThere(path: String): NoteContent? = try {
        session.withStore { find(it, it.list(), path) }
    } catch (_: VaultException) {
        null
    } catch (_: IOException) {
        null
    }

    suspend fun apply(shown: ConflictPair, choice: ConflictChoice): Resolution {
        if (session.syncing) return Resolution.Failed
        if (ConflictCopies.isHeld(paths, shown.info)) return Resolution.Held
        return try {
            session.withStore { store -> applyNow(store, shown, choice) }
        } catch (_: VaultException) {
            Resolution.Failed
        } catch (_: IOException) {
            Resolution.Failed
        }
    }

    private fun applyNow(store: NoteStore, shown: ConflictPair, choice: ConflictChoice): Resolution {
        val current = pair(store, shown.info)
        if (current == null ||
            current.original.hash != shown.original.hash ||
            current.copy.hash != shown.copy.hash
        ) {
            return Resolution.Changed
        }
        if (choice == ConflictChoice.KeepBoth) {
            ConflictDecisions.record(paths, shown.info)
            return Resolution.Done
        }
        // The chosen text is saved first; only then does the copy go.
        if (choice == ConflictChoice.KeepThisDevice &&
            store.save(current.original.meta.id, current.copy.text, current.original.hash) !is SaveResult.Saved
        ) {
            return Resolution.Changed
        }
        store.delete(current.copy.meta.id) // Goes to Recently Deleted.
        ConflictDecisions.record(paths, shown.info)
        return Resolution.Done
    }

    private fun pair(store: NoteStore, conflict: Conflict): ConflictPair? {
        if (conflict.pending) return null
        val listed = store.list()
        val original = find(store, listed, conflict.path) ?: return null
        val copy = find(store, listed, conflict.copyPath) ?: return null
        return ConflictPair(conflict, original, copy)
    }

    private fun find(store: NoteStore, listed: List<NoteMeta>, path: String): NoteContent? {
        val meta = listed.firstOrNull { it.path.equals(path, ignoreCase = true) } ?: return null
        val content = store.read(meta.id)
        // Two files can carry the same id line. Never act on the wrong one.
        return content.takeIf { it.meta.path == meta.path }
    }
}
