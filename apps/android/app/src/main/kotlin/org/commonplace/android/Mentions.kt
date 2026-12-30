package org.commonplace.android

import org.commonplace.core.NoteMeta

/** One row of the list a mention offers. [where] is the folder, so notes with one name can be told apart. */
internal data class MentionHit(val id: String, val title: String, val where: String)

/** The notes whose titles hold every typed word, those that start with the typed text first. */
internal fun mentionMatches(notes: List<NoteMeta>, query: String, open: String): List<MentionHit> {
    val words = query.split(Regex("\\s+")).filter { it.isNotEmpty() }
    return notes.filter { note -> note.id != open && words.all { note.title.contains(it, ignoreCase = true) } }
        .sortedByDescending { it.title.startsWith(query, ignoreCase = true) }
        .take(AppConfig.MENTION_MATCHES)
        .map { MentionHit(it.id, it.title, it.path.substringBeforeLast('/', "")) }
}

private val mentionLink = Regex("""\[((?:\\.|[^\\\]])*)\]\(commonplace:note/[0-9a-fA-F-]*(?:\)|…?$)""")
private val escaped = Regex("""&#(128197|9200|128257|9989);|\\([!-/:-@\[-`{-~])""")

/** What a list shows for a line with a mention in it: the saved words, never the address. */
internal fun mentionWords(text: String): String = mentionLink.replace(text) { link ->
    escaped.replace(link.groupValues[1]) { mark ->
        mark.groups[1]?.let { String(Character.toChars(it.value.toInt())) } ?: mark.groupValues[2]
    }
}
