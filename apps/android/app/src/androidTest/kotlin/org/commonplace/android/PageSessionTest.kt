package org.commonplace.android

import androidx.test.ext.junit.runners.AndroidJUnit4
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

/** Exercises the A2 persistence path through the real writer and Rust bindings. */
@RunWith(AndroidJUnit4::class)
class PageSessionTest {
    private val paths = testPaths()

    @Test
    fun anUnchangedMixedEndingNoteStaysByteIdentical() {
        val original = "\uFEFFone\r\ntwo\rthree\n".toByteArray()
        paths.library.mkdirs()
        val file = paths.note("Mixed.md").apply { writeBytes(original) }
        val session = NotesSession(paths, pageEditor = true).start()
        session.openTitled("Mixed")
        val open = onMain { session.open!! }
        val read = page { session.pageRead(open) }!!.first
        assertNotNull(page { session.pageSave(open, read.text) })
        await { session.pageClosed(open) }
        assertArrayEquals(original, file.readBytes())
    }

    @Test
    fun outsideEditCreatesACopyAndAFailedWriteCanBeRecovered() {
        paths.library.mkdirs()
        val file = paths.note("Trip.md").apply { writeText("Packing list") }
        val session = NotesSession(paths, pageEditor = true).start()
        session.openTitled("Trip")
        val open = onMain { session.open!! }
        assertNotNull(page { session.pageRead(open) })
        file.writeText("Outside version")
        val first = page { session.pageSave(open, "A2 edit") }
        assertTrue(first is SaveReport.Conflict)
        assertEquals("Outside version", file.readText())
        val copy = paths.note(first!!.note.meta.path)
        assertTrue(copy.readText().endsWith("A2 edit"))
        val copyBeforeFailure = copy.readBytes()

        assertTrue(paths.library.setWritable(false))
        try {
            val pending = first.note.text + "\nnew unsaved words"
            assertNull(page { session.pageSave(open, pending) })
            assertTrue(page { session.pageRecover(open, pending) })
            assertEquals(pending, paths.recovered.listFiles()!!.single().readText())
            assertArrayEquals(copyBeforeFailure, copy.readBytes())
        } finally {
            paths.library.setWritable(true)
        }
        assertEquals("Outside version", file.readText())
        assertEquals(first.note.meta.id, onMain { session.open!!.id })

        val copyId = first.note.meta.id
        await { session.pageClosed(open) }
        assertNull(page { session.pageSave(open, "stale reply") })
        await { session.openNote(copyId) }
        assertNull(page { session.pageSave(open, "prior session after reopening") })
        assertArrayEquals(copyBeforeFailure, copy.readBytes())
    }

    private fun <T> page(block: suspend () -> T): T = runBlocking {
        withTimeout(10_000) { kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.Main, block = { block() }) }
    }
}
