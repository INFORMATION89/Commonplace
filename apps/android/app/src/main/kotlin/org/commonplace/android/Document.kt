package org.commonplace.android

import org.commonplace.core.DeletedNote
import org.commonplace.core.NoteContent
import org.commonplace.core.SaveResult
import org.commonplace.core.VaultException

sealed interface SaveReport {
    val note: NoteContent

    data class Saved(override val note: NoteContent) : SaveReport

    /** The file changed outside the app, so the text went to a separate note. */
    data class Conflict(override val note: NoteContent, val originalTitle: String) : SaveReport
}

/**
 * The open note as last read from or written to disk. Only the writer thread may
 * touch it: saves queued one behind another then always start from the version
 * the one before them left.
 */
class Document(private val store: NoteStore, note: NoteContent) {
    private var base = note
    private var replacedId: String? = null
    private var deleted = false

    fun save(edited: String): SaveReport {
        val text = withCurrentId(edited)
        if (deleted || text == base.text) return SaveReport.Saved(base)
        return when (val result = store.save(base.meta.id, text, base.hash)) {
            is SaveResult.Saved -> SaveReport.Saved(result.note).also { base = result.note }
            is SaveResult.Conflict -> {
                val original = base.meta
                replacedId = original.id.takeIf { original.hasStableId }
                base = result.copy
                SaveReport.Conflict(result.copy, original.title)
            }
        }
    }

    fun content() = base

    /** The title the note now has. */
    fun rename(title: String): String {
        val meta = store.rename(base.meta.id, title)
        base = NoteContent(meta, base.text, base.hash)
        return meta.title
    }

    fun delete(): DeletedNote = store.delete(base.meta.id).also { deleted = true }

    /** The file as it is now. Call only when the editor has nothing unsaved. */
    fun reload(): NoteContent {
        val latest = try {
            store.read(base.meta.id)
        } catch (gone: VaultException.NotFound) {
            // A note without an `id:` line gets a new session id when another
            // device adds one, so look for the same file before calling it gone.
            val same = store.list().firstOrNull { it.path == base.meta.path } ?: throw gone
            store.read(same.id)
        }
        base = latest
        return latest
    }

    // Text typed while a conflict copy was being made still carries the
    // original note's `id:` line. The copy must keep its own.
    private fun withCurrentId(edited: String): String {
        val old = replacedId ?: return edited
        if (edited.contains(base.meta.id, ignoreCase = true)) return edited
        val line = Regex("(?m)^(id:[ \\t]*[\"']?)${Regex.escape(old)}", RegexOption.IGNORE_CASE)
        val match = line.find(edited) ?: return edited
        return edited.replaceRange(match.range, match.groupValues[1] + base.meta.id)
    }
}
