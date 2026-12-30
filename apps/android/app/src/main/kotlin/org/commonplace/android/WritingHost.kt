package org.commonplace.android

import android.content.Context
import android.view.KeyEvent
import android.view.inputmethod.InputMethodManager
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import org.commonplace.core.LooksSave
import org.commonplace.core.NoteMeta
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

internal fun json(vararg values: Pair<String, Any?>) = JSONObject().apply {
    for ((name, value) in values) put(name, value ?: JSONObject.NULL)
}

internal class WritingHost(
    private val context: Context,
    private val notes: NotesSession,
    private val scope: CoroutineScope,
) {
    private data class Session(val token: String, val note: OpenNote, var looksHash: String?, val initialWasEmpty: Boolean, var pageId: String) {
        var reported = 0L
        var clean = 0L
        var titleEvents = 0L
        var acknowledgedTitleEvents = 0L
        var pendingLooks: String? = null
        var failedText: String? = null
        fun args() = json("session" to token)
    }

    private val operations = Mutex()
    private var idleSave: Job? = null
    private var maxWait: Job? = null
    private var active: Session? = null
    private var ready = false
    private var recovering = false
    private var startup: Job? = null
    private val places = mutableMapOf<String, JSONObject>()

    var page by mutableStateOf<EditorPage?>(null)
        private set
    var opened by mutableStateOf(false)
        private set
    var progress by mutableStateOf(SaveState.Saved)
        private set
    var problem by mutableStateOf<Int?>(null)
        private set
    var commands by mutableStateOf(JSONObject())
        private set
    var source by mutableStateOf(false)
        private set
    var selection by mutableStateOf<JSONObject?>(null)
        private set
    var floating by mutableStateOf(false)

    /** The list of a mention while the page holds it open, and the row it has picked. */
    var mentions by mutableStateOf<List<MentionHit>?>(null)
        private set
    var mentionIndex by mutableStateOf(0)
        private set

    /** Where the tapped mention of a note that is not there stands, while its choices are offered. */
    var missing by mutableStateOf<Int?>(null)
        private set

    /** The library's listing while a list of matches is being narrowed. */
    private var listed: List<NoteMeta> = emptyList()

    fun ensureOpen() = scope.launch {
        operations.withLock {
            if (active != null || problem != null) return@withLock
            if (page == null) {
                val view = EditorPage(context, ::event, ::lost)
                page = view
                if (view.start()) {
                    startup = scope.launch {
                        delay(EditorPage.replyTimeout)
                        if (page === view && !ready) lost(view)
                    }
                } else lost(view)
            } else if (ready) openLocked()
        }
    }

    private suspend fun openLocked() {
        val note = notes.open ?: return
        val view = page ?: return
        if (active != null) return
        val (content, looks) = notes.pageRead(note) ?: run {
            problem = R.string.writing_unavailable
            return
        }
        val current = Session(UUID.randomUUID().toString(), note, looks?.hash, content.text.isEmpty(), content.meta.id)
        active = current
        val result = view.call("open", json(
            "session" to current.token, "id" to content.meta.id, "title" to content.meta.title,
            "text" to content.text, "hash" to content.hash, "looks" to looks?.text,
            "place" to places[content.meta.id], "mentions" to true,
        )) as? JSONObject
        if (page !== view || result?.optString("session") != current.token || result.optLong("revision", -1) != 0L) {
            if (page === view) lost(view)
            return
        }
        opened = true
        progress = SaveState.Saved
        if (recovering) {
            recovering = false
            problem = R.string.writing_reopened
        }
        if (note.isNew && page === view) {
            view.call("focus")
            view.view.requestFocus()
            context.getSystemService(InputMethodManager::class.java).showSoftInput(view.view, 0)
        }
    }

    private fun event(from: EditorPage, event: JSONObject) {
        if (from !== page) return
        val current = active
        when (event.optString("type")) {
            "ready" -> {
                if (ready || event.optJSONArray("notes")?.length() != 0) return
                ready = true
                startup?.cancel()
                ensureOpen()
            }
            "state" -> if (current != null) event.optJSONObject("state")?.let { state ->
                state.optJSONObject("commands")?.let { commands = it }
                state.optJSONObject("flags")?.let { source = it.optBoolean("source") }
            }
            "tools" -> if (current != null) selection = event.optJSONObject("rect")
            "asset" -> if (current != null) problem = R.string.writing_attachment
            "slash" -> if (current != null) {
                val items = event.optJSONArray("items")
                // The page's command list stays off on Android; only a mention's list is drawn.
                mentions = if (!event.optBoolean("mention") || items == null) null else List(items.length()) {
                    val item = items.getJSONObject(it)
                    MentionHit(item.optString("id"), item.optString("title"), item.optString("where"))
                }
                mentionIndex = event.optInt("index")
            }
            "context" -> if (current != null && event.optString("mention") == "missing") {
                missing = (event.opt("link") as? Number)?.toInt()
            }
            else -> {
                if (current == null || event.optString("session") != current.token) return
                when (event.optString("type")) {
                    "changed" -> {
                        val revision = event.revision() ?: return
                        if (revision <= current.reported) return
                        current.reported = revision
                        schedule()
                    }
                    "title" -> {
                        if (event.opt("title") !is String) return
                        current.titleEvents++
                        schedule()
                    }
                    "looks" -> schedule()
                    "find" -> mentionReply(current, from) { find(current, from, event) }
                    "mention" -> mentionReply(current, from) { mention(current, from, event) }
                    "titles" -> mentionReply(current, from) { titles(current, from, event) }
                    "openNote" -> openMentioned(current, event)
                    "attach" -> {
                        val request = event.opt("request") as? Number ?: return
                        scope.launch {
                            if (active === current && page === from) from.call("attached",
                                json("request" to request, "message" to context.getString(R.string.writing_attachment)))
                        }
                    }
                }
            }
        }
    }

    /** Runs one answer about mentions in turn with saves, and only while the page that asked is still up. */
    private fun mentionReply(current: Session, from: EditorPage, answer: suspend () -> Unit) = scope.launch {
        operations.withLock {
            if (active !== current || page !== from) return@withLock
            runCatching { answer() }.onFailure { problem = R.string.mention_failed }
        }
    }

    private suspend fun find(current: Session, from: EditorPage, event: JSONObject) {
        val query = event.optString("query")
        // Read once as the list opens, not at each letter.
        if (query.isEmpty() || listed.isEmpty()) listed = notes.withStore { it.list() }
        val found = mentionMatches(listed, query, current.pageId)
        from.call("found", current.args().put("request", event.opt("request")).put("notes", JSONArray(
            found.map { json("id" to it.id, "title" to it.title, "where" to it.where) },
        )))
    }

    /** The page is told to insert only once the chosen note has an id of its own. */
    private suspend fun mention(current: Session, from: EditorPage, event: JSONObject) {
        val target = notes.mentionTarget(event.optString("id"))
        if (target == null || !target.hasStableId) {
            problem = if (target == null) R.string.mention_missing else R.string.mention_no_id
            return
        }
        if (active !== current || page !== from || target.id == current.pageId) return
        from.call("mentioned", current.args().put("request", event.opt("request"))
            .put("id", target.id).put("title", target.title))
    }

    private suspend fun titles(current: Session, from: EditorPage, event: JSONObject) {
        val ids = event.optJSONArray("ids") ?: return
        val all = notes.withStore { it.list() }
        val titles = JSONObject()
        for (index in 0 until ids.length()) {
            val id = ids.optString(index)
            titles.put(id, all.firstOrNull { it.id.equals(id, ignoreCase = true) }?.title ?: JSONObject.NULL)
        }
        from.call("titles", current.args().put("titles", titles))
    }

    /** Saves and leaves this note, then opens the one mentioned. A save that fails keeps this one open. */
    private fun openMentioned(current: Session, event: JSONObject) = scope.launch {
        val id = event.opt("id") as? String
        val name = event.opt("name") as? String
        val found = runCatching { notes.withStore { it.list() } }.getOrNull()?.filter {
            if (id != null) it.id.equals(id, ignoreCase = true) else it.title.equals(name, ignoreCase = true)
        } ?: return@launch
        if (active !== current) return@launch
        val target = found.firstOrNull()
        if (target == null || (id == null && found.size > 1)) {
            problem = when {
                id != null -> R.string.mention_missing
                found.isEmpty() -> R.string.mention_none_named
                else -> R.string.mention_many_named
            }
            return@launch
        }
        if (target.id == current.pageId) return@launch
        back().join()
        if (notes.open == null) notes.openNote(target.id)
    }

    fun chooseMention(index: Int) {
        val view = page ?: return
        scope.launch { view.call("slashChoose", json("index" to index)) }
    }

    /** Escape is the page's own way to close its list. */
    fun dismissMentions() {
        mentions = null
        val view = page?.view ?: return
        for (action in listOf(KeyEvent.ACTION_DOWN, KeyEvent.ACTION_UP)) {
            view.dispatchKeyEvent(KeyEvent(action, KeyEvent.KEYCODE_ESCAPE))
        }
    }

    /** "choose" another note for the missing mention, or "remove" the link and keep its words. */
    fun missingMention(action: String?) {
        val position = missing ?: return
        missing = null
        val view = page ?: return
        if (action == null) return
        scope.launch {
            view.view.requestFocus()
            view.call("linkAction", json("action" to action, "position" to position))
            if (action == "choose") {
                context.getSystemService(InputMethodManager::class.java).showSoftInput(view.view, 0)
            }
        }
    }

    private fun JSONObject.revision(): Long? {
        val number = opt("revision") as? Number ?: return null
        return number.toLong().takeIf { it >= 0 && it.toDouble() == number.toDouble() }
    }

    private fun schedule() {
        progress = SaveState.Saving
        idleSave?.cancel()
        idleSave = scope.launch {
            delay(AppConfig.AUTOSAVE_DELAY_MILLIS)
            save()
        }
        if (maxWait?.isActive != true) maxWait = scope.launch {
            delay(maximumSaveDelay)
            save()
        }
    }

    fun save(background: Boolean = false) = scope.launch {
        operations.withLock {
            val current = active ?: return@withLock
            val view = page ?: return@withLock
            if (!opened) return@withLock
            if (saveLocked(current, view) == null && background && current.failedText != null) {
                problem = if (keepFailed(current)) R.string.writing_snapshot_kept else R.string.writing_save_failed
            }
        }
    }

    /** Returns the exact revision and title which the page may now leave. */
    private suspend fun saveLocked(current: Session, view: EditorPage): JSONObject? {
        idleSave?.cancel()
        maxWait?.cancel()
        val taken = view.call("take", current.args()) as? JSONObject
        val revision = taken?.revision()
        val text = taken?.opt("text") as? String
        if (active !== current || page !== view) return null
        if (revision == null || revision < current.clean || text == null ||
            taken.optString("session") != current.token ||
            (revision == 0L && text.isEmpty() && !current.initialWasEmpty)) return fail()

        val titleEvent = current.titleEvents
        val requestedTitle = taken.opt("title") as? String
        (taken.opt("looks") as? String)?.let { current.pendingLooks = it }
        current.failedText = text
        val saved = notes.pageSave(current.note, text) ?: return fail()
        current.failedText = null
        var result = saved.note
        if (page !== view || active !== current) return null
        if (result.meta.id != current.pageId || saved is SaveReport.Conflict) {
            if (view.call("adopt", identity(current, result)) != true) return fail()
            current.pageId = result.meta.id
        }
        val ack = identity(current, result).put("revision", revision)
        if (result.text != text) ack.put("text", result.text)
        if (view.call("saved", ack) != true) return fail()
        current.clean = revision

        if (requestedTitle != null && requestedTitle != result.meta.title) {
            result = notes.pageRename(current.note, requestedTitle) ?: return fail()
            if (view.call("adopt", identity(current, result)) != true) return fail()
        }
        current.acknowledgedTitleEvents = titleEvent
        current.pendingLooks?.let { pending ->
            val hash = current.looksHash
            if (hash != null) {
                when (val write = notes.pageLooks(current.note, pending, hash)) {
                    is LooksSave.Saved -> {
                        current.looksHash = write.file.hash
                        current.pendingLooks = null
                    }
                    is LooksSave.Changed -> {
                        current.looksHash = null
                        current.pendingLooks = null
                        problem = R.string.writing_appearance_changed
                    }
                    null -> problem = R.string.writing_appearance_changed
                }
            } else {
                current.pendingLooks = null
                problem = R.string.writing_appearance_changed
            }
        }
        taken.optJSONObject("place")?.let { places[result.meta.id] = it }
        if (problem == R.string.writing_save_failed || problem == R.string.writing_snapshot_kept) problem = null
        progress = when {
            current.reported > current.clean || current.titleEvents > current.acknowledgedTitleEvents -> SaveState.Saving
            saved is SaveReport.Conflict -> SaveState.Conflict
            else -> SaveState.Saved
        }
        return json("session" to current.token, "revision" to revision, "title" to result.meta.title)
    }

    private fun identity(current: Session, note: org.commonplace.core.NoteContent) =
        json("session" to current.token, "id" to note.meta.id, "title" to note.meta.title, "hash" to note.hash)

    private fun fail(): Nothing? {
        progress = SaveState.Failed
        problem = R.string.writing_save_failed
        return null
    }

    fun back() = scope.launch {
        operations.withLock {
            val current = active
            val view = page
            if (current == null || view == null) {
                if (current != null || problem == R.string.writing_recovery_failed) return@withLock
                notes.open?.let { notes.pageClosed(it).join() }
                problem = null
                return@withLock
            }
            repeat(leaveAttempts) {
                val leaving = saveLocked(current, view) ?: return@withLock
                when (val result = view.call("close", current.args().put("leaving", leaving))) {
                    true -> {
                        active = null
                        opened = false
                        selection = null
                        commands = JSONObject()
                        mentions = null
                        missing = null
                        problem = null
                        notes.pageClosed(current.note).join()
                        return@withLock
                    }
                    is JSONObject -> if (!result.optBoolean("behind")) {
                        fail()
                        return@withLock
                    }
                    else -> {
                        fail()
                        return@withLock
                    }
                }
            }
            fail()
        }
    }

    fun run(command: String) {
        val current = active ?: return
        val view = page ?: return
        if (!opened) return
        scope.launch {
            if (active === current && page === view) view.call("run", json("id" to command))
        }
    }

    fun retry() {
        if (page != null) {
            if (opened) save()
            else {
                page?.dispose()
                page = null
                ready = false
                active = null
                problem = null
                ensureOpen()
            }
        } else scope.launch {
            operations.withLock {
                val current = active
                if (current != null) {
                    if (problem != R.string.writing_recovery_failed || !keepFailed(current)) return@withLock
                    active = null
                    recovering = true
                }
                problem = null
                ensureOpen()
            }
        }
    }

    fun dismissProblem() {
        if (opened && progress != SaveState.Failed) problem = null
    }

    private suspend fun keepFailed(current: Session): Boolean {
        val text = current.failedText ?: return true
        if (!notes.pageRecover(current.note, text)) return false
        current.failedText = null
        return true
    }

    private fun lost(view: EditorPage) {
        if (page !== view) return
        val wasOpen = opened
        page = null
        opened = false
        ready = false
        selection = null
        commands = JSONObject()
        mentions = null
        missing = null
        problem = if (wasOpen) R.string.writing_reopened else R.string.writing_unavailable
        scope.launch {
            view.dispose()
            operations.withLock {
                val current = active
                if (current != null && !keepFailed(current)) {
                    problem = R.string.writing_recovery_failed
                    return@withLock
                }
                active = null
                if (wasOpen) {
                    problem = null
                    recovering = true
                    ensureOpen()
                }
            }
        }
    }

    fun dispose() {
        page?.dispose()
        page = null
    }

    private companion object {
        const val maximumSaveDelay = 5_000L
        const val leaveAttempts = 4
    }
}
