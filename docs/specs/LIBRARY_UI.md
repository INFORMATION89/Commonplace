# Library UI: behaviour on every platform

What the sidebar, the note list and the note do. Written before Android and Windows build their versions, so they start from
this and not from reading the Mac code. The Mac builds it in Batch 2 (see [HANDOFF](../HANDOFF.md)); this file is the spec,
not a description of what the evaluation app does today.

Decisions behind it: [D-055 to D-059](../DECISIONS.md). Writing-area behaviour is in [EDITOR_HOST](EDITOR_HOST.md); the
rules every screen is checked against are in [KNOWN_MISTAKES](../KNOWN_MISTAKES.md).

## 1. Three columns

| Column | Holds | Hideable |
| --- | --- | --- |
| **Sidebar** | The places: All Notes, Recently Deleted, later Home, Binders, Notebooks. The library commands: New Note, Search Notes, Recently Deleted. | Yes |
| **List** | The search field at the top, then rows grouped by date, with a Pinned group first. | Yes (with the sidebar already hidden) |
| **Note** | The title, the writing area, and the note's own commands in "…". | Never |

Library commands live in the sidebar. The note's "…" menu holds only note commands: rename, find in note, outline, info, Markdown
source, copy and paste as Markdown, Focus (one switch).

### Hide states

Three states, in this order: **all three**, **hide sidebar** (list and note), **note only**.

- The person chooses; the app remembers the choice per window.
- A narrow window chooses for itself and tells nobody: it never shows more columns than the minimum widths allow
  (minimum note width first, then list, then sidebar). The remembered choice returns when the window is wide again.
- A toolbar control steps through the states; the menu names each one (Show/Hide Sidebar, Show/Hide Note List).
- Focus mode hides both columns and the toolbar, and puts back what it hid.
- Hiding a column never loses a message: errors and Undo show over the writing area, whatever is hidden.

## 2. Search

- The search field is the first thing in the list column. It searches the whole library: titles and text, every word, any order.
- **⌘F / Ctrl+F follows keyboard focus, never the pointer.** With focus in the list or sidebar it searches notes. With focus in the
  note it finds in the note. Clicking a column, or Escape from the note (below), moves focus there first.
- Clearing the field shows every note again. The field and the list never disagree: making a new note clears the search.
- The search words live once, in the model, not in the view.

## 3. Escape

Escape works outward, one step per press:

1. Close an open popup, menu or selection.
2. A second press moves focus from the note to **its row in the list**.

Never leave the note on the first press while text is selected or a popup is open.

## 4. Rows

A row shows the title, a one-line preview and, when it fits, the path. Selecting a row opens the note; the open note's row stays
highlighted. Hover highlights the row under the pointer (every list does).

| Action | Mouse / keyboard | Touch |
| --- | --- | --- |
| Open | Click, Return | Tap |
| Row menu | Right-click or Control-click: Open, Rename, Pin or Unpin, Show in Finder (desktop), Delete | Long press |
| Pin, Delete | Row menu; Delete key | **Swipe** shows Pin and Delete |
| Delete at once | Delete key | **Full swipe** deletes |

- Deleting always moves the note to Recently Deleted and shows an **Undo** that stays until dismissed or used.
- Pinned notes form a **Pinned** group at the top of the list, in the order they were pinned. Unpinning returns the note to its date.
- A note deleted outside the app simply disappears from Pinned.
- Pins are stored by the core ([D-056](../DECISIONS.md)); grouping by date (Today, Yesterday, Previous 7 Days, Previous 30 Days, then
  months) is computed by the core as well ([D-059](../DECISIONS.md)), so every platform groups the same way.

## 4a. Keyboard summary

| Key | What it does |
| --- | --- |
| ⌘N / Ctrl+N | New note |
| ⌘F / Ctrl+F | Search notes or find in note, by focus |
| Escape | Close popup or selection, then move focus to the note's row |
| Tab | In a plain paragraph: nothing, focus stays. **Escape then Tab** leaves the note (so the keyboard is never trapped) |
| ⌘K / Ctrl+K | Command palette ([D-057](../DECISIONS.md)) |
| ⇧⌘K / Ctrl+Shift+K | Add link |
| ⌃⌘S | Hide or show the sidebar (Mac) |

Every command, name and shortcut is defined once in the editor's command list; menus, the palette and the Android and Windows key
bindings read from it.

