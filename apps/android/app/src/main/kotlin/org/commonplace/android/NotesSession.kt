package org.commonplace.android

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.input.TextFieldValue
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import org.commonplace.core.DeletedNote
import org.commonplace.core.NoteContent
import org.commonplace.core.NoteGroup
import org.commonplace.core.NoteMeta
import org.commonplace.core.VaultException
import java.io.File

/** [Waiting] means a sync is running and the text will be saved after it. */
enum class SaveState { Saved, Saving, Failed, Conflict, Waiting }

enum class Task { List, Open, Create, Save, Rename, Delete, Restore, Purge, Pin, Recovery, RecoveryRemove }

/** Something the user needs to be told. The screen turns it into words. */
sealed interface Notice {
    data class Failed(val task: Task, val error: Throwable) : Notice

    data class Conflict(val copyTitle: String, val copyPath: String, val originalTitle: String) : Notice

    data class OpenNoteGone(val title: String) : Notice

    data class RecoveryKept(val kept: Boolean) : Notice
}

data class OpenNote(val document: Document, val id: String, val title: String, val isNew: Boolean = false)

/**
 * The note list and the one open note. It lives as long as the app's process, so
 * turning the phone or leaving the screen cannot drop text. Call everything on
 * the main thread; files are only touched on the single writer thread.
 */
