package org.commonplace.android

import androidx.test.ext.junit.runners.AndroidJUnit4
import kotlinx.coroutines.asCoroutineDispatcher
import org.commonplace.core.GroupKind
import org.commonplace.core.VaultException
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.io.IOException
import java.nio.file.Files
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors

/**
 * The app's workflows against the real core, through JNA, inside the app's own
 * process: the same system-call rules apply here as when someone uses the app.
 */
@RunWith(AndroidJUnit4::class)
class SessionTest {
    private val paths = testPaths()

    private fun session() = NotesSession(paths).start()

    private fun noteFiles() = paths.library.listFiles().orEmpty().map { it.name }.sorted()

    private fun write(name: String, text: String) {
        paths.library.mkdirs()
        paths.note(name).writeBytes(text.toByteArray(Charsets.UTF_8))
    }

    @Test
    fun allNotesKeepsNonTextAndTheNormalOpenError() {
        write("Readable.md", "First line\nNext line")
        paths.note("Opaque.md").writeBytes(byteArrayOf(0xff.toByte()))
        val session = session()
        assertEquals(2, onMain { session.notes.size })
        session.openTitled("Opaque")
        assertTrue((onMain { session.notice } as Notice.Failed).error is VaultException.NotText)
        assertNull(onMain { session.open })
    }

    @Test
    fun starterSeedsOnlyAFreshLibrary() {
        var calls = 0
        val session = NotesSession(paths, starter = { folder ->
            calls++
            File(folder, "Seeded.md").writeText("seed text")
        }).start()
        assertEquals(1, calls)
        assertEquals("seed text", paths.note("Seeded.md").bytesAsText())
        assertEquals("Seeded", onMain { session.notes.single().title })

        // The library now exists, so a second starter must never run or be merged in.
        val restarted = NotesSession(paths, starter = { calls++ }).start()
        assertEquals(1, calls)
        assertEquals(1, onMain { restarted.notes.size })
    }

    @Test
    fun onlyLatestQueryWinsAndOpeningDoesNotBlockTheFirstEdit() {
        write("Camera.md", "Travel charger")
        write("Phone.md", "Wall charger")
        val executor = Executors.newSingleThreadExecutor()
        val hold = CountDownLatch(1)
        try {
            val session = NotesSession(paths, executor.asCoroutineDispatcher()).start()
            executor.execute { hold.await() }
            val last = onMain {
                session.search("wall")
                session.search("missing")
                session.search("CHARGER camera")
            }
            assertFalse(onMain { session.busy })
            hold.countDown()
            await { last }
            val hit = onMain { session.groups.single().notes.single() }
            assertEquals("Camera", hit.meta.title)
            assertEquals("Travel charger", hit.preview)
            await {
                session.search("charger")
                session.openNote(hit.meta.id)
            }
            session.type("!")
            assertEquals("Travel charger!", onMain { session.editor.text })
            await { session.closeNote() }
            assertEquals(2, onMain { session.notes.size })
        } finally {
            hold.countDown()
            executor.shutdown()
        }
    }

    @Test
    fun creationClearsSearchOnlyOnSuccess() {
        write("Camera.md", "charger")
        val session = session()
        await { session.search("charger") }
        assertTrue(paths.library.setWritable(false))
        try {
            await { session.newNote() }
            assertEquals(Task.Create, (onMain { session.notice } as Notice.Failed).task)
            assertEquals("charger", onMain { session.query })
        } finally {
            paths.library.setWritable(true)
        }
        await { session.newNote() }
        assertNotNull(onMain { session.open })
        assertEquals("", onMain { session.query })
    }

    @Test
    fun createTypeAutosaveAndRestartKeepsTheNote() {
        val session = session()
        await { session.newNote() }
        session.type("hello\nworld")
        waitFor("autosave") { paths.note("Untitled.md").bytesAsText().endsWith("---\nhello\nworld") }
        waitFor("saved state") { onMain { session.saveState == SaveState.Saved } }

        val restarted = session()
        restarted.openTitled("Untitled")
        assertEquals(paths.note("Untitled.md").bytesAsText(), onMain { restarted.editor.text })
    }

    @Test
    fun beingPutAwaySavesAtOnce() {
        val session = session()
        await { session.newNote() }
        session.type("typed just before leaving")
        onMain { session.stop() }
        // No waiting: the file must be written by the time stop() returns.
        assertTrue(paths.note("Untitled.md").bytesAsText().endsWith("typed just before leaving"))
    }

