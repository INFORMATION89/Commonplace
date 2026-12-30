package org.commonplace.android

import android.content.Intent

/** Text or a link another app shared, as the title and body of a new note. */
internal data class Shared(val title: String, val body: String)

/** Null for anything but plain text with something in it: pictures and files are not taken. */
internal fun sharedNote(intent: Intent): Shared? {
    if (intent.action != Intent.ACTION_SEND || intent.type != "text/plain") return null
    val text = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()?.trim().orEmpty()
    if (text.isEmpty()) return null
    val subject = intent.getStringExtra(Intent.EXTRA_SUBJECT)?.trim().orEmpty()
    val title = subject.ifEmpty { text.lineSequence().first() }.take(AppConfig.SHARED_TITLE_LENGTH)
        .dropLastWhile(Char::isHighSurrogate).trim() // Never half an emoji: it cannot be saved.
    // A browser sends the page's name as the subject and only the address as the text.
    val body = if (subject.isEmpty() || text.startsWith(subject)) text else "$subject\n\n$text"
    return Shared(title, body + "\n")
}
