package org.commonplace.android.ui

import android.app.Activity
import android.content.ClipData
import android.content.ClipboardManager
import androidx.activity.compose.LocalActivity
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.Checkbox
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.minimumInteractiveComponentSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import org.commonplace.android.ConflictChoice
import org.commonplace.android.ConflictPair
import org.commonplace.android.IncompleteConflict
import org.commonplace.android.NotesSession
import org.commonplace.android.R
import org.commonplace.android.SignInCode
import org.commonplace.android.SyncController
import org.commonplace.android.SyncSettings
import org.commonplace.android.SyncStatus
import org.psc.android.BrowserHandoff

const val SYNC_MESSAGE_TAG = "sync-message"

/** Connect when not connected; otherwise status, Sync now and conflicts. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SyncScreen(session: NotesSession, sync: SyncController) {
    LaunchedEffect(sync.settings) { sync.refreshConflicts() }
    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.sync)) },
                navigationIcon = {
                    TextButton(onClick = { session.hideSync() }) {
                        Text(stringResource(R.string.back))
                    }
                },
            )
        },
    ) { padding ->
        Column(
            Modifier
                .padding(padding)
                .imePadding()
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(Spacing.medium),
        ) {
            NoticeCard(session.notice, session::dismissNotice, session::syncFromNotice)
            sync.result?.let {
                Text(
                    it.message,
                    Modifier
                        .padding(bottom = Spacing.medium)
                        .testTag(SYNC_MESSAGE_TAG)
                        .semantics { liveRegion = LiveRegionMode.Polite },
                )
            }
            val connected = sync.settings
            if (connected != null) Status(sync, connected)
            // An expired sign-in is renewed here, keeping the same settings.
            val signInAgain = sync.result?.status == SyncStatus.SignInAgain
            if (connected == null || signInAgain || sync.connecting) ConnectForm(sync)
        }
    }
}

@Composable
private fun ConnectForm(sync: SyncController) {
    val suggested = remember { sync.suggested }
    var owner by rememberSaveable { mutableStateOf(suggested.owner) }
    var repository by rememberSaveable { mutableStateOf(suggested.repository) }
    var branch by rememberSaveable { mutableStateOf(suggested.branch) }
    var client by rememberSaveable { mutableStateOf(suggested.clientId) }
    var label by rememberSaveable { mutableStateOf(suggested.deviceLabel) }
    var createNew by rememberSaveable { mutableStateOf(false) }

    Text(
        stringResource(R.string.sync_connect_title),
        Modifier.asHeading(),
        style = MaterialTheme.typography.titleMedium,
    )
    Field(R.string.sync_owner, owner) { owner = it }
    Field(R.string.sync_repository, repository) { repository = it }
    Field(R.string.sync_branch, branch) { branch = it }
    Field(R.string.sync_client_id, client) { client = it }
    Field(R.string.sync_device_label, label) { label = it }
    Row(
        Modifier
            .fillMaxWidth()
            .minimumInteractiveComponentSize()
            .toggleable(createNew, role = Role.Checkbox) { createNew = it },
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Checkbox(checked = createNew, onCheckedChange = null, Modifier.padding(Spacing.small))
        Text(stringResource(R.string.sync_new_repository))
    }

    val code = sync.signInCode
    if (sync.connecting) {
        if (code == null) Text(stringResource(R.string.sync_contacting)) else Code(code)
        OutlinedButton(onClick = { sync.cancelConnect() }) { Text(stringResource(R.string.cancel)) }
    } else {
        Button(
            onClick = {
                sync.connect(
                    SyncSettings(owner, repository, branch, client, label),
                    createNew,
                )
            },
        ) { Text(stringResource(R.string.sync_connect)) }
    }
}

@Composable
private fun Field(label: Int, value: String, onChange: (String) -> Unit) {
    OutlinedTextField(
        value = value,
        onValueChange = onChange,
        label = { Text(stringResource(label)) },
        singleLine = true,
        modifier = Modifier.fillMaxWidth().padding(bottom = Spacing.small),
    )
}

@Composable
private fun Code(code: SignInCode) {
    val activity: Activity? = LocalActivity.current
    Card(Modifier.fillMaxWidth().padding(vertical = Spacing.small)) {
        Column(Modifier.padding(Spacing.medium)) {
            Text(stringResource(R.string.sync_enter_code))
            SelectionContainer {
                Text(code.code, style = MaterialTheme.typography.headlineMedium)
            }
            Button(
                onClick = {
                    val current = activity ?: return@Button
                    current.getSystemService(ClipboardManager::class.java)
                        .setPrimaryClip(ClipData.newPlainText(null, code.code))
                    BrowserHandoff.openGitHubDeviceVerification(current, code.page)
                },
            ) { Text(stringResource(R.string.sync_open_github)) }
        }
    }
}

@Composable
private fun Status(sync: SyncController, connected: SyncSettings) {
    var disconnecting by rememberSaveable { mutableStateOf(false) }
    Text(
        stringResource(R.string.sync_status_connected),
        Modifier.asHeading(),
        style = MaterialTheme.typography.titleMedium,
    )
    val repository = "${connected.owner}/${connected.repository}"
    Text(
        if (connected.branch.isEmpty()) {
            stringResource(R.string.sync_status_repository, repository)
        } else {
            stringResource(R.string.sync_status_branch, repository, connected.branch)
        },
    )
    Text(stringResource(R.string.sync_status_device, connected.deviceLabel))
    Text(
        stringResource(
            R.string.sync_status_last_sync,
            connected.lastSyncMillis?.let(::dateAndTime) ?: stringResource(R.string.sync_never),
        ),
    )
    Text(
        stringResource(
            R.string.sync_status_last_result,
            connected.lastResult ?: stringResource(R.string.sync_none_yet),
        ),
    )

    Row(Modifier.padding(vertical = Spacing.medium)) {
        if (sync.running) {
            OutlinedButton(onClick = { sync.cancelSync() }, enabled = !sync.stopping) {
                Text(stringResource(R.string.sync_stop))
            }
            Text(
                stringResource(if (sync.stopping) R.string.sync_stopping else R.string.sync_syncing),
                Modifier
                    .weight(1f)
                    .padding(Spacing.medium)
                    .semantics { liveRegion = LiveRegionMode.Polite },
            )
        } else {
            Button(onClick = { sync.sync() }) { Text(stringResource(R.string.sync_now)) }
        }
    }

    val conflicts = sync.conflicts
    if (conflicts == null) {
        Text(
            stringResource(R.string.sync_conflicts_unchecked),
            Modifier.asHeading(),
            style = MaterialTheme.typography.titleMedium,
        )
    } else if (conflicts.isNotEmpty()) {
        Text(
            stringResource(R.string.sync_conflicts_waiting, conflicts.size),
            style = MaterialTheme.typography.titleMedium,
        )
        conflicts.forEach { conflict ->
            TextButton(onClick = { sync.review(conflict) }, enabled = !sync.running) {
                Text(stringResource(R.string.sync_review, conflict.path))
            }
        }
    }

    Text(
        stringResource(R.string.sync_disconnect_note),
        Modifier.padding(top = Spacing.medium),
        style = MaterialTheme.typography.bodySmall,
    )
    OutlinedButton(onClick = { disconnecting = true }, enabled = !sync.running) {
        Text(stringResource(R.string.sync_disconnect))
    }
    if (disconnecting) {
        AlertDialog(
            onDismissRequest = { disconnecting = false },
            title = { Text(stringResource(R.string.sync_disconnect_title)) },
            text = { Text(stringResource(R.string.sync_disconnect_choice)) },
            confirmButton = {
                TextButton(
                    onClick = {
                        disconnecting = false
                        sync.syncThenDisconnect()
                    },
                ) { Text(stringResource(R.string.sync_then_disconnect)) }
            },
            dismissButton = {
                Column(horizontalAlignment = Alignment.End) {
                    TextButton(
                        onClick = {
                            disconnecting = false
                            sync.disconnect()
                        },
                    ) { Text(stringResource(R.string.sync_disconnect_without)) }
                    TextButton(onClick = { disconnecting = false }) {
                        Text(stringResource(R.string.cancel))
                    }
                }
            },
        )
    }
}

/** Shown over any screen: nothing is removed without this approval. */
@Composable
fun DeletionApproval(sync: SyncController) {
    val batch = sync.result?.deletions ?: return
    if (sync.running) return
    AlertDialog(
        onDismissRequest = { sync.declineDeletions() },
        title = {
            Text(
                pluralStringResource(
                    R.plurals.sync_remove_title,
                    batch.total.toInt(),
                    batch.count,
                    batch.total,
                ),
            )
        },
        text = { Text(stringResource(R.string.sync_remove_message)) },
        confirmButton = {
            TextButton(onClick = { sync.confirmDeletions(batch) }) {
                Text(stringResource(R.string.sync_remove))
            }
        },
        dismissButton = {
            TextButton(onClick = { sync.declineDeletions() }) {
                Text(stringResource(R.string.cancel))
            }
        },
    )
}