## 5. The window title: a breadcrumb

The title is the note's **location inside the library**: folders, then the note's name, for example
`Architecture › Material studies › Concrete`. Rules, the same on every platform:

- Built only from the path **relative to the library root**. Nothing above the root and no absolute filesystem path is ever shown.
- The note's name is always the last segment. A note at the root has no folders.
- The subtitle is the save state, **Saved** or **Edited**, always visible (also when scrolled or when other parts are hidden).
- **The name segment is hidden while the note's own title is in view on the page.** It fades in when the title scrolls out of
  view and out when it comes back (the large-title-to-toolbar-title behaviour of Apple Notes and iOS). A note at the root
  therefore shows only the save state until its title scrolls away. Folders and the state are always shown.
- **The hand-over is animated as one motion** (motion tokens, 0.2 s on the Mac): the name's opacity, its width and the text
  after it sliding over, and a small rise as it comes in (a sink as it goes), like the iOS large title handing over to the
  bar's. A change in the middle of one continues from where it is. With Reduce Motion only the opacity changes, at once.
- **One at a time, never both.** The page's `titleEdge` sets the rule: the name appears only once the title is fully under
  the bar (8 px) and goes as soon as the title is back below the bar's edge; the band between shows neither.
- **Cooldown (shared, in the page, so every platform gets it).** A change is reported only once it has held for
  `titleEdge.settleMs` (about 150 ms). Fast scrolling back and forth sends nothing. The page tells the host with
  `titleVisible` ([EDITOR_HOST](EDITOR_HOST.md), D-060); each note starts with its title in view.
- **The state word has a fixed width**: the wider of "Saved" and "Edited" in the bar's font (measured, never typed in), text
  leading-aligned, so the path does not shift when the state changes. Longer states (Not saved, Conflict) may widen it.
- **Long paths** give way in the middle: first › … › last, then … › last. The note's name is never shortened by that.
- **VoiceOver / TalkBack / Narrator read the whole path and the state** whatever is drawn ("Architecture, Material studies, Concrete, Saved").
- Moving or renaming the note, in the app or outside it, updates the path on the next refresh.
- Double-clicking the name segment puts the caret in the note's own title with its text selected. There is no separate rename dialog.
- **Folder segments are display only for now.** Clicking one to open that folder's list comes in Batch 2, with list scopes.

| Platform | Control |
| --- | --- |
| Mac | The window's toolbar title area (a capsule from macOS 26); earlier systems show the whole path as the window title |
| Android | The top app bar's title and subtitle, with the name segment cross-fading as the large title collapses |
| Windows | The title bar text, or a breadcrumb bar (`BreadcrumbBar`) in the page header |

## 6. Native control on each platform

The behaviour above is shared. The controls are each platform's own ([D-003](../DECISIONS.md), plan §6).

| Part | Mac | Android | Windows |
| --- | --- | --- | --- |
| Three columns and hide states | `NavigationSplitView` with sidebar, content and detail | List-detail panes (`ListDetailPaneScaffold`); a navigation rail or drawer for the sidebar; one pane on a phone | `NavigationView` / `SplitView`: navigation pane, list pane, content |
| Sidebar | Source-list sidebar | Navigation rail or drawer | Navigation pane |
| Search field | Search field in the list's toolbar | Search bar at the top of the list pane | `AutoSuggestBox` at the top of the list |
| Row actions | Context menu; two-finger swipe | Long-press menu; swipe to reveal | Context menu; swipe with `SwipeControl` |
| Undo | Card over the writing area | Snackbar with Undo | `InfoBar` / teaching tip with Undo |
| Window title | Title and subtitle of the window | Top app bar title and subtitle | Title bar text |
| Surfaces (bar, popover, card, menu) | System glass (macOS 26) or materials | Material 3 surfaces | Mica / acrylic |
| Reduce Motion | Respected everywhere | `ANIMATOR_DURATION_SCALE` and the accessibility setting | `UISettings.AnimationsEnabled` |

## 7. What is shared and what is not

Shared, built once: the writing area (CodeMirror), the library engine in the Rust core (saving, conflicts, search, looks, pins,
date grouping, Recently Deleted), the command list, the design tokens' names. Not shared: the frame around them. Logic that
Android or Windows would also need does not go in Swift.
