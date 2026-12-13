package org.commonplace.android.ui

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Card
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import org.commonplace.android.CopyHeldException
import org.commonplace.android.FirstSyncException
import org.commonplace.android.LibraryBusyException
import org.commonplace.android.Notice
import org.commonplace.android.R
import org.commonplace.android.Task
import org.commonplace.core.VaultException
import java.text.DateFormat
import java.util.Date

const val RENAME_TAG = "rename-field"

/** Marks a title so a screen reader can jump between sections. */
fun Modifier.asHeading(): Modifier = semantics { heading() }

fun dateAndTime(millis: Long): String =
    DateFormat.getDateTimeInstance(DateFormat.MEDIUM, DateFormat.SHORT).format(Date(millis))

/** The smallest touch target Android recommends; a text button alone is 40dp tall. */
val MinTouchTarget = 48.dp

fun Modifier.touchTarget(): Modifier = heightIn(min = MinTouchTarget)

/** "More", with the two things that can be done to a note. */
@Composable
fun NoteMenu(title: String, onRename: (String) -> Unit, onDelete: () -> Unit) {
    var open by remember { mutableStateOf(false) }
    var renaming by rememberSaveable { mutableStateOf(false) }
    // Every row says "More"; a screen reader needs to hear which note it belongs to.
    val description = stringResource(R.string.more_for_note, title)
    TextButton(
        onClick = { open = true },
        modifier = Modifier.touchTarget().semantics { contentDescription = description },
    ) {
        Text(stringResource(R.string.more))
    }
    DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
        DropdownMenuItem(
            text = { Text(stringResource(R.string.rename)) },
            onClick = {
                open = false
                renaming = true
            },
        )
        DropdownMenuItem(
            text = { Text(stringResource(R.string.delete)) },
            onClick = {
                open = false
                onDelete()
            },
        )
    }
    if (renaming) {
        var name by rememberSaveable { mutableStateOf(title) }
        AlertDialog(
            onDismissRequest = { renaming = false },
            title = { Text(stringResource(R.string.rename)) },
            text = {
                OutlinedTextField(
                    value = name,
                    onValueChange = { name = it },
                    singleLine = true,
                    modifier = Modifier.testTag(RENAME_TAG),
                )
            },
            confirmButton = {
                TextButton(
                    onClick = {
                        renaming = false
                        onRename(name)
                    },
                ) { Text(stringResource(R.string.ok)) }
            },
            dismissButton = {
                TextButton(onClick = { renaming = false }) { Text(stringResource(R.string.cancel)) }
            },
        )
    }
}

@Composable
fun NoticeCard(notice: Notice?, onDismiss: () -> Unit, onSync: () -> Unit) {
    if (notice == null) return
    Card(Modifier.fillMaxWidth().padding(Spacing.small)) {
        Column(Modifier.padding(Spacing.medium)) {
            Text(title(notice), Modifier.asHeading(), style = MaterialTheme.typography.titleMedium)
            Text(message(notice))
            Row {
                if ((notice as? Notice.Failed)?.error is FirstSyncException) {
                    TextButton(onClick = onSync) { Text(stringResource(R.string.sync_now)) }
                }
                TextButton(onClick = onDismiss) { Text(stringResource(R.string.dismiss)) }
            }
        }
    }
}

@Composable
private fun title(notice: Notice): String = stringResource(
    when (notice) {
        is Notice.Failed -> when (notice.task) {
            Task.List -> R.string.failed_list
            Task.Open -> R.string.failed_open
            Task.Create -> R.string.failed_create
            Task.Save -> R.string.failed_save
            Task.Rename -> R.string.failed_rename
            Task.Delete -> R.string.failed_delete
            Task.Restore -> R.string.failed_restore
            Task.Purge -> R.string.failed_purge
        }
        is Notice.Conflict -> R.string.conflict_title
        is Notice.OpenNoteGone -> R.string.gone_title
        is Notice.RecoveryKept ->
            if (notice.kept) R.string.recovery_title else R.string.recovery_failed_title
    },
)

@Composable
private fun message(notice: Notice): String = when (notice) {
    is Notice.Failed -> reason(notice.task, notice.error)
    is Notice.Conflict -> stringResource(
        R.string.conflict_message,
        notice.copyTitle,
        notice.copyPath,
        notice.originalTitle,
    )
    is Notice.OpenNoteGone -> stringResource(R.string.gone_message, notice.title)
    is Notice.RecoveryKept -> stringResource(
        if (notice.kept) R.string.recovery_message else R.string.recovery_failed_message,
    )
}

@Composable
private fun reason(task: Task, error: Throwable): String = when (error) {
    is LibraryBusyException -> stringResource(R.string.error_syncing)
    is CopyHeldException -> stringResource(R.string.sync_copy_held)
    is FirstSyncException -> stringResource(
        if (task == Task.Delete) R.string.sync_before_deletion else R.string.sync_before_change,
    )
    is VaultException.InvalidName -> stringResource(R.string.error_name, error.reason)
    is VaultException.AlreadyExists, is VaultException.Conflict -> stringResource(
        if (task == Task.Restore) R.string.error_restore_occupied else R.string.error_exists,
    )
    is VaultException.NotFound -> stringResource(R.string.error_not_found)
    is VaultException.NotText -> stringResource(R.string.error_not_text)
    is VaultException.UnsafePath -> stringResource(R.string.error_unsafe_path)
    is VaultException.Io -> stringResource(R.string.error_io, error.detail)
    else -> stringResource(R.string.error_other)
}
