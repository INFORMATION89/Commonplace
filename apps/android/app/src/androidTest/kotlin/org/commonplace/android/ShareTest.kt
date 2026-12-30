package org.commonplace.android

import android.content.Intent
import androidx.test.ext.junit.runners.AndroidJUnit4
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.io.IOException

@RunWith(AndroidJUnit4::class)
class ShareTest {
    private val paths = testPaths()

    private fun send(type: String, text: String, subject: String? = null) = Intent(Intent.ACTION_SEND)
        .setType(type).putExtra(Intent.EXTRA_TEXT, text).putExtra(Intent.EXTRA_SUBJECT, subject)

    @Test
    fun sharedTextBecomesANewNoteAndLeavesTheOthersAlone() {
        paths.library.mkdirs()
        val other = paths.note("Page.md").apply { writeText("Mine") }
        val session = NotesSession(paths).start()
        val shared = sharedNote(send("text/plain", "https://example.com", "Page"))!!
        var made = ""

        await { session.shareIn(shared) { made = it } }

        val title = session.notes.single { it.id == made }.title
        assertTrue(title != "Page" && title.startsWith("Page"))
        assertTrue(paths.note("$title.md").bytesAsText().endsWith("---\nPage\n\nhttps://example.com\n"))
        assertTrue(other.bytesAsText() == "Mine")
        val long = "a".repeat(AppConfig.SHARED_TITLE_LENGTH - 1)
        assertTrue(sharedNote(send("text/plain", long + "\uD83D\uDE00"))!!.title == long)
        assertNull(sharedNote(send("image/png", "x")))
        assertNull(sharedNote(send("text/plain", "  ")))
    }

    @Test
    fun textSharedDuringASyncIsSavedWhenItEnds() {
        paths.library.mkdirs()
        val session = NotesSession(paths).start()
        var made = ""

        assertTrue(runBlocking(Dispatchers.Main) { session.holdWrites() })
        await { session.shareIn(Shared("Later", "kept\n")) { made = it } }
        assertTrue(made.isEmpty() && !paths.note("Later.md").exists())

        await { session.releaseWrites() }
        await { session.refresh() } // Runs after the waiting share.
        assertTrue(made.isNotEmpty())
        assertTrue(paths.note("Later.md").bytesAsText().endsWith("---\nkept\n"))
    }

    @Test
    fun textThatCannotBeSavedLeavesNoEmptyNote() {
        paths.library.mkdirs()
        NoteStore(paths).use { store ->
            val result = runCatching { store.createShared("Half", "lost\n") { _, _, _ -> throw IOException("disk full") } }

            assertTrue(result.isFailure)
            assertTrue(store.list().isEmpty() && store.listDeleted().isEmpty())
        }
    }
}