class NotesSession(
    paths: AppPaths,
    private val writerDispatcher: CoroutineDispatcher = Dispatchers.IO.limitedParallelism(1),
    starter: ((File) -> Unit)? = null,
    private val pageEditor: Boolean = false,
    testSharedFolders: List<java.io.File> = emptyList(),
) {
    private val main = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    // Never cancelled: a save that has been asked for always runs to its end.
    private val writer = CoroutineScope(SupervisorJob() + writerDispatcher)
    private val store: Deferred<NoteStore> = writer.async { NoteStore(paths, starter, testSharedFolders) }
    private val actions = Mutex()
    private var autosave: Job? = null

    private var scan: Job? = null
    var query by mutableStateOf("")
        private set
    var searching by mutableStateOf(false)
        private set
    var groups by mutableStateOf<List<NoteGroup>>(emptyList())
        private set

    /** Pinned note ids, in pin order, as the list groups them. */
    var pinned by mutableStateOf<Set<String>>(emptySet())
        private set

    /** Text kept after failed saves, newest first. */
    var recovered by mutableStateOf<List<File>>(emptyList())
        private set

    /** The kept copy being read, if any. */
    var shownRecovered by mutableStateOf<RecoveredCopy?>(null)
        private set
    var deleted by mutableStateOf<List<DeletedNote>>(emptyList())
        private set
    var open by mutableStateOf<OpenNote?>(null)
        private set
    var editor by mutableStateOf(TextFieldValue())
        private set
    var saveState by mutableStateOf(SaveState.Saved)
        private set
    var notice by mutableStateOf<Notice?>(null)
        private set

    /** The note just deleted, while the screen offers to bring it back. */
    var undoable by mutableStateOf<DeletedNote?>(null)
        private set
    var showingDeleted by mutableStateOf(false)
        private set
    var showingSync by mutableStateOf(false)
        private set

    /** A sync owns the library: nothing may be written until it ends. */
    var syncing by mutableStateOf(false)
        private set

    /** An action is running; the editor must not take new text meanwhile. */
    var busy by mutableStateOf(false)
        private set

    internal suspend fun pageRead(current: OpenNote) = pageWork(current) { current.document.reload() to runCatching { it.readLooks() }.getOrNull() }

    internal suspend fun pageSave(current: OpenNote, text: String): SaveReport? {
        val report = pageWork(current) { current.document.save(text) } ?: return null
        open = open?.copy(id = report.note.meta.id, title = report.note.meta.title, isNew = false)
        if (report is SaveReport.Conflict) {
            notice = Notice.Conflict(report.note.meta.title, report.note.meta.path, report.originalTitle)
        }
        return report
    }

    internal suspend fun pageRename(current: OpenNote, title: String): NoteContent? {
        val note = pageWork(current) {
            current.document.rename(title)
            current.document.content()
        } ?: return null
        open = open?.copy(id = note.meta.id, title = note.meta.title, isNew = false)
        return note
    }

    internal suspend fun pageLooks(current: OpenNote, text: String, hash: String) =
        pageWork(current) { it.saveLooks(text, hash) }

    internal suspend fun pageRecover(current: OpenNote, text: String): Boolean =
        pageWork(current) { it.keepRecoveryCopy(text) } != null

    internal fun pageClosed(current: OpenNote): Job = action {
        check(pageEditor)
        if (open?.document !== current.document) return@action
        open = null
        reloadList()
    }

    private suspend fun <T : Any> pageWork(current: OpenNote, block: (NoteStore) -> T): T? {
        check(pageEditor)
        if (open?.document !== current.document) return null
        return writer.async { runCatching { block(store.await()) } }.await().getOrNull()
    }

    fun dismissNotice() {
        notice = null
    }

    fun dismissUndo() {
        undoable = null
    }

    fun edit(value: TextFieldValue) {
        check(!pageEditor)
        if (open == null) return
        val changed = value.text != editor.text
        if (changed && busy) return
        editor = value
        if (!changed) return
        saveState = if (syncing) SaveState.Waiting else SaveState.Saving
        autosave?.cancel()
        autosave = main.launch {
            delay(AppConfig.AUTOSAVE_DELAY_MILLIS)
            save()
        }
    }

    /** Saves the open note's current text. Safe to call at any time. */
    fun save(): Job? {
        check(!pageEditor)
        val current = open ?: return null
        if (syncing) {
            if (!clean()) saveState = SaveState.Waiting
            return null
        }
        val snapshot = editor.text
        val result = writer.async { runCatching { current.document.save(snapshot) } }
        return main.launch { apply(current.document, snapshot, result.await()) }
    }

    /**
     * The app is being put away and may be ended without further warning. Waits
     * for the save, up to a limit; the save itself runs on even past it.
     */
    fun stop() {
        // A running sync has already been told to stop (SyncController.stop), so
        // this save is tried even if the screen has not caught up with that yet.
        check(!pageEditor)
        autosave?.cancel()
        val current = open ?: return
        val snapshot = editor.text
        val job = writer.async {
            val result = runCatching { current.document.save(snapshot) }
            val kept = if (result.isFailure) {
                runCatching { store.await().keepRecoveryCopy(snapshot) }.isSuccess
            } else {
                null
            }
            result to kept
        }
        runBlocking { withTimeoutOrNull(AppConfig.STOP_SAVE_WAIT_MILLIS) { job.join() } }
        main.launch {
            val (result, kept) = job.await()
            apply(current.document, snapshot, result)
            if (kept != null) notice = Notice.RecoveryKept(kept)
        }
    }

    /** Picks up changes made outside the app. */
    fun refresh(): Job = action {
        if (syncing) return@action // The files are still changing.
        val current = open
        if (current == null) {
            reloadList()
            if (showingDeleted) {
                reloadDeleted()
                reloadRecoveredList()
            }
            return@action
        }
        if (pageEditor || !saveNow()) return@action // The text on screen stays as it is.
        val latest = writer.async { runCatching { current.document.reload() } }.await()
        latest.onSuccess { note ->
            if (note.text != editor.text) editor = TextFieldValue(note.text)
            open = current.copy(id = note.meta.id, title = note.meta.title)
        }.onFailure { error ->
            if (error is VaultException.NotFound) {
                open = null
                notice = Notice.OpenNoteGone(current.title)
            } else {
                notice = Notice.Failed(Task.Open, error)
            }
        }
        if (open == null) reloadList()
    }

    fun openNote(id: String): Job = action {
        if (open?.id == id || !saveNow()) return@action
        perform(Task.Open) { store -> store.read(id).let { Document(store, it) to it } }
            ?.let { (document, note) -> show(document, note, cursor = 0) }
    }

    fun newNote(): Job = action {
        if (refusedBySync(Task.Create) || !saveNow()) return@action
        perform(Task.Create) { store -> store.create().let { Document(store, it) to it } }
            ?.let { (document, note) ->
                query = ""
                groups = emptyList()
                show(document, note, cursor = note.text.length, isNew = true)
            }
    }

    /** Shared text that arrived while a sync owned the library. */
    private val waitingShares = mutableListOf<Pair<Shared, (String) -> Unit>>()

    /**
     * Saves shared text as a new note, then hands its id to [show]. The open note is left to the caller.
     * During a sync the text waits for [releaseWrites].
     */
    internal fun shareIn(shared: Shared, show: (String) -> Unit): Job = action {
        if (syncing) {
            waitingShares += shared to show
            return@action
        }
        val id = perform(Task.Create) { it.createShared(shared.title, shared.body) } ?: return@action
        query = ""
        groups = emptyList()
        reloadList()
        show(id)
    }

    fun closeNote(): Job = action {
        check(!pageEditor)
        if (!saveNow()) return@action // Moving on would drop the text.
        open = null
        reloadList()
    }

    /** Set by sync: notes that must not be removed or renamed yet. */
    internal var held: (suspend (String) -> Boolean)? = null

    /** Set by sync: connected, but no sync has finished yet (D-030). */
    internal var awaitsFirstSync: (() -> Boolean)? = null

    /** Set by sync: starts "Sync now" from a message that asks for it. */
    internal var requestSync: (() -> Unit)? = null

    /** [NoteStore.mentionTarget], leaving alone a copy that sync still holds. */
    internal suspend fun mentionTarget(id: String): NoteMeta? {
        val meta = withStore { store -> store.list().firstOrNull { it.id.equals(id, ignoreCase = true) } } ?: return null
        if (!meta.hasStableId && held?.invoke(meta.path) == true) throw CopyHeldException()
        return withStore { it.mentionTarget(meta.id) }
    }

    fun syncFromNotice() {
        dismissNotice()
        requestSync?.invoke()
    }

    private suspend fun refusedAsHeld(task: Task, id: String): Boolean {
        if (awaitsFirstSync?.invoke() == true) {
            notice = Notice.Failed(task, FirstSyncException())
            return true
        }
        val check = held ?: return false
        val path = runCatching { withStore { it.read(id).meta.path } }.getOrNull()
            ?: groups.flatMap { it.notes }.firstOrNull { it.meta.id == id }?.meta?.path
            ?: return false
        if (!check(path)) return false
        notice = Notice.Failed(task, CopyHeldException())
        return true
    }

    fun rename(id: String, title: String): Job = action {
        if (refusedBySync(Task.Rename) || refusedAsHeld(Task.Rename, id)) return@action
        val current = open?.takeIf { it.id == id }
        // After a conflict the open note is the copy, not the one being renamed.
        if (current != null && (!saveNow() || open?.id != id)) return@action
        val name = perform(Task.Rename) {
            current?.document?.rename(title) ?: it.rename(id, title).title
        }
        if (name != null && current != null) open = open?.copy(title = name)
        if (open == null) reloadList()
    }

    fun delete(id: String): Job = action {
        if (refusedBySync(Task.Delete) || refusedAsHeld(Task.Delete, id)) return@action
        val current = open?.takeIf { it.id == id }
        if (current != null && (!saveNow() || open?.id != id)) return@action
        val removed = perform(Task.Delete) { current?.document?.delete() ?: it.delete(id) }
        if (removed != null) {
            if (current != null) open = null
            undoable = removed
        }
        if (open == null) reloadList()
    }

    fun showDeleted(): Job = action {
        if (!saveNow()) return@action
        open = null
        showingDeleted = true
        reloadDeleted()
        reloadRecoveredList()
    }

    fun hideDeleted(): Job = action {
        showingDeleted = false
        reloadList()
    }

    fun restore(deletionId: String): Job = action {
        if (refusedBySync(Task.Restore)) return@action
        perform(Task.Restore) { it.restore(deletionId) }
        if (showingDeleted) reloadDeleted() else if (open == null) reloadList()
    }

    fun purge(deletionId: String): Job = action {
        if (refusedBySync(Task.Purge)) return@action
        perform(Task.Purge) { it.purge(deletionId) }
        reloadDeleted()
    }

    fun showSync(): Job = action {
        if (!saveNow()) return@action
        open = null
        showingDeleted = false
        showingSync = true
    }

    fun hideSync(): Job = action {
        showingSync = false
        reloadList()
    }

    /**
     * Saves what is open, then holds every write until [releaseWrites]. False,
     * and nothing held, if the open note could not be saved.
     */
    internal suspend fun holdWrites(): Boolean {
        var held = false
        action {
            if (!saveNow()) return@action
            syncing = true
            held = true
        }.join()
        // Wait for writes already on their way, such as an autosave.
        if (held) writer.async {}.await()
        return held
    }

    /** Saves what was typed meanwhile, then reads the files again. */
    internal fun releaseWrites(): Job {
        syncing = false
        val refreshed = refresh()
        waitingShares.forEach { (shared, show) -> shareIn(shared, show) }
        waitingShares.clear()
        return refreshed
    }

    /** Runs [operation] on the writer, in turn with every note write. */
    internal suspend fun <T> withStore(operation: (NoteStore) -> T): T =
        writer.async { runCatching { operation(store.await()) } }.await().getOrThrow()

    private fun refusedBySync(task: Task): Boolean {
        if (syncing) notice = Notice.Failed(task, LibraryBusyException())
        return syncing
    }

    private fun clean() = saveState == SaveState.Saved || saveState == SaveState.Conflict

    /** Lists the text kept after failed saves. */
    fun reloadRecovered(): Job = action { reloadRecoveredList() }

    /** Reads one kept copy. Only the recovery folder is allowed. */
    fun showRecovered(file: File): Job = action {
        perform(Task.Recovery) { RecoveredCopy(it.readRecovery(file)) }?.let { shownRecovered = it }
    }

    fun hideRecovered() {
        shownRecovered = null
    }

    /** Removes one kept copy for good, after the screen confirmed it. */
    fun discardRecovered(file: File): Job = action {
        // The dialog stays open, with the notice, if the copy could not be removed.
        if (perform(Task.RecoveryRemove) { it.discardRecovery(file) } != null) shownRecovered = null
        reloadRecoveredList()
    }

    /** Pinning moves the note under Pinned; unpinning returns it to its date. */
    fun pin(id: String): Job = action {
        perform(Task.Pin) { it.pin(id) }
        reloadList()
    }

    fun unpin(id: String): Job = action {
        perform(Task.Pin) { it.unpin(id) }
        reloadList()
    }

    fun togglePin(id: String): Job = if (id in pinned) unpin(id) else pin(id)

    private fun action(block: suspend () -> Unit): Job = main.launch {
        actions.withLock {
            busy = true
            try {
                block()
            } finally {
                busy = false
            }
        }
    }

    /** Runs [operation] on the writer. Null, with a notice, if it fails. */
    private suspend fun <T : Any> perform(task: Task, operation: (NoteStore) -> T): T? =
        writer.async { runCatching { operation(store.await()) } }.await()
            .onFailure { notice = Notice.Failed(task, it) }
            .getOrNull()

    fun search(value: String): Job? {
        if (value == query || open != null || showingDeleted) return scan
        query = value
        groups = emptyList()
        return requestList(debounce = true)
    }

    // Only reads are cancellable. withContext skips cancelled work on the writer and
    // discards late replies on Main, including a previous scan for the same query.
    // Typing waits out the debounce; every search still reads every note.
    private fun requestList(debounce: Boolean = false): Job {
        scan?.cancel()
        val requested = query
        searching = true
        return main.launch {
            if (debounce) delay(AppConfig.SEARCH_DELAY_MILLIS)
            withContext(writerDispatcher) {
                runCatching {
                    val notes = store.await()
                    notes.groups(requested) to notes.listPinned().toSet()
                }
            }.onSuccess {
                groups = it.first
                pinned = it.second
            }.onFailure { notice = Notice.Failed(Task.List, it) }
            searching = false
        }.also { scan = it }
    }

    private suspend fun reloadList() = requestList().join()

    private suspend fun reloadDeleted() {
        perform(Task.List) { it.listDeleted() }?.let { deleted = it }
    }

    private suspend fun reloadRecoveredList() {
        perform(Task.Recovery) { it.recoveryCopies() }?.let { recovered = it }
    }

    /** True when the open note, if any, has nothing left unsaved. */
    private suspend fun saveNow(): Boolean {
        if (pageEditor) return open == null
        autosave?.cancel()
        val current = open ?: return true
        // While a sync runs, only leaving a note with nothing to save is safe.
        if (syncing) return clean()
        val snapshot = editor.text
        val result = writer.async { runCatching { current.document.save(snapshot) } }.await()
        apply(current.document, snapshot, result)
        return result.isSuccess
    }

    private fun show(document: Document, note: NoteContent, cursor: Int, isNew: Boolean = false) {
        scan?.cancel()
        searching = false
        if (!pageEditor) editor = TextFieldValue(note.text, TextRange(cursor))
        open = OpenNote(document, note.meta.id, note.meta.title, isNew)
        saveState = SaveState.Saved
        showingDeleted = false
        showingSync = false
    }

    private suspend fun apply(document: Document, snapshot: String, result: Result<SaveReport>) {
        val current = open?.takeIf { it.document === document } ?: return
        val report = result.getOrElse {
            if (it is LibraryBusyException) {
                saveState = SaveState.Waiting // Not an error: the text stays here.
                return
            }
            saveState = SaveState.Failed
            notice = Notice.Failed(Task.Save, it)
            return
        }
        val note = report.note
        // The core adds the `id:` line on a note's first edit. Text typed since
        // the save was asked for is never replaced; the next save carries it.
        if (editor.text == snapshot && note.text != snapshot) {
            editor = TextFieldValue(note.text, shifted(editor.selection, snapshot, note.text))
        }
        open = current.copy(id = note.meta.id, title = note.meta.title)
        when (report) {
            is SaveReport.Saved -> {
                saveState = if (editor.text == note.text) SaveState.Saved else SaveState.Saving
                if ((notice as? Notice.Failed)?.task == Task.Save) notice = null
            }
            is SaveReport.Conflict -> {
                saveState = SaveState.Conflict
                notice = Notice.Conflict(note.meta.title, note.meta.path, report.originalTitle)
            }
        }
    }

    // Keeps the cursor beside the same characters when lines appear above it.
    private fun shifted(selection: TextRange, before: String, after: String): TextRange {
        val unchanged = before.commonPrefixWith(after).length
        fun move(at: Int) =
            (if (at > unchanged) at + after.length - before.length else at).coerceIn(0, after.length)
        return TextRange(move(selection.start), move(selection.end))
    }
}

/** A kept copy of text whose note could not be written. */
data class RecoveredCopy(val text: String)
