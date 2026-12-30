package org.commonplace.android.ui

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ListItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.res.painterResource
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import org.commonplace.android.NotesSession
import org.commonplace.android.R
import org.commonplace.android.SyncController

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun DeletedScreen(session: NotesSession, sync: SyncController, snackbar: SnackbarHostState) {
    var confirming by rememberSaveable { mutableStateOf<String?>(null) }
    var confirmingRecovered by rememberSaveable { mutableStateOf<String?>(null) }
    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.recently_deleted)) },
                navigationIcon = {
                    IconButton(onClick = { session.hideDeleted() }) {
                        Icon(painterResource(R.drawable.arrow_back), stringResource(R.string.back))
                    }
                },
            )
        },
        snackbarHost = { SnackbarHost(snackbar) },
    ) { padding ->
        Column(Modifier.padding(padding).fillMaxSize()) {
            NoticeCard(session.notice, session::dismissNotice, session::syncFromNotice)
            if (session.deleted.isEmpty() && session.recovered.isEmpty()) {
                EmptyState(stringResource(R.string.nothing_deleted))
            }
            LazyColumn {
                if (session.recovered.isNotEmpty()) {
                    item(key = "recovered-heading") {
                        Text(
                            stringResource(R.string.recovered_title),
                            Modifier.padding(
                                start = Spacing.medium,
                                end = Spacing.medium,
                                top = Spacing.large,
                                bottom = Spacing.small,
                            ),
                            style = MaterialTheme.typography.titleSmall,
                        )
                    }
                    items(session.recovered, key = { "recovered-${it.name}" }) { file ->
                        val whenKept = dateAndTime(file.lastModified())
                        val showAt = stringResource(R.string.recovered_show_at, whenKept)
                        val deleteAt = stringResource(R.string.recovered_delete_at, whenKept)
                        ListItem(
                            headlineContent = { Text(whenKept, maxLines = 1, overflow = TextOverflow.Ellipsis) },
                            supportingContent = { Text(stringResource(R.string.recovered_row_title)) },
                            trailingContent = {
                                Row {
                                    TextButton(
                                        onClick = { session.showRecovered(file) },
                                        modifier = Modifier.semantics {
                                            contentDescription = showAt
                                        },
                                    ) { Text(stringResource(R.string.recovered_show)) }
                                    TextButton(
                                        onClick = { confirmingRecovered = file.name },
                                        modifier = Modifier.semantics {
                                            contentDescription = deleteAt
                                        },
                                    ) { Text(stringResource(R.string.delete)) }
                                }
                            },
                        )
                    }
                }
                items(session.deleted, key = { it.deletionId }) { note ->
                    ListItem(
                        supportingContent = {
                            Column {
                                Text(stringResource(R.string.deleted_at, dateAndTime(note.deletedMs)))
                                Row {
                                    val restoring = stringResource(R.string.restore_note, note.title)
                                    val purging = stringResource(R.string.delete_note_permanently, note.title)
                                    TextButton(
                                        onClick = { session.restore(note.deletionId) },
                                        modifier = Modifier.semantics { contentDescription = restoring },
                                    ) {
                                        Text(stringResource(R.string.restore))
                                    }
                                    TextButton(
                                        onClick = { confirming = note.deletionId },
                                        modifier = Modifier.semantics { contentDescription = purging },
                                    ) {
                                        Text(stringResource(R.string.delete_permanently))
                                    }
                                }
                            }
                        },
                    ) { Text(note.title) }
                }
            }
        }
    }
    session.shownRecovered?.let { copy ->
        AlertDialog(
            onDismissRequest = { session.hideRecovered() },
            title = { Text(stringResource(R.string.recovered_title)) },
            text = {
                // Selectable, so the person can copy it with Android's own menu.
                SelectionContainer {
                    Text(
                        copy.text,
                        Modifier.verticalScroll(rememberScrollState()),
                        style = MaterialTheme.typography.bodyMedium,
                    )
                }
            },
            confirmButton = {},
            dismissButton = {
                TextButton(onClick = { session.hideRecovered() }) { Text(stringResource(R.string.dismiss)) }
            },
        )
    }
    session.recovered.find { it.name == confirmingRecovered }?.let { file ->
        AlertDialog(
            onDismissRequest = { confirmingRecovered = null },
            title = { Text(stringResource(R.string.recovered_delete_title)) },
            text = { Text(stringResource(R.string.recovered_delete_message)) },
            confirmButton = {
                TextButton(
                    onClick = {
                        confirmingRecovered = null
                        session.discardRecovered(file)
                    },
                ) { Text(stringResource(R.string.delete)) }
            },
            dismissButton = {
                TextButton(onClick = { confirmingRecovered = null }) { Text(stringResource(R.string.cancel)) }
            },
        )
    }
    session.deleted.find { it.deletionId == confirming }?.let { note ->
        AlertDialog(
            onDismissRequest = { confirming = null },
            title = { Text(stringResource(R.string.purge_title)) },
            text = {
                val message = stringResource(R.string.purge_message, note.title)
                // Deleting here cannot reach what GitHub already remembers.
                val history = stringResource(R.string.purge_history)
                Text(if (sync.settings == null) message else "$message $history")
            },
            confirmButton = {
                TextButton(
                    onClick = {
                        confirming = null
                        session.purge(note.deletionId)
                    },
                ) { Text(stringResource(R.string.delete_permanently)) }
            },
            dismissButton = {
                TextButton(onClick = { confirming = null }) { Text(stringResource(R.string.cancel)) }
            },
        )
    }
}
