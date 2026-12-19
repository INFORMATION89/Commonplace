package org.commonplace.android.ui

import android.text.format.DateFormat
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExtendedFloatingActionButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.SwipeToDismissBox
import androidx.compose.material3.SwipeToDismissBoxValue
import androidx.compose.material3.rememberSwipeToDismissBoxState
import androidx.compose.material3.ListItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SearchBarDefaults
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TextField
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isCtrlPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import dev.chrisbanes.haze.HazeInput
import dev.chrisbanes.haze.blur.HazeBlurDefaults
import dev.chrisbanes.haze.blur.HazeBlurStyle
import dev.chrisbanes.haze.blur.HazeColorEffect
import dev.chrisbanes.haze.blur.hazeBlur
import dev.chrisbanes.haze.hazeSource
import dev.chrisbanes.haze.rememberHazeState
import kotlinx.coroutines.awaitCancellation
import org.commonplace.android.NotesSession
import org.commonplace.android.R
import org.commonplace.core.GroupKind
import org.commonplace.core.NoteGroup
import org.commonplace.core.NoteHit
import java.time.YearMonth
import java.time.format.DateTimeFormatter

const val SEARCH_TAG = "search"
const val LIST_TAG = "notes"
const val NOTE_ROW_TAG = "note-row"
private const val NOTE_CONTENT = "note"