    @Test
    fun openingWritesNothingAndAnEditKeepsEveryOtherByte() {
        // A byte-order mark, all three kinds of line break, and a trailing space.
        val body = "one \r\ntwo\rthree\nfour\r\n"
        write("Mine.md", "﻿$body")
        val original = paths.note("Mine.md").readBytes()

        val session = session()
        session.openTitled("Mine")
        assertEquals(body, onMain { session.editor.text })
        await { session.closeNote() }
        assertArrayEquals(original, paths.note("Mine.md").readBytes())

        session.openTitled("Mine")
        session.type("five")
        await { session.closeNote() }
        val saved = paths.note("Mine.md").bytesAsText()
        assertTrue(saved.startsWith("﻿---\r\nid: "))
        assertTrue(saved.endsWith("\r\n---\r\n${body}five"))
    }

    @Test
    fun anOutsideChangeMakesAConflictCopy() {
        val session = session()
        await { session.newNote() }
        session.type("mine")
        write("Untitled.md", "theirs")
        onMain { session.stop() }
        waitFor("conflict") { onMain { session.saveState == SaveState.Conflict } }

        assertEquals("theirs", paths.note("Untitled.md").bytesAsText())
        val copy = noteFiles().single { it.startsWith("Untitled (conflict ") }
        assertTrue(paths.note(copy).bytesAsText().endsWith("mine"))
        val notice = onMain { session.notice } as Notice.Conflict
        assertEquals(copy, notice.copyPath)
        assertEquals(copy.removeSuffix(".md"), onMain { session.open?.title })
    }

    @Test
    fun textTypedWhileAConflictCopyIsMadeStaysWithTheCopy() {
        val executor = Executors.newSingleThreadExecutor()
        val session = NotesSession(paths, executor.asCoroutineDispatcher()).start()
        await { session.newNote() }
        session.type("mine")
        write("Untitled.md", paths.note("Untitled.md").bytesAsText() + "theirs")
        val theirs = paths.note("Untitled.md").bytesAsText()

        val hold = CountDownLatch(1)
        executor.execute { hold.await() }
        val saving = onMain { session.save() }
        session.type(" and more")
        hold.countDown()
        await { saving }
        await { session.closeNote() }

        assertEquals(theirs, paths.note("Untitled.md").bytesAsText())
        val copy = paths.note(noteFiles().single { it.startsWith("Untitled (conflict ") }).bytesAsText()
        assertTrue(copy.endsWith("mine and more"))
        fun idOf(text: String) = Regex("(?m)^id: (\\S+)").find(text)!!.groupValues[1]
        assertFalse("the copy must keep its own id", idOf(copy) == idOf(theirs))
        assertEquals(2, noteFiles().size)
        executor.shutdown()
    }

    @Test
    fun renameKeepsTheBytesAndNeverOverwrites() {
        write("First.md", "first")
        write("Second.md", "second")
        val session = session()
        val second = onMain { session.notes.single { it.title == "Second" }.id }

        await { session.rename(second, "First") }
        val failed = onMain { session.notice } as Notice.Failed
        assertTrue(failed.error is VaultException.AlreadyExists)
        assertEquals("first", paths.note("First.md").bytesAsText())
        assertEquals("second", paths.note("Second.md").bytesAsText())

        await { session.rename(second, "first") } // Differs only in letter case.
        assertEquals("second", paths.note("Second.md").bytesAsText())

        await { session.rename(second, "Third") }
        assertEquals("second", paths.note("Third.md").bytesAsText())
        assertEquals(listOf("First.md", "Third.md"), noteFiles())
    }

    @Test
    fun deleteUndoRestoreAndPermanentDelete() {
        val session = session()
        await { session.newNote() }
        session.type("keep me")
        val id = onMain { session.open!!.id }
        await { session.delete(id) }
        assertEquals(emptyList<String>(), noteFiles())
        assertNull(onMain { session.open })
        val first = onMain { session.undoable }
        assertNotNull(first)

        await { session.restore(first!!.deletionId) } // What Undo does.
        assertTrue(paths.note("Untitled.md").bytesAsText().endsWith("keep me"))
        val bytes = paths.note("Untitled.md").readBytes()

        await { session.delete(session.notes.single().id) }
        await { session.showDeleted() }
        val entry = onMain { session.deleted.single() }
        write("Untitled.md", "someone else's")
        await { session.restore(entry.deletionId) }
        val refused = onMain { session.notice } as Notice.Failed
        assertEquals(Task.Restore, refused.task)
        assertTrue(refused.error is VaultException.Conflict)
        assertEquals("someone else's", paths.note("Untitled.md").bytesAsText())
        assertEquals(entry.deletionId, onMain { session.deleted.single().deletionId })

        assertTrue(paths.note("Untitled.md").delete())
        await { session.restore(entry.deletionId) }
        assertArrayEquals(bytes, paths.note("Untitled.md").readBytes())
        assertEquals(0, onMain { session.deleted.size })

        await { session.hideDeleted() }
        await { session.delete(session.notes.single().id) }
        await { session.showDeleted() }
        await { session.purge(session.deleted.single().deletionId) }
        assertEquals(0, onMain { session.deleted.size })
        assertEquals(emptyList<String>(), noteFiles())
    }

