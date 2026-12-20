package org.commonplace.android

import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.performScrollToIndex
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipe
import androidx.compose.ui.geometry.Offset
import androidx.test.espresso.Espresso
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import android.view.KeyEvent
import org.commonplace.core.GroupKind
import org.commonplace.android.ui.CommonplaceTheme
import org.commonplace.android.ui.EDITOR_TAG
import org.commonplace.android.ui.LIST_TAG
import org.commonplace.android.ui.NOTE_ROW_TAG
import org.commonplace.android.ui.NotesApp
import org.commonplace.android.ui.SEARCH_TAG
import org.commonplace.android.ui.RENAME_TAG
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** The screens, driven the way a person would. */
@RunWith(AndroidJUnit4::class)
class ScreenTest {
    @get:Rule
    val screen = createComposeRule()

    private val paths = testPaths()

    private fun show(): NotesSession {
        val session = NotesSession(paths).start()
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val sync = onMain {
            SyncController(paths, session, null) { id, values -> context.getString(id, *values) }
        }
        screen.setContent { CommonplaceTheme { NotesApp(session, sync) } }
        return session
    }

    private fun text(id: Int, vararg values: Any) =
        InstrumentationRegistry.getInstrumentation().targetContext.getString(id, *values)

    private fun tap(id: Int) = screen.onNodeWithText(text(id)).performClick()

    // Icons are chrome, never typed into: a keyboard still closing from the editor
    // must not swallow the tap (it made this API 37 test flaky).
    private fun tapIcon(id: Int) {
        Espresso.closeSoftKeyboard()
        screen.onNodeWithContentDescription(text(id)).performClick()
    }

    private fun waitForText(value: String) = screen.waitUntil(10_000) {
        runCatching { screen.onNodeWithText(value).assertExists() }.isSuccess
    }

    @Test
    fun clearEmptyResultsAndKeepTheNeighborWhenAnEditRemovesAMatch() {
        paths.library.mkdirs()
        repeat(30) { number ->
            paths.note("Item $number.md").apply {
                writeText("Packing list\nCharger")
                check(setLastModified(1_700_000_000_000L - number * 60_000L))
            }
        }
        val session = show()
        val field = screen.onNodeWithTag(SEARCH_TAG)
        field.performTextReplacement("missing")
        waitForText(text(R.string.no_matches))
        tapIcon(R.string.clear_search)
        waitForText("Item 0")
        field.performTextReplacement("charger")
        val resources = InstrumentationRegistry.getInstrumentation().targetContext.resources
        waitForText(resources.getQuantityString(R.plurals.found_count, 30, 30))
        screen.onNodeWithTag(LIST_TAG).performScrollToIndex(13) // section heading, then Item 0...
        screen.onNodeWithText("Item 12").performClick()
        waitForText(text(R.string.state_saved))
        screen.onNodeWithTag(EDITOR_TAG).performTextReplacement("Packing list")
        tapIcon(R.string.back)
        waitForText(resources.getQuantityString(R.plurals.found_count, 29, 29))
        field.assertTextContains("charger")
        screen.onNodeWithText("Item 13").assertIsDisplayed()
        assertTrue(onMain { session.notes.none { it.title == "Item 12" } })
    }

    /**
     * Compose's text box must hand back every character it was given, or saving
     * would change text nobody touched. This is the check that decides whether
     * Android needs the Windows app's line-ending repair.
     */
    @Test
    fun theTextBoxKeepsLineBreaksAndByteOrderMarksExactly() {
        val original = "a\r\nb\rc\nd\r\n﻿e \t\r"
        paths.library.mkdirs()
        paths.note("Odd.md").writeText(original)
        val session = show()
        screen.onNodeWithText("Odd").performClick()
        screen.waitUntil(10_000) { session.open != null }

        // Tapping puts the cursor somewhere in the text: inserted text, then real key presses.
        screen.onNodeWithTag(EDITOR_TAG).performClick()
        screen.onNodeWithTag(EDITOR_TAG).performTextInput("X")
        screen.waitForIdle()
        assertEquals(1, onMain { session.editor.text.count { it == 'X' } })
        assertEquals(original, onMain { session.editor.text.replace("X", "") })

        val keys = InstrumentationRegistry.getInstrumentation()
        keys.sendStringSync("yz")
        keys.sendKeyDownUpSync(KeyEvent.KEYCODE_DEL)
        screen.waitForIdle()
        assertEquals(original, onMain { session.editor.text.replace("X", "").replace("y", "") })

        tapIcon(R.string.back)
        screen.waitUntil(10_000) { session.open == null }
        val saved = paths.note("Odd.md").bytesAsText()
        assertTrue(saved.replace("X", "").replace("y", "").endsWith(original))
    }

