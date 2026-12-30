package org.commonplace.android.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.isImeVisible
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ListItem
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.material3.FloatingToolbarDefaults
import androidx.compose.material3.ExperimentalMaterial3ExpressiveApi
import androidx.compose.foundation.shape.CornerBasedShape
import androidx.compose.foundation.shape.CornerSize
import androidx.compose.foundation.shape.RoundedCornerShape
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
import androidx.compose.runtime.key
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import android.view.ViewGroup
import androidx.compose.ui.viewinterop.AndroidView
import dev.chrisbanes.haze.HazeInput
import dev.chrisbanes.haze.HazeState
import dev.chrisbanes.haze.blur.HazeBlurDefaults
import dev.chrisbanes.haze.blur.HazeBlurStyle
import dev.chrisbanes.haze.blur.HazeColorEffect
import dev.chrisbanes.haze.blur.hazeBlur
import dev.chrisbanes.haze.rememberHazeState
import org.commonplace.android.MentionHit
import org.commonplace.android.Notice
import org.commonplace.android.NotesSession
import org.commonplace.android.R
import org.commonplace.android.SaveState
import org.commonplace.android.WritingHost

// The floating bar's height plus its margin: only place it when it fits on screen.
private val toolbarClearance = 80.dp

/** The docked bar sits on the keyboard: rounded on top, flush with it below. */
@Composable
private fun keyboardBarShape(): Shape {
    val large = MaterialTheme.shapes.large as CornerBasedShape
    return RoundedCornerShape(
        topStart = large.topStart,
        topEnd = large.topEnd,
        bottomEnd = CornerSize(0.dp),
        bottomStart = CornerSize(0.dp),
    )
}

/** The writing experience: the shared editor page, its formatting toolbar and its save state. */
@Composable
internal fun WritingScreen(notes: NotesSession, host: WritingHost, snackbar: SnackbarHostState) {
    val note = notes.open ?: return
    LaunchedEffect(note.document) { host.ensureOpen() }
    var menu by remember { mutableStateOf(false) }
    val haze = rememberHazeState()
    var noticeDetails by remember { mutableStateOf(false) }
    BackHandler {
        when {
            menu -> menu = false
            host.mentions != null -> host.dismissMentions()
            else -> host.back()
        }
    }
    if (host.missing != null) {
        AlertDialog(
            onDismissRequest = { host.missingMention(null) },
            title = { Text(stringResource(R.string.mention_missing)) },
            confirmButton = {
                TextButton(onClick = { host.missingMention("choose") }) { Text(stringResource(R.string.mention_choose)) }
            },
            dismissButton = {
                TextButton(onClick = { host.missingMention("remove") }) { Text(stringResource(R.string.mention_plain)) }
            },
        )
    }
    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Text(
                        stringResource(
                            when (host.progress) {
                                SaveState.Saved -> R.string.state_saved
                                SaveState.Saving -> R.string.state_saving
                                SaveState.Failed -> R.string.state_failed
                                SaveState.Conflict -> R.string.state_conflict
                                SaveState.Waiting -> R.string.state_waiting
                            },
                        ),
                        style = MaterialTheme.typography.labelLarge,
                    )
                },
                navigationIcon = {
                    IconButton(onClick = { host.back() }) {
                        Icon(painterResource(R.drawable.arrow_back), stringResource(R.string.back))
                    }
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
                // The formatting bar belongs to the keyboard: no keyboard, no bar.
                val showToolbar = host.opened && WindowInsets.isImeVisible && host.mentions == null
                val bottom = host.selection?.optDouble("bottom")?.takeIf { it.isFinite() }?.toFloat()?.dp
                val floatAt = bottom?.plus(Spacing.medium)?.takeIf {
                    host.floating && it >= Spacing.medium && it + toolbarClearance < maxHeight
                }
                Column(Modifier.fillMaxSize()) {
                    host.page?.let { page ->
                        val view = page.view
                        key(view) {
                            AndroidView(
                                factory = {
                                    (view.parent as? ViewGroup)?.removeView(view)
                                    view
                                },
                                modifier = Modifier.fillMaxWidth().weight(1f),
                            )
                        }
                    } ?: Spacer(Modifier.weight(1f))
                    // The mention list takes the formatting bar's place, just above the keyboard.
                    host.mentions?.let { MentionList(host, it, Modifier.heightIn(max = this@BoxWithConstraints.maxHeight / 2)) }
                    if (showToolbar && floatAt == null) {
                        FormattingToolbar(host, Modifier.align(Alignment.CenterHorizontally))
                    }
                }
                if (showToolbar && floatAt != null) {
                    FormattingToolbar(host, Modifier.align(Alignment.TopCenter).offset(y = floatAt), haze)
                }
            }
        }
    }
}

