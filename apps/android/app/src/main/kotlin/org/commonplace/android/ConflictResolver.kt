package org.commonplace.android

import org.commonplace.core.NoteContent
import org.commonplace.core.NoteMeta
import org.commonplace.core.SaveResult
import org.commonplace.core.VaultException
import uniffi.psc_ffi.ConflictInfo
import java.io.IOException

enum class ConflictChoice { KeepBoth, KeepThisDevice, KeepOther }

/** [Changed]: a file changed since it was shown, so show the current texts again. */
enum class Resolution { Done, Changed, Failed }

/**
 * One conflict as shown: [original] holds the shared version, [copy] holds this
 * device's version.
 */
data class ConflictPair(val info: ConflictInfo, val original: NoteContent, val copy: NoteContent)

/** Applies the user's choice using ordinary saves and deletes. */
class ConflictResolver(private val paths: AppPaths, private val session: NotesSession) {
    /** Both texts as they are now, or null if either file is not there. */
    suspend fun open(conflict: ConflictInfo): ConflictPair? = try {
        session.withStore { pair(it, conflict) }
    } catch (_: VaultException) {
        null
    }

    suspend fun apply(shown: ConflictPair, choice: ConflictChoice): Resolution {
        if (session.syncing) return Resolution.Failed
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
            SyncSettings.storeNames(
                paths.keptConflicts,
                SyncSettings.loadNames(paths.keptConflicts) + shown.info.copyPath,
            )
            return Resolution.Done
        }
        // The chosen text is saved first; only then does the copy go.
        if (choice == ConflictChoice.KeepThisDevice &&
            store.save(current.original.meta.id, current.copy.text, current.original.hash) !is SaveResult.Saved
        ) {
            return Resolution.Changed
        }
        store.delete(current.copy.meta.id) // Goes to Recently Deleted.
        return Resolution.Done
    }

    private fun pair(store: NoteStore, conflict: ConflictInfo): ConflictPair? {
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
