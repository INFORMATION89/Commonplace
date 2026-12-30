package org.commonplace.android

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.selects.select
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import uniffi.psc_ffi.Config
import uniffi.psc_ffi.ConfigOverrides
import uniffi.psc_ffi.ConflictInfo
import uniffi.psc_ffi.ConnectResponse
import uniffi.psc_ffi.ConnectStep
import uniffi.psc_ffi.PlatformServices
import uniffi.psc_ffi.Psc
import uniffi.psc_ffi.PscException
import uniffi.psc_ffi.Route
import uniffi.psc_ffi.SyncCancellation
import uniffi.psc_ffi.SyncConflict
import uniffi.psc_ffi.SyncReport
import java.io.File
import java.util.concurrent.TimeUnit

enum class SyncStatus { Done, NeedsConfirmation, SignInAgain, Cancelled, Problem }

/** Deletions that wait for the user's explicit approval. */
data class DeletionBatch(val id: String, val count: Long, val total: Long)

data class SyncResult(
    val status: SyncStatus,
    val message: String,
    val report: SyncReport? = null,
    val deletions: DeletionBatch? = null,
    /** The conflict records could not be read, so some may wait. */
    val conflictsUnknown: Boolean = false,
)

/** The code the user types on GitHub, and where to type it. */
data class SignInCode(val page: String, val code: String)

/**
 * All talking to PSC. Nothing here runs unless the user asks: no network on
 * launch, no upload on connect. Call it on the main thread; PSC's work runs
 * elsewhere.
 */
