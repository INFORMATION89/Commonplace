package org.commonplace.android

import android.os.Bundle
import android.view.ViewGroup
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3ExpressiveApi
import androidx.compose.material3.HorizontalFloatingToolbar
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.lifecycleScope
import org.commonplace.android.ui.CommonplaceTheme
import org.commonplace.android.ui.NotesApp
import org.commonplace.android.ui.NoticeCard
import org.commonplace.android.ui.Spacing

class WritingActivity : ComponentActivity() {
    private val session get() = (application as CommonplaceApp).session
    private val sync get() = (application as CommonplaceApp).sync
    private lateinit var host: WritingHost

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        host = WritingHost(this, session, lifecycleScope)
        setContent {
            CommonplaceTheme {
                NotesApp(session, sync, blur = true) { snackbar -> WritingScreen(session, host, snackbar) }
            }
        }
    }

    override fun onStart() {
        super.onStart()
        if (session.open == null) session.refresh()
    }

    override fun onStop() {
        host.save(background = true)
        super.onStop()
    }

    override fun onDestroy() {
        host.dispose()
        super.onDestroy()
    }
}

private val toolbarClearance = 80.dp
private val narrowToolbar = 390.dp

@Composable
private fun WritingScreen(notes: NotesSession, host: WritingHost, snackbar: SnackbarHostState) {
    val note = notes.open ?: return
    LaunchedEffect(note.document) { host.ensureOpen() }
    var menu by remember { mutableStateOf(false) }
    var noticeDetails by remember { mutableStateOf(false) }
    BackHandler {
        if (menu) menu = false else host.back()
    }
    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Text(stringResource(when (host.progress) {
                        SaveState.Saved -> R.string.state_saved
                        SaveState.Saving -> R.string.state_saving
                        SaveState.Failed -> R.string.state_failed
                        SaveState.Conflict -> R.string.state_conflict
                        SaveState.Waiting -> R.string.state_waiting
                    }), style = MaterialTheme.typography.labelLarge)
                },
                navigationIcon = {
                    TextButton(onClick = { host.back() }) { Text(stringResource(R.string.back)) }
                },
                actions = {
                    IconButton(enabled = host.opened, onClick = { menu = true }) {
                        Icon(painterResource(R.drawable.more_vert), stringResource(R.string.more))
                    }
                    DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                        val sourceLabel = if (host.source) R.string.writing_live else R.string.writing_source
                        DropdownMenuItem(text = { Text(stringResource(sourceLabel)) }, onClick = {
                            menu = false
                            host.run("source")
                        })
                        val placement = if (host.floating) R.string.writing_dock else R.string.writing_float
                        DropdownMenuItem(text = { Text(stringResource(placement)) }, onClick = {
                            menu = false
                            host.floating = !host.floating
                        })
                        for (command in commands) {
                            DropdownMenuItem(
                                text = { Text(stringResource(command.label)) },
                                enabled = host.enabled(command.id),
                                onClick = { menu = false; host.run(command.id) },
                            )
                        }
                    }
                },
            )
        },
        snackbarHost = { SnackbarHost(snackbar) },
    ) { padding ->
        Column(Modifier.fillMaxSize().padding(padding).consumeWindowInsets(padding).imePadding()) {
            notes.notice?.let { notice ->
                Row(
                    Modifier.fillMaxWidth().padding(horizontal = Spacing.medium),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    val label = if (notice is Notice.Conflict) R.string.state_conflict else R.string.writing_notice
                    Text(stringResource(label), Modifier.weight(1f), style = MaterialTheme.typography.bodySmall)
                    TextButton(onClick = { noticeDetails = true }) { Text(stringResource(R.string.writing_details)) }
                }
                if (noticeDetails) {
                    AlertDialog(
                        onDismissRequest = { noticeDetails = false },
                        confirmButton = {},
                        text = {
                            NoticeCard(notice, { noticeDetails = false; notes.dismissNotice() }, notes::syncFromNotice)
                        },
                    )
                }
            }
            host.problem?.let { message ->
                Row(
                    Modifier.fillMaxWidth().padding(horizontal = Spacing.medium),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(stringResource(message), Modifier.weight(1f), style = MaterialTheme.typography.bodySmall)
                    if (!host.opened || host.progress == SaveState.Failed) {
                        TextButton(onClick = host::retry) { Text(stringResource(R.string.writing_retry)) }
                    } else {
                        TextButton(onClick = host::dismissProblem) { Text(stringResource(R.string.dismiss)) }
                    }
                }
            }
            BoxWithConstraints(Modifier.fillMaxWidth().weight(1f)) {
                val scale = LocalDensity.current.fontScale.coerceAtLeast(1f)
                val wide = maxWidth >= narrowToolbar * scale
                val bottom = host.selection?.optDouble("bottom")?.takeIf { it.isFinite() }?.toFloat()?.dp
                val floatAt = bottom?.plus(Spacing.medium)?.takeIf {
                    host.floating && it >= Spacing.medium && it + toolbarClearance < maxHeight
                }
                Column(Modifier.fillMaxSize()) {
                    host.page?.let { page ->
                        val view = page.view
                        androidx.compose.runtime.key(view) {
                            AndroidView(
                                factory = {
                                    (view.parent as? ViewGroup)?.removeView(view)
                                    view
                                },
                                modifier = Modifier.fillMaxWidth().weight(1f),
                            )
                        }
                    } ?: androidx.compose.foundation.layout.Spacer(Modifier.weight(1f))
                    if (host.opened && floatAt == null) {
                        FormattingToolbar(host, wide, Modifier.align(Alignment.CenterHorizontally))
                    }
                }
                if (host.opened && floatAt != null) {
                    FormattingToolbar(host, wide, Modifier.align(Alignment.TopCenter).offset(y = floatAt))
                }
            }
        }
    }
}

private data class Command(val id: String, val label: Int)
private val commands = listOf(
    Command("bold", R.string.writing_bold),
    Command("italic", R.string.writing_italic),
    Command("task", R.string.writing_task),
    Command("undo", R.string.undo),
    Command("redo", R.string.writing_redo),
)

private fun WritingHost.enabled(id: String) = commands.optJSONObject(id)?.optBoolean("enabled") == true

@OptIn(ExperimentalMaterial3ExpressiveApi::class)
@Composable
private fun FormattingToolbar(host: WritingHost, wide: Boolean, modifier: Modifier) {
    val visible = if (host.source) commands.takeLast(2) else if (wide) commands else commands.take(3)
    HorizontalFloatingToolbar(expanded = true, modifier = modifier) {
        Row(horizontalArrangement = Arrangement.Center) {
            for (command in visible) {
                val active = host.commands.optJSONObject(command.id)?.opt("active")
                val mixed = stringResource(R.string.writing_mixed)
                TextButton(
                    onClick = { host.run(command.id) },
                    enabled = host.enabled(command.id),
                    modifier = Modifier.semantics {
                        selected = active == true
                        if (active == "mixed") stateDescription = mixed
                    },
                ) { Text(stringResource(command.label)) }
            }
        }
    }
}
