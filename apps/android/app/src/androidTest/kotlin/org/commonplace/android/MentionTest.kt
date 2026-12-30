package org.commonplace.android

import androidx.test.ext.junit.runners.AndroidJUnit4
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

/** Adding a mention writes only the chosen note's id line, and that id then opens the note (D-141). */
@RunWith(AndroidJUnit4::class)
class MentionTest {
    private val paths = testPaths()

    @Test
    fun aMentionedNoteGetsAnIdLineAndNothingElseAndOpensByIt() {
        paths.library.mkdirs()
        val original = "\uFEFFone\r\ntwo"
        val chosen = paths.note("Trip to Lisbon.md").apply { writeText(original) }
        val other = paths.note("Plan.md").apply { writeText("Nothing") }
        val session = NotesSession(paths, pageEditor = true).start()
        val listed = runBlocking { session.withStore { it.list() } }
        val hit = mentionMatches(listed, "lis", open = "").single()

        val target = runBlocking { session.mentionTarget(hit.id) }!!

        assertTrue(target.hasStableId)
        val written = chosen.bytesAsText()
        assertTrue(written.startsWith("\uFEFF---\r\n"))
        assertTrue(written.contains("id: ${target.id}"))
        assertTrue(written.endsWith(original.drop(1)))
        assertEquals("Nothing", other.bytesAsText())
        // Choosing it again writes nothing.
        runBlocking { session.mentionTarget(target.id) }
        assertEquals(written, chosen.bytesAsText())

        await { session.openNote(target.id) }
        assertEquals("Trip to Lisbon", onMain { session.open!!.title })
        assertEquals("See Trip 📅 [x]", mentionWords("See [Trip &#128197; \\[x\\]](commonplace:note/${target.id})"))
    }
}