class SyncController(
    private val paths: AppPaths,
    private val session: NotesSession,
    private val services: PlatformServices?,
    private val budgetMillis: ULong = AppConfig.SYNC_BUDGET_MILLIS,
    private val secureSetup: (File) -> Boolean = TrustedRoots::install,
    private val text: (Int, Array<Any>) -> String,
) : AutoCloseable {
    private val main = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val background = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val messages = SyncMessages(text)
    private val conflictFiles = ConflictResolver(paths, session)
    private var client: Psc? = null // Connected in this process.
    private var cancellation: SyncCancellation? = null

    // Whether PSC has the phone's certificate authorities to check GitHub with.
    private var secure = false

    // Finishes when PSC has stopped touching files.
    private var working: Deferred<Result<SyncReport>>? = null
    private var connectCancelled: CompletableDeferred<SyncResult>? = null

    // "Sync, then disconnect" is waiting for deletions to be approved.
    private var leaving = false

    /** The saved connection, or null when not connected. */
    var settings by mutableStateOf(SyncSettings.load(paths.syncSettings))
        private set
    var running by mutableStateOf(false)
        private set

    /** Stop was asked for and the sync has not ended yet (D-028). */
    var stopping by mutableStateOf(false)
        private set

    /** For tests: stands in for a last step that Stop cannot interrupt. */
    internal var afterPscSync: (() -> Unit)? = null
    var connecting by mutableStateOf(false)
        private set
    var signInCode by mutableStateOf<SignInCode?>(null)
        private set

    /** What the last action said. */
    var result by mutableStateOf<SyncResult?>(null)
        private set

    /** Conflicts still to be decided; null when the records cannot be read. */
    var conflicts by mutableStateOf<List<Conflict>?>(emptyList())
        private set

    /** The conflict on screen, with both texts as they were read. */
    var reviewing by mutableStateOf<ConflictPair?>(null)
        private set

    /** The conflict on screen when there is nothing to choose between. */
    var incomplete by mutableStateOf<IncompleteConflict?>(null)
        private set

    /** For tests: runs before the extra sync that follows a new conflict. */
    internal var beforeSecondPass: (() -> Unit)? = null

    init {
        session.held = ::holds
        session.awaitsFirstSync = ::awaitsFirstSync
        session.requestSync = {
            session.showSync()
            sync()
        }
    }

    /** What to put in the empty connect form. */
    val suggested: SyncSettings
        get() = settings ?: SyncSettings.load(paths.syncDefaults) ?: SyncSettings()

    fun connect(form: SyncSettings, createNew: Boolean) = main.launch { connectNow(form, createNew) }

    fun sync() = main.launch { syncNow() }

    fun confirmDeletions(batch: DeletionBatch) = main.launch { confirmNow(batch) }

    /** Leaves the deletions unapproved: nothing is removed. */
    fun declineDeletions() {
        val declined = SyncResult(SyncStatus.Problem, say(R.string.sync_nothing_removed))
        result = if (leaving) stillConnected(declined) else declined
        leaving = false
    }

    fun disconnect() = main.launch { disconnectNow() }

    fun syncThenDisconnect() = main.launch { syncThenDisconnectNow() }

    fun refreshConflicts() = main.launch { conflicts = findConflicts() }

    fun review(conflict: Conflict) = main.launch { show(conflict) }

    fun decideLater() {
        reviewing = null
        incomplete = null
    }

    fun dismiss() = main.launch { dismissNow() }

    fun resolve(choice: ConflictChoice) = main.launch { resolveNow(choice) }

    /** Sync now from a held conflict, then show that conflict as it is then. */
    fun syncAndReview(conflict: Conflict) = main.launch {
        syncNow()
        if (reviewing?.info?.copyPath == conflict.copyPath) show(conflict)
    }

    fun cancelConnect() {
        connectCancelled?.complete(SyncResult(SyncStatus.Cancelled, say(R.string.sync_signin_cancelled)))
    }

    /** Asks a running sync to stop safely. */
    fun cancelSync() {
        val stop = cancellation ?: return
        stop.cancel()
        stopping = true
    }

    /**
     * The app is being put away: stop a running sync and wait, within a limit,
     * until it has let go of the files. A waiting sign-in is left alone, because
     * signing in means going to the browser.
     */
    fun stop() {
        // Also before PSC has started: it then stops at its first step.
        cancelSync()
        val current = working ?: return
        runBlocking { withTimeoutOrNull(AppConfig.SYNC_STOP_WAIT_MILLIS) { current.join() } }
    }

    suspend fun connectNow(form: SyncSettings, createNew: Boolean): SyncResult {
        if (running || connecting) return busy()
        val chosen = form.trimmed().copy(lastSyncMillis = null, lastResult = null)
        if (!chosen.isComplete) return show(SyncResult(SyncStatus.Problem, say(R.string.sync_fill_fields)))

        // PSC cannot cancel a sign-in that is waiting, so a cancel abandons it.
        val cancelled = CompletableDeferred<SyncResult>()
        connectCancelled = cancelled
        connecting = true
        result = null
        try {
            val attempt = main.async { join(chosen, createNew) }
            val done = select<SyncResult?> {
                attempt.onAwait { (joined, outcome) ->
                    if (joined != null) {
                        client?.close()
                        client = joined
                        chosen.store(paths.syncSettings)
                        settings = chosen
                    }
                    outcome
                }
                cancelled.onAwait { null }
            }
            if (done != null) return show(done)
            main.launch { abandon(attempt) }
            return show(cancelled.await())
        } finally {
            connectCancelled = null
            connecting = false
            signInCode = null
        }
    }

    /** Sync now. Saves first, holds writes while PSC works, then reloads. */
    suspend fun syncNow(): SyncResult {
        if (settings == null) return show(SyncResult(SyncStatus.Problem, say(R.string.sync_not_connected)))
        if (running || connecting) return busy()
        running = true
        result = null
        val stop = SyncCancellation()
        cancellation = stop
        var outcome: SyncResult
        val started = System.nanoTime()
        try {
            outcome = run(stop)
            if (outcome.status == SyncStatus.Cancelled && !stopping) {
                val millis = TimeUnit.NANOSECONDS.toMillis(System.nanoTime() - started)
                outcome = outcome.copy(message = messages.stoppedOnItsOwn(millis))
            }
        } finally {
            cancellation = null
            stopping = false
            stop.close()
            running = false
        }
        remember(outcome)
        conflicts = findConflicts()
        return show(outcome)
    }

    /** The user approved exactly these deletions. */
    suspend fun confirmNow(batch: DeletionBatch): SyncResult {
        val psc = client
        if (psc == null || running) return busy()
        try {
            withContext(Dispatchers.IO) { psc.confirmPendingDeletions(batch.id) }
        } catch (_: PscException.StaleDeletionBatch) {
            // Sync again so the user sees, and approves, the current list.
        } catch (error: PscException) {
            leaving = false
            return show(failure(error))
        }
        val outcome = syncNow()
        return if (leaving) leaveIfSent(outcome) else outcome
    }

    /**
     * Sends what has not been synced, then disconnects. Stays connected unless
     * everything went through: disconnecting makes PSC forget what was synced,
     * so an unsent delete would come back.
     */
    suspend fun syncThenDisconnectNow(): SyncResult = leaveIfSent(syncNow())

    private suspend fun leaveIfSent(outcome: SyncResult): SyncResult {
        leaving = outcome.status == SyncStatus.NeedsConfirmation
        if (leaving) return outcome
        val reason = whyStillConnected(outcome)
        return if (reason == null) disconnectNow() else show(outcome.copy(message = reason))
    }

    /** True when the sync checked both sides completely; D-030 and D-027 release only then. */
    internal fun sawEverything(report: SyncReport): Boolean =
        !report.incompleteListing && !report.staleFullReconcile

    /** True when a finished sync saw everything. */
    internal fun sawEverything(outcome: SyncResult): Boolean =
        outcome.status == SyncStatus.Done && outcome.report?.let { sawEverything(it) } == true

    /** Null when everything was sent, so disconnecting loses nothing. */
    internal fun whyStillConnected(outcome: SyncResult): String? {
        if (!sawEverything(outcome)) {
            return stillConnected(outcome).message
        }
        if (outcome.conflictsUnknown) {
            return text(R.string.sync_still_connected_unchecked, arrayOf(outcome.message))
        }
        // The list of conflicts to review goes away with the connection.
        val report = outcome.report ?: return null
        if (report.conflicts.isEmpty()) return null
        return text(R.string.sync_still_connected_conflicts, arrayOf(outcome.message))
    }

    private fun stillConnected(outcome: SyncResult) =
        outcome.copy(message = text(R.string.sync_still_connected, arrayOf(outcome.message)))

    /** Forgets the connection. Every note stays where it is. */
    suspend fun disconnectNow(): SyncResult {
        val current = settings ?: return show(SyncResult(SyncStatus.Done, say(R.string.sync_not_connected)))
        if (running || connecting) return busy()
        try {
            // A handle that never connected can still drop the stored sign-in.
            val psc = client ?: create(current).also { client = it }
            withContext(Dispatchers.IO) { psc.disconnect(true) }
        } catch (error: PscException) {
            return show(failure(error))
        }
        close()
        paths.syncSettings.delete()
        paths.seenCopies.delete()
        // Decisions stay, because PSC keeps its conflict records.
        settings = null
        conflicts = emptyList()
        decideLater()
        return show(SyncResult(SyncStatus.Done, say(R.string.sync_disconnected)))
    }

    suspend fun resolveNow(choice: ConflictChoice): Resolution {
        val shown = reviewing ?: return Resolution.Failed
        val outcome = conflictFiles.apply(shown, choice)
        when (outcome) {
            Resolution.Done -> reviewing = null
            Resolution.Changed -> {
                show(shown.info)
                result = SyncResult(SyncStatus.Problem, say(R.string.sync_versions_changed))
            }
            Resolution.Failed -> result = SyncResult(SyncStatus.Problem, say(R.string.sync_choice_failed))
            Resolution.Held -> show(shown.info)
        }
        conflicts = findConflicts()
        return outcome
    }

    suspend fun dismissNow(): Resolution {
        val shown = incomplete ?: return Resolution.Failed
        val outcome = conflictFiles.dismiss(shown.info)
        if (outcome == Resolution.Done) {
            incomplete = null
        } else {
            show(shown.info)
            result = SyncResult(SyncStatus.Problem, say(R.string.sync_dismiss_failed))
        }
        conflicts = findConflicts()
        return outcome
    }

    /** Reads local records only. Null when they cannot be read. */
    suspend fun findConflicts(): List<Conflict>? = records()?.let { ConflictDecisions.waiting(paths, it) }

    private suspend fun records(): List<ConflictInfo>? {
        val current = settings ?: return emptyList()
        return try {
            client?.listConflicts() ?: create(current).use { it.listConflicts() }
        } catch (_: PscException) {
            null
        }
    }

    /**
     * Connected, or unable to tell, with no complete sync since connecting:
     * PSC has no record yet of what both sides hold (D-030).
     */
    private fun awaitsFirstSync(): Boolean {
        val current = settings ?: return paths.syncSettings.exists()
        return current.lastSyncMillis == null
    }

    /** True when deleting or renaming this note must wait for one more sync. */
    private suspend fun holds(notePath: String): Boolean {
        // Unknown, so hold what is named like a conflict copy and no other note.
        val listed = records() ?: return notePath.contains(" (conflict ", ignoreCase = true)
        return ConflictDecisions.recorded(listed).any {
            it.copyPath.equals(notePath, ignoreCase = true) && ConflictCopies.isHeld(paths, it)
        }
    }

    /** The conflict copies now in the library; null when unknown. */
    private suspend fun copiesHere(): List<Conflict>? = records()?.let { listed ->
        ConflictDecisions.recorded(listed).filter { !it.pending && File(paths.library, it.copyPath).exists() }
    }

    private suspend fun copyWaiting(): Boolean =
        copiesHere()?.any { ConflictCopies.isHeld(paths, it) } == true

    private suspend fun show(conflict: Conflict) {
        val pair = conflictFiles.open(conflict)
        reviewing = pair
        incomplete = if (pair == null) conflictFiles.remaining(conflict) else null
    }

    override fun close() {
        client?.close()
        client = null
    }

    private suspend fun create(chosen: SyncSettings): Psc {
        val coordinator = session.withStore { it.files }
        secure = withContext(Dispatchers.IO) { secureSetup(paths.trustedRoots) }
        return Psc(
            Config(
                appId = AppConfig.SYNC_APP_ID,
                appDisplayName = AppConfig.SYNC_APP_NAME,
                appFolderName = AppConfig.SYNC_FOLDER_NAME,
                appFormat = AppConfig.SYNC_FORMAT,
                appVersion = BuildConfig.VERSION_NAME,
                deviceLabel = chosen.deviceLabel,
                localFolder = paths.library.path,
                dataDir = paths.pscData.path,
                providerClientIds =
                    if (chosen.sharedFolder == null) mapOf("github" to chosen.clientId) else emptyMap(),
                settings = ConfigOverrides(
                    maxFileSizeBytes = null,
                    githubMaxFileSizeBytes = null,
                    defaultSyncBudgetMs = budgetMillis,
                    allowedExtensions = AppConfig.SYNC_EXTENSIONS,
                    ignoredNames = AppConfig.SYNC_IGNORED_NAMES,
                ),
            ),
            services,
            coordinator,
        )
    }

    /** Said instead of letting PSC fail and call it "offline" (D-024). */
    private fun noSecureConnection(chosen: SyncSettings): SyncResult? =
        if (chosen.sharedFolder != null || secure) {
            null
        } else {
            SyncResult(SyncStatus.Problem, say(R.string.sync_no_secure_connection))
        }

    private fun routeOf(chosen: SyncSettings): Route =
        if (chosen.sharedFolder != null) {
            Route.Folder
        } else {
            Route.GitHub(chosen.owner, chosen.repository, chosen.branch.ifEmpty { null })
        }

    private fun responseFor(chosen: SyncSettings, createNew: Boolean): ConnectResponse {
        val folder = chosen.sharedFolder
        return when {
            folder != null && createNew -> ConnectResponse.InitializeFolder(folder)
            folder != null -> ConnectResponse.Folder(folder)
            createNew -> ConnectResponse.InitializeGitHub
            else -> ConnectResponse.GitHub
        }
    }

    private suspend fun join(chosen: SyncSettings, createNew: Boolean): Pair<Psc?, SyncResult> {
        var joining: Psc? = null
        return try {
            val psc = create(chosen).also { joining = it }
            noSecureConnection(chosen)?.let {
                psc.close()
                return null to it
            }
            val step = background.async { psc.beginConnect(routeOf(chosen)) }.await()
            if (step is ConnectStep.DeviceCode) {
                if (!step.verificationUrl.startsWith("https://github.com/")) {
                    psc.close()
                    return null to SyncResult(SyncStatus.Problem, say(R.string.sync_not_github_page))
                }
                if (connecting) signInCode = SignInCode(step.verificationUrl, step.userCode)
            }
            background.async { psc.completeConnect(responseFor(chosen, createNew)) }.await()
            psc to SyncResult(SyncStatus.Done, say(R.string.sync_connected))
        } catch (error: PscException) {
            joining?.close()
            null to if (createNew) failure(error) else joinFailure(error)
        }
    }

    /**
     * Joining a shared copy that has no workspace yet (nobody set it up) shows
     * up as a missing or unreadable marker. Say what to do instead of blaming
     * this device's storage.
     */
    internal fun joinFailure(error: PscException): SyncResult = when (error) {
        is PscException.StorageException, is PscException.CorruptMetadata ->
            SyncResult(SyncStatus.Problem, messages.joinedNothing())
        else -> failure(error)
    }

    private suspend fun abandon(attempt: Deferred<Pair<Psc?, SyncResult>>) {
        val late = attempt.await().first ?: return
        // Signed in after the cancel. Drop that sign-in, unless a newer one uses it.
        if (settings == null && !connecting) {
            try {
                withContext(Dispatchers.IO) { late.disconnect(true) }
            } catch (_: PscException) {
                // The next Disconnect or sign-in replaces it.
            }
        }
        late.close()
    }

    private suspend fun run(stop: SyncCancellation): SyncResult {
        val current = settings!!
        return try {
            if (client == null) {
                val problem = reconnect(current)
                if (problem != null) return problem
            }
            var pass = syncOnce(stop)
            if (pass.second) pass = syncOnce(stop)
            val done = pass.first
            if (done.status != SyncStatus.Done || !copyWaiting()) done else secondPass(done, stop)
        } catch (error: PscException) {
            failure(error)
        }
    }

    /**
     * One more sync, so that PSC indexes the new conflict copy before the user
     * can remove it (D-027).
     */
    private suspend fun secondPass(first: SyncResult, stop: SyncCancellation): SyncResult {
        beforeSecondPass?.invoke()
        val second = syncOnce(stop).first
        if (second.status == SyncStatus.NeedsConfirmation || second.status == SyncStatus.SignInAgain) {
            return second
        }
        // What the first pass did is what the user is told.
        val result = if (second.status == SyncStatus.Done) {
            first.copy(report = second.report, conflictsUnknown = second.conflictsUnknown)
        } else {
            first
        }
        if (!copyWaiting()) return result
        return result.copy(message = "${result.message} ${say(R.string.sync_copy_held)}")
    }

    /** A new process repeats the handshake with the saved settings. */
    private suspend fun reconnect(current: SyncSettings): SyncResult? {
        val joining = create(current)
        noSecureConnection(current)?.let {
            joining.close()
            return it
        }
        try {
            val step = background.async { joining.beginConnect(routeOf(current)) }.await()
            if (step is ConnectStep.DeviceCode) {
                joining.close()
                return SyncResult(SyncStatus.SignInAgain, say(R.string.sync_sign_in_again))
            }
            background.async { joining.completeConnect(responseFor(current, false)) }.await()
        } catch (error: PscException) {
            joining.close()
            throw error
        }
        client = joining
        return null
    }

    /** The outcome, and whether one more try may succeed. */
    private suspend fun syncOnce(stop: SyncCancellation): Pair<SyncResult, Boolean> {
        val psc = client!!
        // Everything typed so far goes into this sync.
        if (!session.holdWrites()) {
            return SyncResult(SyncStatus.Problem, say(R.string.sync_save_first)) to false
        }
        var report: SyncReport? = null
        var error: PscException? = null
        try {
            val seen = copiesHere() // What this sync's scan will include.
            val job = background.async {
                runCatching { psc.syncNow(null, stop).also { afterPscSync?.invoke() } }
            }
            working = job
            job.await().fold(
                onSuccess = {
                    report = it
                    error = it.error
                    if (it.error == null && sawEverything(it) && seen != null) {
                        ConflictCopies.remember(paths, seen)
                    }
                },
                onFailure = { error = it as? PscException ?: throw it },
            )
        } finally {
            working = null
            session.releaseWrites().join()
        }
        // PSC reports every conflict it ever recorded; show only the waiting ones.
        // If they cannot be read, its own list stays and nothing is assumed decided.
        val waiting = if (report == null) null else findConflicts()
        val unknown = report != null && waiting == null
        if (waiting != null) {
            report = report?.copy(conflicts = waiting.map { SyncConflict(it.path, it.copyPath) })
        }

        val failed = error ?: return SyncResult(
            SyncStatus.Done,
            messages.summarize(report!!),
            report = report,
            conflictsUnknown = unknown,
        ) to false
        // Busy passes, and a changed deletion list must be read again.
        val retry = failed is PscException.GuardUnavailable ||
            failed is PscException.SyncInProgress ||
            failed is PscException.StaleDeletionBatch
        return failure(failed).copy(report = report, conflictsUnknown = unknown) to retry
    }

    internal fun failure(error: PscException): SyncResult = when (error) {
        is PscException.ConfirmationRequired -> SyncResult(
            SyncStatus.NeedsConfirmation,
            messages.describe(error),
            deletions = DeletionBatch(
                error.batchId,
                error.pendingDeletions.toLong(),
                error.totalFiles.toLong(),
            ),
        )
        is PscException.AuthExpired -> SyncResult(SyncStatus.SignInAgain, messages.describe(error))
        is PscException.Cancelled -> SyncResult(SyncStatus.Cancelled, messages.describe(error))
        else -> SyncResult(SyncStatus.Problem, messages.describe(error))
    }

    private fun remember(outcome: SyncResult) {
        val current = settings ?: return
        // Only a sync that saw everything counts; the first one releases D-030.
        val complete = sawEverything(outcome)
        val updated = current.copy(
            lastSyncMillis = if (complete) System.currentTimeMillis() else current.lastSyncMillis,
            lastResult = outcome.message,
        )
        settings = updated
        runCatching { updated.store(paths.syncSettings) } // Only the "last sync" line can be lost.
    }

    private fun show(outcome: SyncResult): SyncResult = outcome.also { result = it }

    private fun busy() = show(SyncResult(SyncStatus.Problem, say(R.string.sync_busy)))

    private fun say(id: Int) = text(id, emptyArray())
}
