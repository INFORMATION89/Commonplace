package org.commonplace.android.ui

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TextField
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import org.commonplace.android.NotesSession
import org.commonplace.android.R
import org.commonplace.android.SaveState

const val EDITOR_TAG = "editor"

/** A plain Markdown source box: a stand-in until the real editor. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun EditorScreen(session: NotesSession, snackbar: SnackbarHostState) {
    val note = session.open ?: return
    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(note.title, maxLines = 1, overflow = TextOverflow.Ellipsis) },
                navigationIcon = {
                    IconButton(onClick = { session.closeNote() }) {
                        Icon(painterResource(R.drawable.arrow_back), stringResource(R.string.back))
                    }
                },
                actions = {
                    NoteMenu(
                        title = note.title,
                        pinned = note.id in session.pinned,
                        onTogglePin = { session.togglePin(note.id) },
                        onRename = { session.rename(note.id, it) },
                        onDelete = { session.delete(note.id) },
                    )
                },
            )
        },
        snackbarHost = { SnackbarHost(snackbar) },
    ) { padding ->
        Column(
            Modifier.padding(padding).consumeWindowInsets(padding).imePadding().fillMaxSize(),
        ) {
            NoticeCard(session.notice, session::dismissNotice, session::syncFromNotice)
            Text(
                stringResource(
                    when (session.saveState) {
                        SaveState.Saved -> R.string.state_saved
                        SaveState.Saving -> R.string.state_saving
                        SaveState.Failed -> R.string.state_failed
                        SaveState.Conflict -> R.string.state_conflict
                        SaveState.Waiting -> R.string.state_waiting
                    },
                ),
                Modifier.padding(horizontal = Spacing.medium, vertical = Spacing.small),
                style = MaterialTheme.typography.labelMedium,
            )
            TextField(
                value = session.editor,
                onValueChange = session::edit,
                readOnly = session.busy,
                modifier = Modifier.fillMaxWidth().weight(1f).testTag(EDITOR_TAG),
            )
        }
    }
}
