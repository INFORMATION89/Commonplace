package org.commonplace.android

import androidx.compose.ui.text.input.TextFieldValue
import androidx.test.platform.app.InstrumentationRegistry
import kotlinx.coroutines.Job
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import java.io.File
import java.util.UUID

/** Synthetic notes only. Each test gets its own folder inside the test app. */
fun testPaths() = AppPaths(
    File(InstrumentationRegistry.getInstrumentation().targetContext.cacheDir, "test-${UUID.randomUUID()}"),
)

fun AppPaths.note(name: String) = File(library, name)

fun File.bytesAsText() = readBytes().toString(Charsets.UTF_8)

fun <T> onMain(block: () -> T): T {
    var result: Result<T>? = null
    InstrumentationRegistry.getInstrumentation().runOnMainSync { result = runCatching(block) }
    return result!!.getOrThrow()
}

/** Starts something on the main thread and waits for it to finish. */
fun await(block: () -> Job?) {
    val job = onMain(block)
    runBlocking { withTimeout(10_000) { job?.join() } }
}

fun waitFor(what: String, condition: () -> Boolean) {
    val end = System.currentTimeMillis() + 10_000
    while (!condition()) {
        check(System.currentTimeMillis() < end) { "Timed out waiting for $what" }
        Thread.sleep(50)
    }
}

fun NotesSession.type(more: String) = onMain { edit(TextFieldValue(editor.text + more)) }

fun NotesSession.start(): NotesSession = also { await { refresh() } }

val NotesSession.notes get() = groups.flatMap { group -> group.notes.map { it.meta } }

fun NotesSession.openTitled(title: String) = await { openNote(notes.single { it.title == title }.id) }
