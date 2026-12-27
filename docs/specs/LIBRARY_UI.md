# Library UI: behaviour on every platform

Shared design targets for the sidebar, list and note. Platform availability varies. See [desktop](../DESIGN_DESKTOP.md) and [mobile](../DESIGN_MOBILE.md) for the current scope.

Alignment with later owner decisions · Model: GPT-6

The Mac layout follows D-061, D-089, D-100, D-101 and the [D-109 toolbar addendum](../DECISIONS.md#d-109-addendum--mac-toolbar-and-style-choices-owner-decision).
See [status](../STATUS.md) for where the work stands.

On Mac follow the [approved presentation and selection rules](../DECISIONS.md#d-032-addendum--mac-list-presentation-and-selection). Check the [control placement map](../LIST_AND_CANVAS.md#mac-control-placement) before changing a button. Use the approved positions as each feature becomes available. Model: GPT-6.

Decisions behind it: [D-055 to D-059](../DECISIONS.md). Writing-area behaviour is in [EDITOR_HOST](EDITOR_HOST.md); the
rules every screen is checked against are in [KNOWN_MISTAKES](../KNOWN_MISTAKES.md).

## 1. Three columns

| Column | Holds | Hideable |
| --- | --- | --- |
| **Sidebar** | Library destinations and the section and notebook tree. On Mac, the tree heading has one add menu. | Yes |
| **List** | Search, then rows grouped by date with Pinned first. The approved Mac layout puts New Note at the top right above search. | Yes (with the sidebar already hidden) |
| **Note** | The title, the writing area, and the note's own commands in "…". | Never |

The Mac sidebar has no Commands section under the D-055 follow-up. The collection heading’s add menu creates sections and notebooks. The note list provides New Note and search. Other platforms follow their current contracts. The note's "…" menu holds only note commands: rename, find in note, outline, info, Markdown
source, copy and paste as Markdown, Focus (one switch).

### Hide states

Three states, in this order: **all three**, **hide sidebar** (list and note), **note only**.

- The person chooses; the app remembers the choice per window.
- A narrow window chooses for itself and tells nobody: it never shows more columns than the minimum widths allow
  (minimum note width first, then list, then sidebar). The remembered choice returns when the window is wide again.
- A toolbar control steps through the states; the menu names each one (Show/Hide Sidebar, Show/Hide Note List).
- Focus on Mac follows D-082, D-089 and D-104. Remember Hide Interface, paragraph emphasis and typewriter scrolling independently. Hiding the interface keeps the writing width steady and leaves only the toolbar exit where supported. Before macOS 15 the toolbar hides. Restore the prior pane choices on exit.
- Hiding a column never loses a message: errors and Undo show over the writing area, whatever is hidden.

## 2. Search

- The search field sits below the list title and actions. Search matches every word in titles or text in any order. All Notes searches the library. On Mac, starting inside a notebook defaults to that notebook. Show the scope and offer All Notes without retyping. [Owner-approved book navigation](../DECISIONS.md#d-032-addendum--browsing-books-on-mac) · Model: GPT-6.3 Astra.
- **⌘F / Ctrl+F follows keyboard focus, never the pointer.** With focus in the list or sidebar it searches notes. With focus in the
  note it finds in the note. Clicking a column, or Escape from the note (below), moves focus there first.
- Clearing the field restores the original list and filters. The field and the list never disagree. Making a new note where you are keeps the search and says “Created in …”; a new note that does not match is not added to the results. Type and color filters stay too, with the same message when they hide it. New Note Here in another place, or from Tasks, goes there and clears the search; Back returns it.
- The search words live once, in the model, not in the view.

## 3. Escape and moving between columns

As in Apple Notes, **Escape in the note only closes what is open** (a menu, panel, popup or the command list) **and then
collapses a selected range to where it ends** (the editor's own selection, which CodeMirror does not collapse on Escape by itself).
It **never moves the keyboard**. One press does the first thing that applies.

- **⌘Return moves the keyboard to the open note's row in the list** (Apple's Notes shortcut guide). It works even while a page is loading.
- **Tab** moves between the sidebar, the list and the search field where the platform's controls allow it.
- The list's focus is visible: the open row takes the system accent colour while the list has the keyboard.

## 4. Rows

Standard rows show a title, a useful preview when available and a distinguishing path. Mac Compact omits the preview. Selecting a row opens the note; the open note's row stays
highlighted. Hover highlights the row under the pointer (every list does).

| Action | Mouse / keyboard | Touch |
| --- | --- | --- |
| Open | Click, Return | Tap |
| Row menu | Right-click or Control-click: Open, Rename, Pin or Unpin, Show in Finder (desktop), Delete | Long press |
| Pin, Delete | Row menu. Delete key for deletion. | Swipe exposes configured actions. Mac defaults to Delete then Pin on the left swipe and Pin on the right swipe. |
| Full swipe | Mac uses native row actions under D-100 and D-101. | On Mac the first configured action runs. A deletion offers Undo. |

On Mac a row shows the title with its date (Show Dates, per Mac), the core's preview in Standard density (dropped when it only repeats the title) and the location only where it distinguishes notes. Pinned notes appear once, at the top, in every grouping. Search is one result list, newest first, whatever the grouping; clearing it restores the browsing order. Grouping and direction are saved per library.

Pin, Unpin, Delete and Undo change **rows, not the whole list**: the row moves to Pinned in one animated move, and an undone delete puts the row back where it was.

- Deleting always moves the note to Recently Deleted and shows an **Undo** ([D-080](../DECISIONS.md)): one line in a glass capsule with a plain Undo and a small close; it goes by itself after a configured time and stays while the pointer is over it.
- Pinned notes form a **Pinned** group in pin order while browsing. On Mac search shows each matching pin once among results with a pin symbol. Unpinning returns the note to its current sort position.
- A note deleted outside the app simply disappears from Pinned.
- Pins are stored by the core ([D-056](../DECISIONS.md)); grouping by date (Today, Yesterday, Previous 7 Days, Previous 30 Days, then
  months) is computed by the core as well ([D-059](../DECISIONS.md)), so every platform groups the same way.

## 4b. The list's look ([D-083](../DECISIONS.md))

The list is drawn in the window's colour. The place, the count and the search field sit in a translucent header over the rows,
which scroll under it. Section headings are bold and stay at the top while their rows scroll. Separators are thin and inset;
the selected row is rounded, in the accent colour while the list has the keyboard and grey otherwise.

## 4a. Keyboard summary

| Key | What it does |
| --- | --- |
| ⌘N / Ctrl+N | New note |
| ⌘F / Ctrl+F | Search notes or find in note, by focus |
| Escape | Close what is open, then collapse a selection; never moves focus |
| ⌘Return | Move focus to the open note's row in the list |
| Tab | In a plain paragraph: nothing, focus stays. **Escape then Tab** leaves the note (so the keyboard is never trapped) |
| ⌘K / Ctrl+K | Command palette ([D-057](../DECISIONS.md), [D-081](../DECISIONS.md)): Recent and Suggested when empty; Notes and Commands when typing; Return runs, Esc closes |
| ⇧⌘F | Enter or leave Focus Mode ([D-082](../DECISIONS.md)) |
| ⇧⌘P | Pin or unpin the open note |
| ⇧⌘K / Ctrl+Shift+K | Add link |
| ⌃⌘S | Hide or show the sidebar (Mac) |

Shared editor commands come from the editor catalogue. The Mac palette uses the native menus and their validation under D-081. Check platform availability before presenting shortcuts.
The table describes intended bindings. It does not establish that every client implements them.

## 5. The window title, as in Apple Notes ([D-061](../DECISIONS.md), replaces D-060)

- **No note name in the toolbar.** The window's own title is still the note's name (Window menu, Mission Control, VoiceOver) but is not drawn.
- **Above the list column: the current place** ("All Notes", "Recently Deleted") **with the note count as its subtitle** ("295 notes", "1 note", "N found" while searching). Plain text, no pill, no animation.
- The approved Mac follow-up groups plain save status and optional word count with small icons on the left. Keep the writing controls on the right. Keep controls steady during updates and leave room for save warnings.
- **Folder paths stay visible in list rows.** There is no breadcrumb and no scroll rule; the page sends the app no title-visibility event.

| Platform | Control |
| --- | --- |
| Mac | List-column header (title and count); toolbar label for the state; hidden window title |
| Android | List screen title and count; the note's top bar holds buttons and the state |
| Windows | List header with title and count; the state beside the command bar's buttons |

## 5a. Pictures in the note ([D-062](../DECISIONS.md))

Pictures sit on their own line and behave as blocks, the same on every platform (the editor is shared):

- **They never change while you type.** A picture is drawn again only when its own text, address or size changes; its proportions are remembered by address, so it never starts at another size. Typing above or below, or making a list item above, leaves it exactly as it was.
- **Drag the picture to move it**, the same way blocks move (one undo step; Escape cancels). A press that goes nowhere selects the whole line.
- **No caret beside a picture**, and the pointer is an arrow over it, a hand over the picture itself and a resize arrow only at its left and right edges.
- **No handle bars.** The edge is the control. The width in percent appears **only while it is being changed**, fading in; pressing an edge twice opens the list of sizes.

## 6. Native control on each platform

The behaviour above is shared. The controls are each platform's own ([D-003](../DECISIONS.md), plan §6).

| Part | Mac | Android | Windows |
| --- | --- | --- | --- |
| Three columns and hide states | `NavigationSplitView` with sidebar, content and detail | List-detail panes (`ListDetailPaneScaffold`); a navigation rail or drawer for the sidebar; one pane on a phone | `NavigationView` / `SplitView`: navigation pane, list pane, content |
| Sidebar | Source-list sidebar | Navigation rail or drawer | Navigation pane |
| Search field | Search field in the list's toolbar | Search bar at the top of the list pane | `AutoSuggestBox` at the top of the list |
| Row actions | Context menu; two-finger swipe | Long-press menu; swipe to reveal | Context menu; swipe with `SwipeControl` |
| Undo | Glass capsule over the writing area | Snackbar with Undo | `InfoBar` / teaching tip with Undo |
| Window title | Hidden document title for system UI. Place and count above the list. | Top app bar title and subtitle | Title bar text |
| Surfaces (bar, popover, card, menu) | System glass (macOS 26) or materials | Material 3 surfaces | Mica / acrylic |
| Reduce Motion | Respected everywhere | `ANIMATOR_DURATION_SCALE` and the accessibility setting | `UISettings.AnimationsEnabled` |

## 7. What is shared and what is not

Shared, built once: the writing area (CodeMirror), the library engine in the Rust core (saving, conflicts, search, looks, pins,
date grouping, Recently Deleted), the command list, the design tokens' names. Not shared: the frame around them. Logic that
Android or Windows would also need does not go in Swift.

## Mac List: places and history (Batch 2, built, not yet verified live)

- Browsing a section lists its sections, then its notebooks, above its notes, each with a symbol, name and note count. Click or Return opens one. A search shows notes only.
- While searching inside a place, "In <place> | All Notes" sets the scope.
- Back and Forward return to where a deliberate jump was made (a search result, Show in Section, a child row, a new section or notebook). Sidebar clicks and plain list selection are not recorded.
- Note commands never act on a note out of view: from list rows, the selection (none selected, none offered); from the sidebar, list header or search field, none; from the note, its ellipsis or the inspector, the open note. Rename, Note Info, Show in Section and Show in Finder need the open note to be that one target.
- The Notebooks heading is always shown, with New Section and New Notebook. A name already in use is refused, never turned into another role.

## Mac Quick Sticky (built, never run)

Model: Claude Sonnet 5.6. Depends on [contracts C and D](CORE_API.md#batch-2-additions-approved-d-114) for tint and destinations; Loose Notes capture alone needs neither.

1. Opening creates nothing. The first real input creates one note, and the typed text is held in the window until that succeeds. A never-edited capture leaves no file.
2. One save queue per draft, using the editor's normal save with `base_hash`. A conflict keeps both, as everywhere else.
3. One editor per note: Open in Commonplace saves, hands the note over and closes the capture. If the main window already shows it, the capture brings that forward.
4. Escape closes a child menu, then saves and closes the window. If it cannot save, the draft is kept; if the editor does not answer, the window stays once and says so. With the text in neither the note nor the draft, the window always stays, also when the main window takes the note over. Quitting waits once for that, or for a silent editor; a second quit goes through, and a later, new problem holds a quit again. The main editor and Quick Sticky are told separately. Typing not yet taken keeps the window or schedules another save. Command-Return saves and closes; a failed save keeps the window open and names the note.
5. Unsaved text is also written to a private file in the State folder (never the library, never logged) until the save succeeds, and offered again after a restart. A draft that cannot be written is tried again on every take and save, and never stops the save to the library; "kept on this Mac" is said only when it is true. Two drafts are listed separately; retry reuses the note already created.
6. Clearing a saved body never deletes the note.

Built: `Notes/QuickDraft.swift` and `Notes/QuickSession.swift` (the rules, with tests), `App/QuickSticky.swift` (window) and `App/GlobalShortcut.swift`. Drafts are one file per capture in `State/drafts`; File › Unfinished Quick Stickies lists them, and Quick Sticky brings forward the capture on screen, else the first unsaved one, else starts a new one. After a successful Done or close the next one is new. A draft that cannot be saved into the note open in the main window is reported, kept, and set aside while that note stays open. A crash between making the note and recording it in the draft leaves that first note empty and the retry makes a second holding the text: text is never lost. The core's create cannot take a chosen id, so the gap stays. A capture whose note was removed or moved to Recently Deleted makes a new note; the deleted one is left as it is, to be restored or not.

- The shortcut is unset until recorded in Settings › General, works only while Commonplace runs, and needs Command or Control. One already used by the menus or refused by the system is rejected. macOS does not report a shortcut another app already listens for, so both apps may react. The current shortcut is switched off while a new one is recorded.
- While the Quick Sticky window has the keyboard, editor commands act on it, and the main window's note commands are greyed.
- When the main window opens the capture's note, the capture saves and closes first.
- Paper ([D-116](../DECISIONS.md)): the frame wears the paper and the page a light tint of it, a little stronger than an open sticky's. Color offers Use Inherited. A row, the open sticky and Quick Sticky show the same hue; converting to a note removes it.
- Limits: The page's title field shows; a title typed there renames the note. Files cannot be added here; use Open in Commonplace. Looks chosen in this window are not saved.

This changes where recovery data lives, so it needs the independent safety review before building is called done.

## Mac Tasks and reminders (built, never run)

Model: Claude Sonnet 5.6. The list, its View Options, and Settings › Notifications are on. Set Due Date and Set Reminder (row menu, File menu) and completing a repeating task (from the list, a notification or the box in the note, with Undo; [D-116](../DECISIONS.md)) write dates into the task line ([D-115](../DECISIONS.md#d-115--task-scheduling-needs-no-obsidian-trial-2026-12-21-owner-decision)). Format: [CORE_API E](CORE_API.md#e-tasks-and-reminders-in-the-checkbox-line). A notification action acts only when exactly one open task still reads as it did when scheduled; otherwise it opens the note. State and limits: [handoff](../HANDOFF_LOG.md).

Model: Claude Sonnet 5.6. Inside a note, a task's dates read in words, deadline before reminder, also while the caret is in the task's title; they show exactly as written once the person goes into them or selects them (D-123). The stored text never changes, and markers that cannot be told apart or dates that do not exist stay as written. Schedule opens with the keyboard on the section asked for.

- A scheduled notification stores only the note's id. An action finds the task by matching the alert's identifier against the note's current lines; none or several opens the note and changes nothing.
- Rebuilds after saves are combined, unchanged waiting reminders are left alone, and nothing is cancelled or forgotten when a note could not be read.
- Identical open lines in one note keep separate alerts that only open the note, and share one "Alert on this device" choice. The sheet says so.
- macOS holds 64 waiting notifications. More are added while Commonplace is open (on a change, activation, wake, a new day or a clock change, and after the next one fires). Settings says how many of the upcoming ones are scheduled.
- Rows ([D-124](../DECISIONS.md)): closed, they show the title, then date, note name and bell or repeat marks. Overdue has a red heading and date, and VoiceOver says Overdue. The selected row is open, with Date, Reminder, Repeat and Note menus; arrows move it. Double-click or Return renames; a double click on a closed row's date opens the date panel. ⌘Return or Note opens the note beside the list.
- Headings show their count ("Today · 1"), read as "Today, 1 task".
- Menus: Date offers None, Today, Tomorrow, This Weekend (the coming Saturday, when it is neither), Next Week (the calendar's first weekday) and Custom…, keeping a due time. Reminder offers only moments still to come. Repeat without a date also dates the task today; Date None also ends a repeat.
- The date panel opens at its row, or beside the pointer from the menu bar. Unsaved choices are dropped when it closes.
- New Task (row, button or command) types into the list; Today dates it today, Upcoming tomorrow. Return adds and starts another; leaving with words adds; Escape discards. Quitting with words adds them first.
- Ticked rows wait about 2 seconds, restarted by each tick; changing view or search moves them at once. Completed is at the bottom, closed by default, and remembered.
- "Alert on This Mac" shows what will happen. It is stored only when moved, once the line is saved, follows a line the app rewrites, and is dropped when its task is gone. A monthly rule is respelled when the due date changes.

## 8. Moving, renaming and ordering sections and notebooks (Mac, D-118)

- **Commands.** Right-click a section or notebook in the sidebar or the list: Rename…, Move To…, Move Up, Move Down, then Info. Move To… lists the library and every section except the folder itself and what is inside it. Move Up and Down change only the saved order (`library.json` `order`), never a folder.
- **Drag.** Drag a section or notebook onto a section to file it there, or onto the Notebooks heading for the top level. Notebooks never accept a drop of a folder. Dropping onto itself, something inside it or where it already is, is refused before it looks accepted. Dragging notes is unchanged. Placing a folder between siblings by drag is not built: use Move Up and Down.
- **Safety.** Every editor holding a note inside is saved (Quick Sticky lets go of it) or the move is refused. The folder moves in one step, then the roles, notebook entries, order and section colors follow; an interrupted move is finished or dropped at the next launch from the folders alone. Undo moves it back. Nothing with the same name is replaced.
- **Section color.** Section Info sets the section's icon color from the Wada inks (Automatic by default), kept by path in `library.json`. It never changes a note or the writing palette.
