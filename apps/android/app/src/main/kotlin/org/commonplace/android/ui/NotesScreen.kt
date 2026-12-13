package org.commonplace.android.ui

import androidx.compose.foundation.clickable
import androidx.compose.ui.semantics.Role
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExtendedFloatingActionButton
import androidx.compose.material3.ListItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import org.commonplace.android.NotesSession
import org.commonplace.android.R

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun NotesScreen(session: NotesSession, snackbar: SnackbarHostState) {
    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.notes_title)) },
                actions = {
                    TextButton(onClick = { session.showSync() }) {
                        Text(stringResource(R.string.sync))
                    }
                    TextButton(onClick = { session.showDeleted() }) {
                        Text(stringResource(R.string.recently_deleted))
                    }
                },
            )
        },
        floatingActionButton = {
            ExtendedFloatingActionButton(onClick = { session.newNote() }) {
                Text(stringResource(R.string.new_note))
            }
        },
        snackbarHost = { SnackbarHost(snackbar) },
    ) { padding ->
        Column(Modifier.padding(padding).fillMaxSize()) {
            NoticeCard(session.notice, session::dismissNotice, session::syncFromNotice)
            if (session.notes.isEmpty()) {
                Text(stringResource(R.string.no_notes), Modifier.padding(Spacing.medium))
            }
            LazyColumn {
                items(session.notes, key = { it.id }) { note ->
                    ListItem(
                        headlineContent = { Text(note.title) },
                        supportingContent = { Text(dateAndTime(note.modifiedMs)) },
                        trailingContent = {
                            NoteMenu(
                                title = note.title,
                                onRename = { session.rename(note.id, it) },
                                onDelete = { session.delete(note.id) },
                            )
                        },
                        modifier = Modifier.clickable(
                            onClickLabel = stringResource(R.string.open_note),
                            role = Role.Button,
                        ) { session.openNote(note.id) },
                    )
                }
            }
        }
    }
}
