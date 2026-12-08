package org.commonplace.android

import org.json.JSONArray
import org.json.JSONObject
import uniffi.psc_ffi.ConflictInfo
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException
import java.security.MessageDigest

/**
 * A conflict that still waits for the user. [path] is where the shared version
 * was, [copyPath] where this device's version was put, [pending] that PSC has
 * not written the copy yet, [records] how often PSC recorded this pair.
 */
data class Conflict(val path: String, val copyPath: String, val pending: Boolean, val records: Int)

/**
 * What the user decided, kept in the private state folder: paths and hashes,
 * never note text. PSC never clears its conflict records, so a conflict waits
 * until a decision here still matches it (D-026). Any doubt counts it.
 */
object ConflictDecisions {
    private const val ABSENT = "absent"
    private const val UNREADABLE = "unreadable"

    private data class Decision(val path: String, val copyPath: String, val records: Int, val copy: String)

    fun waiting(paths: AppPaths, records: List<ConflictInfo>): List<Conflict> {
        val decided = load(paths)
        return recorded(records)
            .filter {
                it.pending ||
                    Decision(it.path, it.copyPath, it.records, fingerprint(paths, it.copyPath)) !in decided
            }
    }

    /** Every conflict PSC recorded, decided or not. */
    fun recorded(records: List<ConflictInfo>): List<Conflict> = records
        .groupBy { it.path to it.copyPath }
        .map { (names, same) -> Conflict(names.first, names.second, same.any { it.pending }, same.size) }

    /**
     * Holds while PSC records no further conflict for these paths and the file
     * at the copy's path stays as it is now (or stays absent).
     */
    fun record(paths: AppPaths, conflict: Conflict) {
        val others = load(paths).filterNot { it.path == conflict.path && it.copyPath == conflict.copyPath }
        val decision = Decision(
            conflict.path,
            conflict.copyPath,
            conflict.records,
            fingerprint(paths, conflict.copyPath),
        )
        val array = JSONArray()
        (others + decision).forEach {
            array.put(
                JSONObject()
                    .put("Path", it.path)
                    .put("CopyPath", it.copyPath)
                    .put("Records", it.records)
                    .put("Copy", it.copy),
            )
        }
        SyncSettings.replace(paths.conflictDecisions, array.toString())
    }

    // A file that cannot be read loads as no decisions, so every conflict counts.
    private fun load(paths: AppPaths): Set<Decision> = SyncSettings.read(paths.conflictDecisions) { text ->
        val array = JSONArray(text)
        (0 until array.length()).map {
            val item = array.getJSONObject(it)
            Decision(
                item.getString("Path"),
                item.getString("CopyPath"),
                item.getInt("Records"),
                item.getString("Copy"),
            )
        }.toSet()
    }.orEmpty()

    private fun fingerprint(paths: AppPaths, name: String): String {
        val file = File(paths.library, name)
        return try {
            val digest = MessageDigest.getInstance("SHA-256")
            file.inputStream().use { input ->
                val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
                while (true) {
                    val count = input.read(buffer)
                    if (count < 0) break
                    digest.update(buffer, 0, count)
                }
            }
            digest.digest().joinToString("") { "%02x".format(it) }
        } catch (_: FileNotFoundException) {
            if (file.exists()) UNREADABLE else ABSENT
        } catch (_: IOException) {
            UNREADABLE
        }
    }
}