    @Test
    fun pinningMovesTheNoteUnderPinnedAndUnpinningReturnsIt() {
        val session = session()
        await { session.newNote() }
        session.type("old")
        val older = onMain { session.open!!.id }
        await { session.rename(older, "Older") }
        await { session.newNote() }
        session.type("new")
        val newer = onMain { session.open!!.id }
        await { session.rename(newer, "Newer") }

        await { session.pin(older) }
        assertEquals(setOf(older), onMain { session.pinned })
        val pinned = onMain { session.groups.first() }
        assertEquals(GroupKind.PINNED, pinned.kind)
        assertEquals(listOf("Older"), pinned.notes.map { it.meta.title })
        assertEquals(listOf("Newer"), onMain { session.groups.last().notes.map { it.meta.title } })

        await { session.unpin(older) }
        assertEquals(emptySet<String>(), onMain { session.pinned })
        assertTrue(onMain { session.groups.none { it.kind == GroupKind.PINNED } })
        assertEquals(setOf("Older", "Newer"), onMain { session.notes.map { it.title }.toSet() })
    }

    @Test
    fun keptTextIsListedShownAndDiscarded() {
        val session = session()
        paths.recovered.mkdirs()
        val kept = File(paths.recovered, "unsaved-20260101-120000-test.md")
        kept.writeText("text that failed to save")

        await { session.reloadRecovered() }
        assertEquals(listOf(kept.name), onMain { session.recovered.map { it.name } })

        await { session.showRecovered(kept) }
        val shown = onMain { session.shownRecovered }
        assertNotNull(shown)
        assertEquals("text that failed to save", shown!!.text)

        await { session.discardRecovered(kept) }
        assertFalse(kept.exists())
        assertEquals(emptyList<File>(), onMain { session.recovered })
        assertNull(onMain { session.shownRecovered })
    }

    @Test
    fun onlyTheRecoveryFolderCanBeReadOrDiscarded() {
        val session = session()
        val outside = File(paths.root, "Outside.md")
        outside.writeText("not a recovery copy")

        await { session.showRecovered(outside) }
        assertTrue((onMain { session.notice } as Notice.Failed).error is IOException)
        assertNull(onMain { session.shownRecovered })

        await { session.discardRecovered(outside) }
        assertTrue(outside.exists())
    }

    @Test
    fun aLinkOutOfTheRecoveryFolderIsRefused() {
        val session = session()
        val outside = File(paths.root, "Outside.md")
        outside.writeText("keep me")
        paths.recovered.mkdirs()
        val link = File(paths.recovered, "evil.md")
        Files.createSymbolicLink(link.toPath(), outside.toPath())

        await { session.showRecovered(link) }
        assertTrue((onMain { session.notice } as Notice.Failed).error is IOException)
        assertNull(onMain { session.shownRecovered })

        await { session.discardRecovered(link) }
        assertTrue(outside.exists())
        assertTrue(Files.isSymbolicLink(link.toPath()))
    }

    @Test
    fun aFailedSaveKeepsTheTextAndStays() {
        val session = session()
        await { session.newNote() }
        session.type("precious")
        assertTrue(paths.library.setWritable(false))
        try {
            await { session.closeNote() }
            assertNotNull("moving on would drop the text", onMain { session.open })
            assertEquals(SaveState.Failed, onMain { session.saveState })

            onMain { session.stop() }
            waitFor("recovery notice") { onMain { session.notice is Notice.RecoveryKept } }
            assertEquals(Notice.RecoveryKept(true), onMain { session.notice })
            assertTrue(paths.recovered.listFiles()!!.any { it.bytesAsText().endsWith("precious") })
        } finally {
            paths.library.setWritable(true)
        }
        await { session.closeNote() }
        assertNull(onMain { session.open })
        assertTrue(paths.note("Untitled.md").bytesAsText().endsWith("precious"))
    }

    @Test
    fun anOutsideDeleteClosesTheNoteAndSaysSo() {
        val session = session()
        await { session.newNote() }
        assertTrue(paths.note("Untitled.md").delete())
        await { session.refresh() }
        assertNull(onMain { session.open })
        assertEquals(Notice.OpenNoteGone("Untitled"), onMain { session.notice })
    }

    @Test
    fun aLeftoverFromAnInterruptedSaveIsSetAsideNotListed() {
        write("Real.md", "real")
        write(".cp-tmp-leftover", "half written")
        val session = session()
        assertEquals(listOf("Real"), onMain { session.notes.map { it.title } })
        assertEquals("half written", java.io.File(paths.recovered, ".cp-tmp-leftover").bytesAsText())
        assertEquals(listOf("Real.md"), noteFiles())
    }
}
