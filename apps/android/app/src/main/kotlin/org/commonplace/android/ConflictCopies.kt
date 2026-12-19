package org.commonplace.android

import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException

/**
 * PSC does not index a new conflict copy until a later sync has seen it, so a
 * copy removed before then stays on the other devices (D-027). This keeps which
 * copies a finished sync has seen. Every other copy is held, so an absent or
 * unreadable file holds them all.
 */
object ConflictCopies {
    private data class Seen(val path: String, val copyPath: String, val records: Int)

    fun isHeld(paths: AppPaths, conflict: Conflict): Boolean =
        Seen(conflict.path, conflict.copyPath, conflict.records) !in load(paths)

    fun remember(paths: AppPaths, seen: List<Conflict>) {
        val array = JSONArray()
        seen.forEach {
            array.put(JSONObject().put("Path", it.path).put("CopyPath", it.copyPath).put("Records", it.records))
        }
        try {
            SyncSettings.replace(paths.seenCopies, array.toString())
        } catch (_: IOException) {
            // The copies stay held until a later sync can write this.
        }
    }

    private fun load(paths: AppPaths): Set<Seen> = SyncSettings.read(paths.seenCopies) { text ->
        val array = JSONArray(text)
        (0 until array.length()).map {
            val item = array.getJSONObject(it)
            Seen(item.getString("Path"), item.getString("CopyPath"), item.getInt("Records"))
        }.toSet()
    }.orEmpty()
}