@Composable
fun NotesScreen(session: NotesSession, snackbar: SnackbarHostState, position: LazyListState, blur: Boolean) {
    val focus = remember { FocusRequester() }
    val haze = rememberHazeState()
    val scrolled by remember(position) { derivedStateOf { position.canScrollBackward } }
    val useBlur = blur && HazeBlurDefaults.isBlurEnabledByDefault()
    val surface = MaterialTheme.colorScheme.surface
    val style = remember(surface) {
        HazeBlurStyle {
            backgroundColor(surface)
            colorEffects(listOf(HazeColorEffect.tint(surface.copy(alpha = HEADER_TINT_ALPHA))))
            fallbackColorEffect(HazeColorEffect.tint(surface))
        }
    }
    val header = when {
        useBlur && scrolled -> Modifier.hazeBlur(HazeInput.Sources(haze), style)
        scrolled -> Modifier.background(MaterialTheme.colorScheme.surfaceContainer)
        else -> Modifier.background(surface)
    }
    val density = LocalDensity.current
    var fabHeight by remember { mutableStateOf(0.dp) }
    Scaffold(
        modifier = Modifier.imePadding().onPreviewKeyEvent {
            when {
                !it.isCtrlPressed || it.type != KeyEventType.KeyDown -> false
                it.key == Key.F -> {
                    focus.requestFocus()
                    true
                }
                it.key == Key.N -> {
                    session.newNote()
                    true
                }
                else -> false
            }
        },
        topBar = { LibraryHeader(session, focus, header) },
        floatingActionButton = {
            ExtendedFloatingActionButton(
                onClick = { session.newNote() },
                modifier = Modifier.onSizeChanged { fabHeight = with(density) { it.height.toDp() } },
                expanded = !scrolled,
                icon = { Icon(painterResource(R.drawable.add), stringResource(R.string.new_note)) },
                text = { Text(stringResource(R.string.new_note)) },
            )
        },
        snackbarHost = { SnackbarHost(snackbar) },
    ) { padding ->
        if (session.groups.isEmpty()) {
            if (!session.searching && session.notice == null) {
                if (session.query.isBlank()) {
                    EmptyState(
                        stringResource(R.string.no_notes),
                        Modifier.padding(padding),
                        stringResource(R.string.empty_library_body),
                    )
                } else {
                    EmptyState(
                        stringResource(R.string.no_matches),
                        Modifier.padding(padding),
                        stringResource(R.string.empty_search_body),
                    )
                }
            }
        } else {
            val source = if (useBlur) Modifier.hazeSource(haze) else Modifier
            NoteList(
                session, position, source,
                // Content padding, not layout padding, so notes scroll under the header
                // and the blur has something to sample. Sticky headings pin below it.
                PaddingValues(
                    top = padding.calculateTopPadding(),
                    bottom = padding.calculateBottomPadding() + fabHeight + Spacing.extraLarge,
                ),
            )
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun LibraryHeader(session: NotesSession, focus: FocusRequester, modifier: Modifier) {
    val count = session.groups.sumOf { it.notes.size }
    val summary = when {
        session.searching -> stringResource(R.string.searching)
        session.query.isNotBlank() -> pluralStringResource(R.plurals.found_count, count, count)
        else -> pluralStringResource(R.plurals.notes_count, count, count)
    }
    val manager = LocalFocusManager.current
    Column(modifier) {
        TopAppBar(
            title = { Text(stringResource(R.string.notes_title)) },
            subtitle = { Text(summary, Modifier.semantics { liveRegion = LiveRegionMode.Polite }) },
            colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
            actions = {
                IconButton(onClick = { session.showDeleted() }) {
                    Icon(painterResource(R.drawable.delete_history), stringResource(R.string.recently_deleted))
                }
            },
        )
        val searchColors = SearchBarDefaults.colors()
        TextField(
            value = session.query,
            onValueChange = { session.search(it) },
            placeholder = { Text(stringResource(R.string.search_notes)) },
            leadingIcon = { Icon(painterResource(R.drawable.search), null) },
            trailingIcon = {
                if (session.query.isNotEmpty()) {
                    IconButton(onClick = { session.search("") }) {
                        Icon(painterResource(R.drawable.close), stringResource(R.string.clear_search))
                    }
                }
            },
            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
            keyboardActions = KeyboardActions(onSearch = { manager.clearFocus() }),
            singleLine = true,
            colors = searchColors.inputFieldColors.copy(
                focusedContainerColor = searchColors.containerColor,
                unfocusedContainerColor = searchColors.containerColor,
                focusedIndicatorColor = Color.Transparent,
                unfocusedIndicatorColor = Color.Transparent,
            ),
            shape = SearchBarDefaults.inputFieldShape,
            modifier = Modifier.fillMaxWidth().padding(horizontal = Spacing.medium)
                .padding(bottom = Spacing.small).focusRequester(focus).testTag(SEARCH_TAG),
        )
        NoticeCard(session.notice, session::dismissNotice)
    }
}

@Composable
private fun NoteList(session: NotesSession, position: LazyListState, modifier: Modifier, padding: PaddingValues) {
    val groups = session.groups
    val indices = remember(groups) {
        buildMap {
            groups.forEach { group ->
                put(group.key, size)
                group.notes.forEach { put(it.meta.id, size) }
            }
        }
    }
    // LazyColumn keeps the first key on ordinary changes. If it disappears, retain the
    // next surviving note (or the previous one at the end), even across section changes.
    SideEffect {
        val first = position.firstVisibleItemIndex
        val visible = position.layoutInfo.visibleItemsInfo
        val anchor = visible.firstOrNull { it.index == first }
        if (anchor != null) {
            val retained = indices[anchor.key]
            if (retained != null && retained != first) {
                position.requestScrollToItem(retained, position.firstVisibleItemScrollOffset)
            } else if (retained == null) {
                // A sticky heading can still be in visibleItemsInfo after its rows
                // have scrolled past it. Only notes can serve as a neighboring anchor.
                val survivors = visible.filter { it.contentType == NOTE_CONTENT && it.key in indices }
                val neighbor = survivors.firstOrNull { it.index > first }
                    ?: survivors.lastOrNull { it.index < first }
                val index = indices[neighbor?.key] ?: first.coerceAtMost(indices.size - 1)
                position.requestScrollToItem(index)
            }
        }
    }
    // A folder only earns its line when two results share a title (the design's rule).
    val repeated = remember(groups) {
        groups.flatMap { it.notes }.groupingBy { it.meta.title }.eachCount()
            .filterValues { it > 1 }.keys
    }
    LazyColumn(modifier.fillMaxSize().testTag(LIST_TAG), state = position, contentPadding = padding) {
        groups.forEach { group ->
            stickyHeader(key = group.key, contentType = "heading") {
                Text(
                    group.label(),
                    Modifier.fillMaxWidth()
                        .background(MaterialTheme.colorScheme.surfaceContainerLow)
                        // Shield the row underneath while leaving the list's drag handling intact.
                        .pointerInput(Unit) { awaitCancellation() }
                        .padding(horizontal = Spacing.medium, vertical = Spacing.small)
                        .semantics { heading() },
                    style = MaterialTheme.typography.titleMediumEmphasized,
                    color = MaterialTheme.colorScheme.onSurface,
                )
            }
            itemsIndexed(group.notes, key = { _, hit -> hit.meta.id }, contentType = { _, _ -> NOTE_CONTENT }) { index, hit ->
                Column(
                    Modifier.animateItem(
                        fadeInSpec = null,
                        placementSpec = MaterialTheme.motionScheme.defaultSpatialSpec(),
                        fadeOutSpec = null,
                    ),
                ) {
                    NoteRow(session, hit, repeated)
                    if (index < group.notes.lastIndex) {
                        // M3 list divider insets: 16 dp from the leading edge, 24 from the trailing.
                        HorizontalDivider(Modifier.padding(start = Spacing.medium, end = Spacing.large))
                    }
                }
            }
        }
    }
}

@Composable
private fun NoteRow(session: NotesSession, hit: NoteHit, repeated: Set<String>) {
    val note = hit.meta
    val folder = note.path.substringBeforeLast('/', "")
    val menu = remember { mutableStateOf(false) }
    val dismiss = rememberSwipeToDismissBoxState(
        confirmValueChange = { value ->
            when (value) {
                SwipeToDismissBoxValue.StartToEnd -> session.togglePin(note.id)
                SwipeToDismissBoxValue.EndToStart -> session.delete(note.id)
                SwipeToDismissBoxValue.Settled -> {}
            }
            // The list moves or keeps the row itself; never leave it dismissed.
            false
        },
    )
    SwipeToDismissBox(
        state = dismiss,
        backgroundContent = { SwipeBackground(dismiss.dismissDirection) },
    ) {
        ListItem(
            onClick = { session.openNote(note.id) },
            onLongClick = { menu.value = true },
            onLongClickLabel = stringResource(R.string.more),
            modifier = Modifier.testTag(NOTE_ROW_TAG).semantics { stateDescription = note.path },
            supportingContent = when {
                note.title in repeated && folder.isNotEmpty() -> {
                    {
                        Text(
                            folder,
                            style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }
                hit.preview.isNotBlank() -> {
                    {
                        Text(
                            hit.preview,
                            style = MaterialTheme.typography.bodyMedium,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }
                else -> null
            },
            trailingContent = {
                NoteMenu(
                    title = note.title,
                    pinned = note.id in session.pinned,
                    onTogglePin = { session.togglePin(note.id) },
                    onRename = { session.rename(note.id, it) },
                    onDelete = { session.delete(note.id) },
                    expanded = menu,
                )
            },
        ) {
            Text(
                note.title,
                style = MaterialTheme.typography.titleMedium,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

/** What a row reveals while it is dragged: delete on the end, pin or unpin on the start. */
@Composable
private fun SwipeBackground(direction: SwipeToDismissBoxValue) {
    when (direction) {
        SwipeToDismissBoxValue.StartToEnd -> SwipeReveal(
            container = MaterialTheme.colorScheme.secondaryContainer,
            content = MaterialTheme.colorScheme.onSecondaryContainer,
            icon = R.drawable.push_pin,
            label = R.string.pin,
            atStart = true,
        )
        SwipeToDismissBoxValue.EndToStart -> SwipeReveal(
            container = MaterialTheme.colorScheme.errorContainer,
            content = MaterialTheme.colorScheme.onErrorContainer,
            icon = R.drawable.delete,
            label = R.string.delete,
            atStart = false,
        )
        SwipeToDismissBoxValue.Settled -> Unit
    }
}

@Composable
private fun SwipeReveal(container: Color, content: Color, icon: Int, label: Int, atStart: Boolean) {
    Row(
        Modifier.fillMaxSize().background(container).padding(horizontal = Spacing.large),
        horizontalArrangement = if (atStart) Arrangement.Start else Arrangement.End,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(painterResource(icon), stringResource(label), tint = content)
    }
}

private val NoteGroup.key get() = "$kind-$year-$month"

@Composable
private fun NoteGroup.label() = when (kind) {
    GroupKind.PINNED -> stringResource(R.string.pinned)
    GroupKind.TODAY -> stringResource(R.string.today)
    GroupKind.YESTERDAY -> stringResource(R.string.yesterday)
    GroupKind.PREVIOUS7_DAYS -> stringResource(R.string.previous_week)
    GroupKind.PREVIOUS30_DAYS -> stringResource(R.string.previous_month)
    GroupKind.RESULTS -> stringResource(R.string.results)
    GroupKind.MONTH -> {
        val locale = LocalConfiguration.current.locales[0]
        val format = remember(locale) {
            DateTimeFormatter.ofPattern(DateFormat.getBestDateTimePattern(locale, "yMMMM"), locale)
        }
        YearMonth.of(year, month.toInt()).format(format)
    }
}
