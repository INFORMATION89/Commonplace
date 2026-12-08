package org.commonplace.android

import org.commonplace.core.DeletedNote
import org.commonplace.core.NoteContent
import org.commonplace.core.NoteMeta
import org.commonplace.core.SaveResult
import org.commonplace.core.Vault
import org.psc.android.ManagedFileCoordinator
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.text.SimpleDateFormat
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
class NoteStore(private val paths: AppPaths, vararg testSharedFolders: File) : AutoCloseable {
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
    private val vault: Vault = write { Vault.open(paths.library.path, paths.state.path) }

    fun list(): List<NoteMeta> = vault.listNotes()

    fun read(id: String): NoteContent = vault.readNote(id)

    fun create(): NoteContent = write { vault.createNote(null) }

    fun save(id: String, text: String, baseHash: String): SaveResult =
        write { vault.saveNote(id, text, baseHash) }

    fun rename(id: String, title: String): NoteMeta = write { vault.renameNote(id, title) }

    fun delete(id: String): DeletedNote = write { vault.deleteNote(id) }

    fun listDeleted(): List<DeletedNote> = vault.listDeleted()

    fun restore(deletionId: String): NoteMeta = write { vault.restoreDeleted(deletionId) }

    fun purge(deletionId: String) = write { vault.purgeDeleted(deletionId) }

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