    @Test
    fun createRenameDeleteUndoAndPermanentDelete() {
        show()
        tapIcon(R.string.new_note)
        waitForText(text(R.string.state_saved))
        screen.onNodeWithTag(EDITOR_TAG).performTextInput("from the screen")
        tapIcon(R.string.back)
        waitForText("Untitled")

        tapIcon(R.string.more)
        tap(R.string.rename)
        screen.onNodeWithTag(RENAME_TAG).performTextReplacement("Groceries")
        tap(R.string.ok)
        waitForText("Groceries")
        assertTrue(paths.note("Groceries.md").bytesAsText().contains("from the screen"))

        tapIcon(R.string.more)
        tap(R.string.delete)
        waitForText(text(R.string.no_notes))
        waitForText(text(R.string.undo))
        tap(R.string.undo)
        waitForText("Groceries")

        tapIcon(R.string.more)
        tap(R.string.delete)
        waitForText(text(R.string.no_notes))
        tapIcon(R.string.recently_deleted)
        waitForText("Groceries")
        tap(R.string.delete_permanently)
        screen.onNodeWithText(text(R.string.purge_message, "Groceries")).assertIsDisplayed()
        tap(R.string.cancel)
        screen.onNodeWithText("Groceries").assertIsDisplayed()
        tap(R.string.restore)
        waitForText(text(R.string.nothing_deleted))
        tapIcon(R.string.back)
        waitForText("Groceries")
        assertTrue(paths.note("Groceries.md").bytesAsText().contains("from the screen"))
    }

    @Test
    fun swipingARowPinsItAndSwipingItAgainDeletesItWithUndo() {
        val session = show()
        tapIcon(R.string.new_note)
        waitForText(text(R.string.state_saved))
        // The file gets its id on the first save; the core refuses to pin a note without one (D-006).
        screen.onNodeWithTag(EDITOR_TAG).performTextInput("pin me")
        tapIcon(R.string.back)
        screen.waitUntil(10_000) { onMain { session.open == null } }

        // Start inset from the edges, as a finger does: the system's back gesture owns them.
        screen.onNodeWithTag(NOTE_ROW_TAG).performTouchInput {
            swipe(Offset(width * 0.3f, centerY), Offset(width * 0.9f, centerY))
        }
        screen.waitUntil(10_000) { onMain { session.pinned.isNotEmpty() || session.notice != null } }
        assertTrue("notice=${onMain { session.notice }}", onMain { session.pinned.isNotEmpty() })
        screen.waitUntil(10_000) { onMain { session.groups.any { it.kind == GroupKind.PINNED } } }

        screen.onNodeWithTag(NOTE_ROW_TAG).performTouchInput {
            swipe(Offset(width * 0.7f, centerY), Offset(width * 0.1f, centerY))
        }
        waitForText(text(R.string.undo))
        tap(R.string.undo)
        screen.waitUntil(10_000) { onMain { session.notes.any { it.title == "Untitled" } } }
    }

    @Test
    fun theSyncScreenOffersToConnectAndSendsNothing() {
        show()
        tap(R.string.sync)
        waitForText(text(R.string.sync_connect_title))
        listOf(
            R.string.sync_owner,
            R.string.sync_repository,
            R.string.sync_branch,
            R.string.sync_client_id,
            R.string.sync_device_label,
            R.string.sync_new_repository,
        ).forEach { screen.onNodeWithText(text(it)).assertExists() }
        screen.onNodeWithText(text(R.string.sync_connect)).performScrollTo().performClick()
        waitForText(text(R.string.sync_fill_fields))
        assertTrue(!paths.syncSettings.exists())
        tap(R.string.back)
        waitForText(text(R.string.no_notes))
    }

    @Test
    fun restoringOntoAnOccupiedPlaceSaysWhy() {
        paths.library.mkdirs()
        paths.note("Taken.md").writeText("the old one")
        show()
        tapIcon(R.string.more)
        tap(R.string.delete)
        waitForText(text(R.string.no_notes))
        paths.note("Taken.md").writeText("the new one")
        tapIcon(R.string.recently_deleted)
        waitForText(text(R.string.restore))
        tap(R.string.restore)
        waitForText(text(R.string.error_restore_occupied))
        assertEquals("the new one", paths.note("Taken.md").bytesAsText())
    }
}
