package org.commonplace.android

import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.click
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToIndex
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.test.performTouchInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.commonplace.android.ui.CommonplaceTheme
import org.commonplace.android.ui.EDITOR_TAG
import org.commonplace.android.ui.LIST_TAG
import org.commonplace.android.ui.NotesApp
import org.commonplace.android.ui.SEARCH_TAG
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.time.LocalDate
import java.time.ZoneId
import java.util.UUID

@RunWith(AndroidJUnit4::class)
class ListContinuityTest {
    @get:Rule
    val screen = createComposeRule()

    private val paths = testPaths()
    private val resources = InstrumentationRegistry.getInstrumentation().targetContext.resources
    private val list get() = screen.onNodeWithTag(LIST_TAG)
    private val search get() = screen.onNodeWithTag(SEARCH_TAG)

    @Test
    fun headingsStayVisibleAfterScrollingPastTheirOriginalPosition() {
        val zone = ZoneId.systemDefault()
        val today = LocalDate.now(zone)
        val now = today.atStartOfDay(zone).toInstant().toEpochMilli()
        val yesterday = today.minusDays(1).atStartOfDay(zone).toInstant().toEpochMilli()
        val pins = List(7) { UUID.randomUUID().toString() }
        paths.note(".commonplace/pins.txt").apply {
            parentFile!!.mkdirs()
            writeText(pins.joinToString("\n", postfix = "\n"))
        }
        pins.forEachIndexed { index, id ->
            note("Pinned note $index", "---\nid: $id\n---\nSynthetic preview", yesterday)
        }
        repeat(12) { index ->
            note("Today note $index", "Synthetic preview", now)
            note("Older note $index", "Synthetic preview", yesterday)
        }
        val session = show()

        list.performScrollToIndex(6) // Within Pinned, well past the heading.
        assertHeading(R.string.pinned)
        screen.onNode(heading(R.string.pinned)).performTouchInput { click() }
        screen.waitUntil(10_000) { !onMain { session.busy } }
        screen.onNodeWithTag(EDITOR_TAG).assertDoesNotExist()
        list.performScrollToIndex(14) // Within Today.
        assertHeading(R.string.today)
        screen.onNode(heading(R.string.pinned)).assertDoesNotExist()
        list.performScrollToIndex(26) // Within Yesterday.
        assertHeading(R.string.yesterday)
        screen.onNode(heading(R.string.today)).assertDoesNotExist()
    }

    @Test
    fun returningToDeepSearchKeepsTheFolderAndFallsBackToTheNextMatch() {
        val timestamp = 1_700_000_000_000L
        repeat(24) { index ->
            note("Item $index", "Packing list\nCharger", timestamp - index * 60_000L)
        }
        note("Work/Trip", "Conference badge and charger.", timestamp - 715_000L)
        note("Family/Trip", "Picnic blanket and charger.", timestamp - 717_000L)
        show()

        search.performTextReplacement("charger")
        waitForCount(26)
        list.performScrollToIndex(13) // Results heading, twelve other matches, then Work/Trip.
        val previousPosition = scrollPosition()
        assertHeading(R.string.results)
        val work = screen.onNode(hasText("Trip") and hasText("Work"))
        val family = screen.onNode(hasText("Trip") and hasText("Family"))
        work.assertIsDisplayed()
        family.assertIsDisplayed()
        work.performClick()
        waitForText(resources.getString(R.string.state_saved))
        screen.onNodeWithTag(EDITOR_TAG).assertTextContains("Conference badge and charger.")
        screen.onNodeWithContentDescription(resources.getString(R.string.back)).performClick()

        search.assertTextContains("charger")
        assertEquals(previousPosition, scrollPosition(), 0f)
        assertHeading(R.string.results)
        work.assertIsDisplayed()
        family.assertIsDisplayed()

        work.performClick()
        waitForText(resources.getString(R.string.state_saved))
        screen.onNodeWithTag(EDITOR_TAG).performTextReplacement("Conference badge.")
        screen.onNodeWithContentDescription(resources.getString(R.string.back)).performClick()
        waitForCount(25)
        search.assertTextContains("charger")
        assertHeading(R.string.results)
        work.assertDoesNotExist()
        family.assertIsDisplayed()

        screen.onNodeWithContentDescription(resources.getString(R.string.clear_search)).performClick()
        waitForText(resources.getQuantityString(R.plurals.notes_count, 26, 26))
        screen.onNode(heading(R.string.results)).assertDoesNotExist()
    }

    private fun show(): NotesSession {
        val session = NotesSession(paths).start()
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val sync = onMain {
            SyncController(paths, session, null) { id, values -> context.getString(id, *values) }
        }
        screen.setContent { CommonplaceTheme { NotesApp(session, sync) } }
        return session
    }

    private fun note(name: String, body: String, timestamp: Long) {
        paths.note("$name.md").apply {
            parentFile!!.mkdirs()
            writeText(body)
            check(setLastModified(timestamp))
        }
    }

    private fun heading(label: Int) =
        hasText(resources.getString(label)) and SemanticsMatcher.keyIsDefined(SemanticsProperties.Heading)

    private fun assertHeading(label: Int) {
        screen.onAllNodes(heading(label)).assertCountEquals(1)
        screen.onNode(heading(label)).assertIsDisplayed()
    }

    private fun waitForCount(count: Int) = waitForText(resources.getQuantityString(R.plurals.found_count, count, count))

    private fun scrollPosition(): Float =
        list.fetchSemanticsNode().config[SemanticsProperties.VerticalScrollAxisRange].value()

    private fun waitForText(label: String) {
        screen.waitUntil(10_000) { screen.onAllNodes(hasText(label)).fetchSemanticsNodes().isNotEmpty() }
    }
}
