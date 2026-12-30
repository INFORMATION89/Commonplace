package org.commonplace.android

import org.commonplace.core.DeletedNote
import org.commonplace.core.NoteContent
import org.commonplace.core.NoteGroup
import org.commonplace.core.NoteHit
import org.commonplace.core.NoteMeta
import org.commonplace.core.SaveResult
import org.commonplace.core.Vault
import org.commonplace.core.VaultException
import org.commonplace.core.groupNotes
import org.psc.android.ManagedFileCoordinator
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.text.SimpleDateFormat
import java.time.ZonedDateTime
import java.util.Date
import java.util.Locale
import java.util.UUID

/** A sync holds the library. Nothing was written; try again after it. */
class LibraryBusyException : IOException("a sync is using the notes folder")

/** A conflict copy that has not been through a second sync yet (D-027). */
class CopyHeldException : IOException("this copy is still being synced")

/** Connected, but not synced yet: a removal now would come back (D-030). */
class FirstSyncException : IOException("sync once first")

/**
 * The only door to the note library. Every call that can change a file goes
 * through [write]. All calls block, so they never run on the main thread.
 *
 * [testSharedFolders] are used only by automated tests, which share a folder
 * instead of GitHub.
 */
class NoteStore(
    private val paths: AppPaths,
    starter: ((File) -> Unit)? = null,
    testSharedFolders: List<File> = emptyList(),
) : AutoCloseable {
    // Decided before init creates the folders: a starter seeds only a library that does not exist yet.
    private val starterToRun: ((File) -> Unit)? = starter?.takeIf { !paths.library.exists() }

    /** Exactly the folders PSC may ask to lock. */
    val managedDirectories: List<File> =
        listOf(paths.library, paths.pscData) + testSharedFolders.map { it.canonicalFile }

    /** The one file lock of this process, shared with PSC. */
    val files: ManagedFileCoordinator

    init {
        managedDirectories.forEach {
            if (!it.isDirectory && !it.mkdirs()) throw IOException("a data folder could not be created")
        }
        files = ManagedFileCoordinator(managedDirectories)
    }

    // Opening can move a leftover temporary file, so it counts as a write.
    private val vault: Vault = write {
        if (starterToRun != null) {
            Files.createDirectories(paths.root.toPath())
            val staging = Files.createTempDirectory(paths.root.toPath(), "starter").toFile()
            try {
                starterToRun(staging)
                // The folder init just made is empty; the seeded library takes its place.
                if (paths.library.exists() && !paths.library.delete()) {
                    throw IOException("the starter library could not be placed")
                }
                // Only the first open, on this process's single writer. Never merge fixtures into a library.
                Files.move(staging.toPath(), paths.library.toPath(), StandardCopyOption.ATOMIC_MOVE)
            } finally {
                // A failed seed or move must not leave a half library behind.
                staging.deleteRecursively()
            }
        }
        Vault.open(paths.library.path, paths.state.path)
    }

    fun groups(query: String): List<NoteGroup> {
        val now = ZonedDateTime.now()
        val millis = now.toInstant().toEpochMilli()
        val offset = now.offset.totalSeconds.toLong()
        // The core returns one Results section for a query, without an extra pin or metadata scan.
        if (query.isNotBlank()) return vault.groupedNotes(query, millis, offset)

        // Search skips unreadable text. Preserve its metadata and normal open-error path in All Notes.
        val previews = vault.searchNotes("").associate { it.meta.id to it.preview }
        val all = vault.listNotes().map { NoteHit(it, previews[it.id].orEmpty()) }
        return groupNotes(all, vault.listPinned(), millis, offset)
    }

    /** Every note's metadata, including ones whose text cannot be read. */
    fun list(): List<NoteMeta> = vault.listNotes()

    /**
     * The note a mention points at, with its `id:` line written into it first if it has none (D-141).
     * Null if no note has the id. The one write a mention makes outside the open note.
     */
    fun mentionTarget(id: String): NoteMeta? {
        val meta = list().firstOrNull { it.id.equals(id, ignoreCase = true) } ?: return null
        if (meta.hasStableId) return meta
        return write { vault.ensureId(meta.id, vault.readNote(meta.id).hash).meta }
    }

    fun readLooks() = vault.readLooks()

    fun saveLooks(text: String, hash: String) = write { vault.saveLooks(text, hash) }

    fun read(id: String): NoteContent = vault.readNote(id)

    fun create(): NoteContent = write { vault.createNote(null) }

    /**
     * A new note holding shared text. A title the library cannot use as a name falls back to the usual one.
     * If the text cannot be saved, the still empty note is removed again. [save] is replaced only by tests.
     */
    fun createShared(
        title: String,
        body: String,
        save: (String, String, String) -> Unit = { id, text, hash -> vault.saveNote(id, text, hash) },
    ): String = write {
        val note = try {
            vault.createNote(title)
        } catch (_: VaultException.InvalidName) {
            vault.createNote(null)
        }
        try {
            save(note.meta.id, note.text + body, note.hash)
        } catch (failure: Exception) {
            // Only the note made above, and only while it holds nothing but its header.
            runCatching {
                if (vault.readNote(note.meta.id).hash == note.hash) {
                    vault.purgeDeleted(vault.deleteNote(note.meta.id).deletionId)
                }
            }
            throw failure
        }
        note.meta.id
    }

    fun save(id: String, text: String, baseHash: String): SaveResult =
        write { vault.saveNote(id, text, baseHash) }

    fun rename(id: String, title: String): NoteMeta = write { vault.renameNote(id, title) }

    fun delete(id: String): DeletedNote = write { vault.deleteNote(id) }

    fun listDeleted(): List<DeletedNote> = vault.listDeleted()

    /** Pinned note ids in pin order. */
    fun listPinned(): List<String> = vault.listPinned()

    fun pin(id: String) = write { vault.pin(id) }

    fun unpin(id: String) = write { vault.unpin(id) }

    fun restore(deletionId: String): NoteMeta = write { vault.restoreDeleted(deletionId) }

    fun purge(deletionId: String) = write { vault.purgeDeleted(deletionId) }

    /** Text kept outside the library after a failed save, newest first. */
    fun recoveryCopies(): List<File> =
        paths.recovered.listFiles().orEmpty()
            .filter { it.isFile && it.extension == "md" }
            .sortedByDescending { it.name }

    /** Only a copy inside the recovery folder can be read or removed. */
    private fun checkedRecovery(file: File): File {
        val copy = file.canonicalFile
        if (copy.parentFile != paths.recovered.canonicalFile) throw IOException("not a recovery copy")
        return copy
    }

    fun readRecovery(file: File): String = checkedRecovery(file).readText()

    fun discardRecovery(file: File) {
        if (!checkedRecovery(file).delete()) throw IOException("the recovery copy could not be removed")
    }

    /** Keeps text that could not be saved to its note, outside the library. */
    fun keepRecoveryCopy(text: String): File {
        if (!paths.recovered.isDirectory && !paths.recovered.mkdirs()) {
            throw IOException("the recovery folder could not be created")
        }
        val stamp = SimpleDateFormat("yyyyMMdd-HHmmss", Locale.ROOT).format(Date())
        val file = File(paths.recovered, "unsaved-$stamp-${UUID.randomUUID()}.md")
        if (!file.createNewFile()) throw IOException("the recovery file already exists")
        FileOutputStream(file).use {
            it.write(text.toByteArray(Charsets.UTF_8))
            it.fd.sync()
        }
        return file
    }

    override fun close() = vault.close()

    private fun <T> write(operation: () -> T): T {
        val lease = files.acquire(listOf(paths.library.path)) ?: throw LibraryBusyException()
        try {
            return operation()
        } finally {
            files.release(lease)
        }
    }
}