/** Both versions, read only, and what to keep. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ConflictScreen(sync: SyncController, pair: ConflictPair) {
    var choice by remember(pair) { mutableStateOf(ConflictChoice.KeepBoth) }
    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.sync_two_versions, pair.original.meta.title)) },
                navigationIcon = {
                    TextButton(onClick = { sync.decideLater() }) {
                        Text(stringResource(R.string.sync_decide_later))
                    }
                },
            )
        },
    ) { padding ->
        Column(
            Modifier
                .padding(padding)
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(Spacing.medium),
        ) {
            sync.result?.let {
                Text(it.message, Modifier.semantics { liveRegion = LiveRegionMode.Polite })
            }
            Version(stringResource(R.string.sync_this_version), pair.copy.text)
            Version(stringResource(R.string.sync_other_version), pair.original.text)
            if (pair.held) {
                Text(stringResource(R.string.sync_copy_held))
                Button(onClick = { sync.syncAndReview(pair.info) }, enabled = !sync.running) {
                    Text(stringResource(R.string.sync_now))
                }
            } else {
                ConflictChoice.entries.forEach { option ->
                    Row(
                        Modifier
                            .fillMaxWidth()
                            .minimumInteractiveComponentSize()
                            .selectable(choice == option, role = Role.RadioButton) { choice = option },
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        RadioButton(selected = choice == option, onClick = null, Modifier.padding(Spacing.small))
                        Text(
                            stringResource(
                                when (option) {
                                    ConflictChoice.KeepBoth -> R.string.sync_keep_both
                                    ConflictChoice.KeepThisDevice -> R.string.sync_keep_this
                                    ConflictChoice.KeepOther -> R.string.sync_keep_other
                                },
                            ),
                        )
                    }
                }
                Button(onClick = { sync.resolve(choice) }, enabled = !sync.running) {
                    Text(stringResource(R.string.sync_apply))
                }
            }
        }
    }
}

/** A conflict with nothing to choose: what is left, and Dismiss. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun IncompleteConflictScreen(sync: SyncController, conflict: IncompleteConflict) {
    var confirming by rememberSaveable { mutableStateOf(false) }
    val info = conflict.info
    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.sync_needs_review)) },
                navigationIcon = {
                    TextButton(onClick = { sync.decideLater() }) {
                        Text(stringResource(R.string.sync_decide_later))
                    }
                },
            )
        },
    ) { padding ->
        Column(
            Modifier
                .padding(padding)
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(Spacing.medium),
        ) {
            sync.result?.let {
                Text(it.message, Modifier.semantics { liveRegion = LiveRegionMode.Polite })
            }
            Text(
                stringResource(if (info.pending) R.string.sync_not_written else R.string.sync_missing_version),
                Modifier.padding(bottom = Spacing.medium),
            )
            Remaining(info.copyPath, conflict.copy?.text)
            Remaining(info.path, conflict.original?.text)
            if (!info.pending) {
                Button(onClick = { confirming = true }, enabled = !sync.running) {
                    Text(stringResource(R.string.sync_dismiss))
                }
            }
        }
    }
    if (confirming) {
        AlertDialog(
            onDismissRequest = { confirming = false },
            text = { Text(stringResource(R.string.sync_dismiss_confirm)) },
            confirmButton = {
                TextButton(
                    onClick = {
                        confirming = false
                        sync.dismiss()
                    },
                ) { Text(stringResource(R.string.sync_dismiss)) }
            },
            dismissButton = {
                TextButton(onClick = { confirming = false }) { Text(stringResource(R.string.cancel)) }
            },
        )
    }
}

@Composable
private fun Remaining(path: String, text: String?) {
    if (text == null) {
        Text(stringResource(R.string.sync_not_available, path), Modifier.padding(bottom = Spacing.medium))
    } else {
        Version(stringResource(R.string.sync_still_here, path), text)
    }
}

@Composable
private fun Version(header: String, text: String) {
    Text(header, Modifier.asHeading(), style = MaterialTheme.typography.titleMedium)
    Card(Modifier.fillMaxWidth().padding(bottom = Spacing.medium)) {
        SelectionContainer { Text(text, Modifier.padding(Spacing.medium)) }
    }
}