@Composable
private fun MentionList(host: WritingHost, notes: List<MentionHit>, modifier: Modifier) {
    if (notes.isEmpty()) {
        Text(
            stringResource(R.string.no_matches),
            Modifier.padding(Spacing.medium),
            style = MaterialTheme.typography.bodyMedium,
        )
    }
    LazyColumn(modifier.fillMaxWidth()) {
        itemsIndexed(notes) { index, note ->
            ListItem(
                onClick = { host.chooseMention(index) },
                modifier = Modifier.semantics { selected = index == host.mentionIndex },
                supportingContent = if (note.where.isEmpty()) null else { { Text(note.where) } },
            ) { Text(note.title) }
        }
    }
}

private data class Command(val id: String, val label: Int, val icon: Int)

private val commands = listOf(
    Command("bold", R.string.writing_bold, R.drawable.format_bold),
    Command("italic", R.string.writing_italic, R.drawable.format_italic),
    Command("task", R.string.writing_task, R.drawable.checklist),
    Command("undo", R.string.undo, R.drawable.undo),
    Command("redo", R.string.writing_redo, R.drawable.redo),
)

private fun WritingHost.enabled(id: String) = commands.optJSONObject(id)?.optBoolean("enabled") == true

@OptIn(ExperimentalMaterial3ExpressiveApi::class)
@Composable
private fun FormattingToolbar(host: WritingHost, modifier: Modifier, haze: HazeState? = null) {
    // The five commands fit a phone's width as icons; source mode only needs undo and redo.
    val visible = if (host.source) commands.takeLast(2) else commands
    val container = MaterialTheme.colorScheme.surfaceContainer
    // Haze can sample what was drawn before it, so only the floating bar, over the page, is blurred.
    val useBlur = haze != null && HazeBlurDefaults.isBlurEnabledByDefault()
    val style = remember(container) {
        HazeBlurStyle {
            backgroundColor(container)
            colorEffects(listOf(HazeColorEffect.tint(container.copy(alpha = OVERLAY_TINT_ALPHA))))
            fallbackColorEffect(HazeColorEffect.tint(container))
        }
    }
    HorizontalFloatingToolbar(
        expanded = true,
        modifier = modifier.fillMaxWidth().then(
            if (haze != null && useBlur) Modifier.hazeBlur(HazeInput.Backdrop(haze), style) else Modifier,
        ),
        // No vertical padding: the 48 dp touch targets are the shortest the component allows.
        contentPadding = PaddingValues(horizontal = Spacing.medium),
        shape = if (haze == null) keyboardBarShape() else FloatingToolbarDefaults.ContainerShape,
        colors = FloatingToolbarDefaults.standardFloatingToolbarColors(
            toolbarContainerColor = if (useBlur) Color.Transparent else container,
        ),
    ) {
        Row(
            Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceEvenly,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            for (command in visible) {
                val active = host.commands.optJSONObject(command.id)?.opt("active")
                val mixed = stringResource(R.string.writing_mixed)
                IconButton(
                    onClick = { host.run(command.id) },
                    enabled = host.enabled(command.id),
                    modifier = Modifier.semantics {
                        selected = active == true
                        if (active == "mixed") stateDescription = mixed
                    },
                ) {
                    Icon(painterResource(command.icon), stringResource(command.label))
                }
            }
        }
    }
}
