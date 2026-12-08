package org.commonplace.android

import android.util.AtomicFile
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.io.File
import java.io.IOException

/**
 * What the user entered to connect, plus the last sync shown. Kept in the
 * private state folder. It holds no secret: tokens stay in the Keystore store.
 */
data class SyncSettings(
    val owner: String = "",
    val repository: String = "",
    /** Empty means the repository's default branch. */
    val branch: String = "",
    val clientId: String = "",
    val deviceLabel: String = AppConfig.DEFAULT_DEVICE_LABEL,
    /** Set only by automated tests, which share a folder instead of GitHub. */
    val sharedFolder: String? = null,
    val lastSyncMillis: Long? = null,
    val lastResult: String? = null,
) {
    val isComplete: Boolean
        get() = deviceLabel.isNotBlank() &&
            (sharedFolder != null || (owner.isNotBlank() && repository.isNotBlank() && clientId.isNotBlank()))

    fun trimmed() = copy(
        owner = owner.trim(),
        repository = repository.trim(),
        branch = branch.trim(),
        clientId = clientId.trim(),
        deviceLabel = deviceLabel.trim(),
    )

    // The same names as the Windows file, so one description covers both.
    fun store(file: File) = replace(
        file,
        JSONObject()
            .put("Owner", owner)
            .put("Repository", repository)
            .put("Branch", branch)
            .put("ClientId", clientId)
            .put("DeviceLabel", deviceLabel)
            .putOpt("SharedFolder", sharedFolder)
            .putOpt("LastSync", lastSyncMillis)
            .putOpt("LastResult", lastResult)
            .toString(),
    )

    companion object {
        fun load(file: File): SyncSettings? = read(file) { text ->
            val json = JSONObject(text)
            SyncSettings(
                owner = json.optString("Owner"),
                repository = json.optString("Repository"),
                branch = json.optString("Branch"),
                clientId = json.optString("ClientId"),
                deviceLabel = json.optString("DeviceLabel").ifEmpty { AppConfig.DEFAULT_DEVICE_LABEL },
                sharedFolder = json.optString("SharedFolder").ifEmpty { null },
                lastSyncMillis = if (json.has("LastSync")) json.getLong("LastSync") else null,
                lastResult = json.optString("LastResult").ifEmpty { null },
            )
        }

        fun loadNames(file: File): Set<String> = read(file) { text ->
            val array = JSONArray(text)
            (0 until array.length()).map { array.getString(it) }.toSet()
        }.orEmpty()

        fun storeNames(file: File, names: Set<String>) = replace(file, JSONArray(names).toString())

        private fun <T> read(file: File, parse: (String) -> T): T? = try {
            if (file.isFile) parse(AtomicFile(file).readFully().decodeToString()) else null
        } catch (_: IOException) {
            null
        } catch (_: JSONException) {
            null
        }

        /** Replaces the file whole, so a crash cannot leave half of it. */
        private fun replace(file: File, text: String) {
            file.parentFile?.mkdirs()
            val target = AtomicFile(file)
            val output = target.startWrite()
            try {
                output.write(text.encodeToByteArray())
                target.finishWrite(output)
            } catch (error: IOException) {
                target.failWrite(output)
                throw error
            }
        }
    }
}
