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

/** Three screens, chosen by what the session holds. */
@Composable
fun NotesApp(session: NotesSession, blur: Boolean = false,
    page: (@Composable (SnackbarHostState) -> Unit)? = null,
) {
    // Only a different query starts a new viewport. Keep it while either detail screen is open.
    val position = key(session.query) { rememberLazyListState() }
    val snackbar = remember { SnackbarHostState() }
    UndoOffer(session, snackbar)
    when {
        session.open != null -> {
            if (page != null) page(snackbar)
            else {
                BackHandler { session.closeNote() }
                EditorScreen(session, snackbar)
            }
        }
        session.showingDeleted -> {
            BackHandler { session.hideDeleted() }
            DeletedScreen(session, snackbar)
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
