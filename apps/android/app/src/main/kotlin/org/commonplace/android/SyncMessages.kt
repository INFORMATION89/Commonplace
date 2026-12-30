package org.commonplace.android

import uniffi.psc_ffi.PscException
import uniffi.psc_ffi.SyncReport

/**
 * What the user reads about sync. Built only from PSC's error types and from
 * counts, never from an exception's text, a path or a name: those can carry
 * tokens or note titles.
 */
class SyncMessages(private val text: (Int, Array<Any>) -> String) {
    fun describe(error: PscException): String = say(
        when (error) {
            is PscException.Offline -> R.string.sync_offline
            is PscException.AuthExpired -> R.string.sync_sign_in_again
            is PscException.CredentialStorage -> R.string.sync_credential_storage
            is PscException.GuardUnavailable, is PscException.SyncInProgress -> R.string.sync_busy
            is PscException.ConfirmationRequired -> R.string.sync_needs_approval
            is PscException.StaleDeletionBatch -> R.string.sync_stale_batch
            is PscException.UpdateRequired -> R.string.sync_update_required
            is PscException.RouteMismatch -> R.string.sync_route_mismatch
            is PscException.WrongScope -> R.string.sync_wrong_scope
            is PscException.PendingRecovery -> R.string.sync_pending_recovery
            is PscException.RateLimited -> R.string.sync_rate_limited
            is PscException.QuotaExceeded -> R.string.sync_quota
            is PscException.PermissionDenied -> R.string.sync_permission
            is PscException.PublicRepoRejected -> R.string.sync_public_repository
            is PscException.FileTooLarge -> R.string.sync_too_large
            is PscException.FolderNameConflict -> R.string.sync_folder_taken
            is PscException.InvalidConfig -> R.string.sync_invalid_config
            is PscException.NotConnected -> R.string.sync_not_connected
            is PscException.Cancelled -> R.string.sync_stopped
            is PscException.CorruptMetadata -> R.string.sync_corrupt
            is PscException.StorageException -> R.string.sync_storage
            is PscException.LocalCleanupFailed -> R.string.sync_cleanup_failed
            is PscException.ProviderException -> R.string.sync_provider
        },
    )

    /** Joining a shared copy that nobody has set up yet. */
    fun joinedNothing(): String = say(R.string.sync_nothing_to_join)

    /**
     * PSC says "cancelled" although nobody pressed Stop: its time limit, or
     * something it does not tell apart.
     */
    fun stoppedOnItsOwn(afterMillis: Long): String {
        val seconds = ((afterMillis + 999) / 1000).coerceAtLeast(1)
        if (seconds == 1L) return say(R.string.sync_stopped_itself_one_second)
        return say(R.string.sync_stopped_itself, seconds)
    }

    fun summarize(report: SyncReport): String = buildList {
        add(
            say(
                R.string.sync_summary,
                report.uploaded.toLong(),
                report.downloaded.toLong(),
                report.deleted.toLong(),
                report.renamed.toLong(),
            ),
        )
        if (report.conflicts.isNotEmpty()) add(say(R.string.sync_summary_conflicts, report.conflicts.size))
        if (report.unavailableFiles.isNotEmpty()) add(say(R.string.sync_summary_unavailable))
        if (report.unsupportedFiles.isNotEmpty()) {
            add(say(R.string.sync_summary_unsupported, report.unsupportedFiles.size))
        }
        if (report.incompleteListing || report.staleFullReconcile) add(say(R.string.sync_summary_incomplete))
    }.joinToString(" ")

    private fun say(id: Int, vararg values: Any) = text(id, arrayOf(*values))
}
