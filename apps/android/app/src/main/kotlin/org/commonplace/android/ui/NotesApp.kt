package org.commonplace.android.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.key
import androidx.compose.runtime.remember
import androidx.compose.ui.res.stringResource
import org.commonplace.android.NotesSession
import org.commonplace.android.R
import org.commonplace.android.SyncController

/** The screens, chosen by what the session and sync hold. */
@Composable
fun NotesApp(session: NotesSession, sync: SyncController, blur: Boolean = false,
    page: (@Composable (SnackbarHostState) -> Unit)? = null,
) {
    // Only a different query starts a new viewport. Keep it while either detail screen is open.
    val position = key(session.query) { rememberLazyListState() }
    val snackbar = remember { SnackbarHostState() }
    UndoOffer(session, snackbar)
    DeletionApproval(sync)
    val conflict = sync.reviewing
    val incomplete = sync.incomplete
    when {
        session.showingSync && conflict != null -> {
            BackHandler { sync.decideLater() }
            ConflictScreen(sync, conflict)
        }
        session.showingSync && incomplete != null -> {
            BackHandler { sync.decideLater() }
            IncompleteConflictScreen(sync, incomplete)
        }
        session.showingSync -> {
            BackHandler { session.hideSync() }
            SyncScreen(session, sync)
        }
        session.open != null -> {
            if (page != null) page(snackbar)
            else {
                BackHandler { session.closeNote() }
                EditorScreen(session, snackbar)
            }
        }
        session.showingDeleted -> {
            BackHandler { session.hideDeleted() }
            DeletedScreen(session, sync, snackbar)
        }
        else -> NotesScreen(session, snackbar, position, blur)
    }
}

@Composable
private fun UndoOffer(session: NotesSession, snackbar: SnackbarHostState) {
    val note = session.undoable ?: return
    val message = stringResource(R.string.deleted_snackbar, note.title)
    val undo = stringResource(R.string.undo)
    LaunchedEffect(note.deletionId) {
        val result = snackbar.showSnackbar(message, undo, duration = SnackbarDuration.Long)
        if (result == SnackbarResult.ActionPerformed) session.restore(note.deletionId)
        session.dismissUndo()
    }
}
