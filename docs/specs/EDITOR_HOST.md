# Editor and app contract (M2, isolated evaluation library)

How the shared writing editor (`editor/`) and a native app work on stored notes.
Mac first; nothing here may assume a Mac unless it says so. Based on D-003, D-006
and [CORE_API](CORE_API.md). Approved by the owner on 2026-12-17 for the evaluation library only.
Changing it needs owner approval.

## One owner for each thing

| Thing | Owner | Everyone else |
| --- | --- | --- |
| A note's bytes on disk, its id, name, history, deletion | Rust core | Ask the core |
| Text of the open note while it is being edited, selection, undo, line endings | Editor page | The app holds no second draft. It asks for the text when it saves |
| Which note is open, when to save, errors, quitting | Native app (one notes model) | The page only reports and answers |
| Meaning of looks (palette, type, spacing, picture sizes) and their JSON | Shared editor code | Core stores the file without interpreting it; native panels draw the catalogue |
| Picture and attachment bytes | Core, under `attachments/` | Page asks by path; app serves |
| Windows, menus, dialogs, panels | Native app | |

The page never reads or writes files and has no network access.

## Identity of an edit

- Opening a note starts a **session**: a new token made by the app for every open.
- Each change to the text raises the page's **revision** by one within its session.
- Every message about text carries `session` and `revision`. Either side ignores a
  message whose session is not the current one. This is what stops a late message
  from changing the wrong note.

## Messages

App to page (each returns a reply):

| Call | Carries | Reply |
| --- | --- | --- |
| `open` | `session`, `id`, `title`, `text` (exact, with its own line endings), `hash`, `looks`, `place?`, `leaving?` | ready, with `revision` 0, or `behind` |
| `take` | `session` | `session`, `revision`, exact `text`, `looks` for this note, `place` (`{head, top:{from, offset}}`), `title?` if the field holds a name not yet reported |
| `saved` | `session`, `revision`, `id`, `hash`, `text?` | none |
| `adopt` | `session`, `id`, `title`, `hash`: the open text now belongs to this note (conflict copy, rename, an edited `id:` line). A title being typed stays when only the id changed | none |
| `close` | `session`, `leaving?` | done, or `behind` |
| `linkDisplay` | `display`: `title`, `siteTitle` or `address`; sent after `ready` and when the setting changes | the value in use |

`leaving` is `{session, revision, title}`: what the app last made safe for the note being left.
If the page has anything newer, it changes nothing and answers `behind`. The app then takes and
saves again and repeats the call. The page checks and switches in one step, so nothing typed is lost
between the last save and the switch.

**Open sticky paper ([D-116](../DECISIONS.md)).** `open` carries `paper` (`#rrggbb`, or null for a note) and
`strong` (Quick Sticky's slightly stronger tint). `paper {session, paper, strong}` (app to page, answers `true`)
changes it while the note is open: a new color, a new writing scheme, or the note or sticky type changed. The page
tints the writing surface, has its own dark adjustment, weakens or drops the tint wherever text would miss its
contrast (and under Increase Contrast), and shows the folded-paper mark above the title. It changes no text, revision,
caret, scroll or Undo, and the looks file never stores it.

**Open notebook colors.** `open` carries `notebook`: `{cover, band}`, each `#rrggbb`, or null. `notebook
{session, notebook}` (app to page, answers `true`) changes it while the note is open. Anything else counts as
null, and a host that never sends it gets the page as before. The page tints itself with the lighter color (the
darker one in dark mode) and prints the title, headings, links and quotes in the other. A sticky's paper, a
chosen palette or a tinted page come first; automatic colors do not. The tint weakens or drops wherever text would
miss its contrast, and Increase Contrast removes it. Nothing is printed in these colors. Like `paper`, it changes
no text, revision, caret, scroll or Undo, and the looks file never stores it. `colors` reports the page as shown.

**Covered edges ([D-134](../DECISIONS.md)).** `covered {top, left, right}` (app to page, answers `true`, no
`session`) says how much of the page the app's toolbar (top) and side panels (left, right) lie over, in CSS pixels.
A value that is missing, not a number or below zero is zero, and a host that never sends it gets the page as
before. The page keeps the title, caret, find results, task and heading jumps, keyboard scrolling, popups and the
saved reading place out of the covered area. Text still scrolls under it. It changes no note text.

New sides move the text to its new place over `motion.slideMs` with `motion.slideEasing`, except in the first message
and with Reduce Motion, and the reply comes when the text is at rest. These are the time and curve of the Mac's column
slide, so the text and the column start and stop together (owner decision, 2026-12-29). The caret and selection are
measured again on every frame of the move. A `right` between 0 and 1 covers nothing: it holds the
layout width so the app can widen the web view without moving text, and the reply comes after the page has painted.

The Mac sends it after `ready`, when the toolbar's height changes and when the columns move. Its web view runs from
the window's left edge to the editor pane's right edge, so `left` is the width of the sidebar and note list. It sends
the final sides as a column starts to slide. It uses `right` only while the inspector slides, when the web view keeps
one width.

Page to app:

| Message | Meaning |
| --- | --- |
| `changed {session, revision}` | The text changed. Small, sent once per change, never the text itself |
| `title {session, title}` | The person finished editing the title (Return, or leaving the field), not each letter |
| `looks {session}` | Looks changed without a text change |
| `leave` | Escape has closed everything the page could (no menu, popover, drag or selection left): the app should leave the note for the list. Carries nothing else; the page does not block the key itself |
| `attach {session, ...}` | Keep this file; the reply is its path in the library, and only then is the link inserted |

The state message also carries `appearanceScopes`, read-only appearance snapshots keyed by `application`, `notebook`, and `document`. Each snapshot resolves at that scope and excludes narrower overrides. Appearance writes continue to name their target scope. The Mac app shows these three scopes as All Notes, This Library and This Note. Each `settings` entry is `{value, from, preset}`: `from` names the scope that owns the value (null when a style supplies it), and `preset` is what the scope would get with no choice of its own (an inherited choice or the style's default), or null when there is none. A control's own action may clear an override when it returns to `preset`; loading a note or switching styles must not, because an explicit choice equal to the default is still the person's choice.

`linkDisplay` shapes only link names the editor writes from then on (a paste, or Replace with Link); it never rewrites a label. A host that does not send it keeps `title` (Android and Windows today).

The existing command, state, search and panel messages otherwise stay as they are. Notes no
longer come from the page: a native host starts with none. The browser preview and
Android preview keep their invented notes.

## Saving

1. `changed` marks the note unsaved. Autosave runs after a pause (800 ms) and at
   the latest after a maximum wait while typing continues. Both values are configuration.
2. The app calls `take`, gives the text and the last known hash to `save_note`, then
   answers `saved`. The note is clean only if the page's revision is still the saved one.
3. **One operation at a time.** Open, save, rename, delete, restore and quit go through
   one queue in the notes model. While several opens wait, only the last is carried out,
   and the note being left is always saved first.
4. Leaving the note, the window or the app, sleep, and quit save at once. Quit waits for
   the save (`terminateLater`). A failed save keeps the note open and says so; quitting
   then keeps a recovery copy, and is cancelled if even that fails.
5. Conflict: the core writes the person's text as a copy. The page `adopt`s the copy and
   keeps its undo history.
6. A change from outside is loaded only when there is nothing unsaved; otherwise the next
   save makes a conflict copy. Nothing is ever overwritten silently.
   Reloading an outside change uses `leaving` too.
7. The app's own record of unsaved changes can lag behind the page. Leaving a note, quitting and
   reloading always ask the page (`take`), even if the app believes nothing changed. This also
   carries the title and the reading place.
8. A message or a queued step acts only on the session it was made for, checked again when it
   runs. A queued open may be replaced by a later open. No other step is ever replaced.
9. Text goes to disk before looks.
10. If the page stops answering or its process ends, the app reloads the page, reopens the
   note from disk and says that the last moments may be missing. It never saves an empty
   or partial reply. Text kept from a failed save is first
   written to a recovery copy. Quitting without an answer from the page, or with text that is in no
   file, is cancelled once with an explanation; the person can then choose to quit anyway.
11. Text identical to the file is not written. Opening a note writes nothing.

The core adds the id line on a note's first real edit (D-006), so the saved text can differ
from the text taken. Only then does `saved` carry `text`. The page applies just that difference
around anything typed since, outside undo history, without moving the caret and without
reporting a change.

Front matter (the block at the top that holds the id) stays in the text, hidden in the
visual editor. Select All, deleting, pasting and block moves in the visual editor cannot
change it. Markdown Source shows it.

## Switching notes

One web view for the life of the window. The page keeps the editor state (undo, caret,
place) of recently open notes, up to a configured number, and reuses it only if the hash
from disk is the one it was left with. Otherwise it starts fresh. Undo never crosses notes.

## Writing surfaces

No message or field changed for these; the page decides them.

- `tools` carries the part of the selection that is in view. The bar follows scrolling and is withdrawn only when the selection leaves the view.
- `slash` follows the caret while scrolling, keeping its items and row. `rect` is null while the slash line is out of view: the app hides the list, and the page ignores list keys until it returns.
- A dismissed slash list reopens when its line is typed in or deleted from at its end, never on a click, paste or Undo.
- Pasting an address over selected words opens a chooser drawn in the page. The edit happens only after a choice, and only if the note, its text and the selection are unchanged. Android keeps its earlier paste behavior.
- A plain click on a link in Live Preview sends `open` (desktop; touch and Android keep the modifier).

## Note mentions ([D-141](../DECISIONS.md))

`open` carries `mentions: true` when the host can find and open notes (the Mac, not Quick Sticky, and Android, where a tap counts as a click). Without it the page offers no `＠` or `[[` list and no Note Mention, sends none of the messages below, and behaves as before. A mention is saved as `[Title](commonplace:note/<id>)`. The label escapes what Markdown would read and writes `📅 ⏰ 🔁 ✅` as character references, so a title is never read as a task's date.

| Message | Direction | Meaning |
| --- | --- | --- |
| `find {session, request, query}` | Page to app | Which notes match what was typed |
| `found {session, request, notes: [{id, title, where}]}` | App to page | The answer, without the open note |
| `mention {session, request, id}` | Page to app | A note was chosen. The app gives the target its id line first |
| `mentioned {session, request, id, title}` | App to page | Sent only when the id is safely written. Only then does the page insert, as one Undo step, and only if the note and the typed words are unchanged. No answer inserts nothing |
| `titles {session, ids}` | Page to app | What these notes are called now |
| `titles {session, titles: {id: title or null}}` | App to page | For display only; null is a note that is not there. The app sends it again after a rename. No file changes |
| `openNote {session, id}` or `{session, name}` | Page to app | A click on a mention, or on an old `[[Name]]`, which opens only when exactly one note has that name |

The list is the app's `/` panel: the page sends `slash {mention: true, items: [{id, title, where}], index, rect, query?}` and the app answers with `slashChoose` or `slashHover`. `context` gains `mention: "found"` or `"missing"` on a mention, and `linkAction` takes `choose` (Choose Another Note…) and `remove` (Turn into Plain Text). An id from a note is only compared with the notes there are: never a path, and never the web-link route.

A conflict copy that carries its note's `id:` line has no id of its own: a mention of that id opens the note, and choosing the copy inserts nothing and says why. A task in Tasks reads as its words, also in the rename field; a mention keeps its link while its words stay, and becomes the plain words typed when they change.

## Looks

One file, `.commonplace/looks.json` in the library, written by the core atomically with the
same base-hash rule as notes. Keyed by note id. Contains app-wide looks, custom palettes and
styles, and per note its own looks, picture widths, and section and paragraph looks with the
hash of the text they were placed on.

- `format` is a number. A newer format is left untouched and not written. An unreadable file
  is set aside under `State/recovered`, never deleted. Unknown keys are kept.
- Section and paragraph looks return exactly where they were if the text hash matches. If the
  note was changed elsewhere, a section look follows a heading with the same level and words
  if there is exactly one; anything else falls back to the note's look.
- A failure to read or write looks never blocks or delays saving text.
- The file is not synced yet (sync carries `.md` only).

## Attachments

- One folder, `attachments/`, already reserved by the core. Readable names; a taken name gets a
  number; nothing is replaced. The Markdown link is the standard path relative to the note's file.
- The core writes the file and flushes it before the link is inserted. Existing type and size
  limits stay. Paths cannot leave the library or pass through links.
- The app serves pictures to the page by a private address that reads only this folder. Missing
  files show the existing placeholder; the link is kept as written.
- Nothing is removed automatically. Finding unused files is later work.

## Core additions

`search_notes(query)` (from the approved Everyday notes work, D-054 there), `read_looks()`,
`save_looks(text, base_hash)`, `add_attachment(name, bytes, note_id)`, `read_attachment(path)`.
Existing operations and formats do not change.

## Evaluation storage

Every build uses `~/Library/Application Support/Commonplace Evaluation`, with its own app id,
until the owner approves the real library. No build in this milestone can open the
`Commonplace` or `Commonplace M1 Preview` folders. Invented starter notes are added only when
the evaluation library is first created.

## What Windows will need

The messages, editor, looks and core are shared. Windows supplies a WebView2 transport, a virtual
host limited to `attachments/`, its own queue around the same steps, and its window events for
leaving, sleep and closing. Not built or tested here.

Model: Claude Opus 5.5 (claude-opus-5-5)

## Batch 2: checkbox messages (approved 2026-12-21, D-114)

Model: Claude Sonnet 5.6. The owner approved these; the coordinator session relayed it. `line` counts from 0 over the note's full text, front matter included; `text` is that line exactly, without its ending. A line is **found** only when it is a checkbox line (not front matter or code), still reads exactly `text`, and no other line reads the same. Calls for another session answer nothing. Hosts that do not know these messages are unaffected: they never call them, and the Android page never posts `task`.

| Message | Direction | Needed by | Meaning | Line changed or ambiguous |
| --- | --- | --- | --- | --- |
| `task {session, revision, line, text}` / `task {session, revision}` | Page to app | T2 | The caret is on this checkbox line, or left one. Sent once per change | Reports the caret's own line; an edit rechecks it |
| `revealTask {session, line, text}` | App to page | T5, T6 | Unfolds, scrolls to the line and marks it for a moment. The caret stays. Answers `shown` | `ambiguous`; no scroll, the app says to check the note |
| `setTaskLine {session, revision, line, text, replacement, request?}` | App to page | T2b to T5, T7, T11 | Replaces that one line as one Undo step. The page accepts only two differences: the character in the box (never on a line with `✅`; see below for `🔁` lines), or the deadline time, `⏰`, `📅` and `🔁` text at the end (that order when written). Removing the last of that text may also add `#task` after one space, unless the text before it already ends in `#task`; the app decides when. `✅`, trailing spaces and every other byte must be equal. Caret and scroll stay. Answers `{revision}` | `changed`, nothing edited; also for another revision, two of one marker, leftover markers, a trailing `^block-id` or any other difference |

**Completing a repeat from the page (D-116).** `open` carries `completes: true` when the host can complete a repeating task (the Mac). Then a click that checks the box of a `🔁` line posts `complete {session, revision, line, text, request}` (page to app) instead of checking it. The app answers with one `setTaskLine`: the line moved to its next date (or checked, for the last occurrence), or `replacement` equal to `text` to decline. An answer echoes `request`. A request unanswered for 10 seconds shows a notice and expires: an answer naming an expired, replaced or left-behind request answers `expired` and edits nothing, so a late answer cannot apply, satisfy a later request or move a repeat on twice. A `complete` without a `request` is ignored. `request` is absent on edits that answer no request; while a request waits on a line, an edit of that line without it answers `expired` too. A repeat the app cannot follow is declined and its box stays; typing `x` is still ordinary editing. Checking several repeating lines at once asks for one at a time. Unchecking, typing and paste stay ordinary editing, and hosts that do not send `completes` keep the box as before.

`setTaskLine` also accepts `undo: true` from the app's Undo of a completed repeat, which puts the exact earlier line back, also the Undo of removing a last date with `#task` added; it still needs the line to read as it was left.

Saving stays the ordinary save, started by the usual `changed`. `task` is reported only from text the editor has already parsed. No answer to `setTaskLine` means the edit may or may not have happened, and the app says so. No message or log carries note text beyond the one line named. The Mac uses `task` for Set Due Date and Set Reminder in the menu bar. Quick Sticky needs no new message.

**Task, and Add to or Remove from Tasks (D-123).** `open` carries `tasks: true` when the host has a Tasks view (the Mac). Without it the page offers neither command, shows no symbol and keeps Return on undated Tasks as before; Android sends nothing. Dated lines do not depend on it: Android also keeps their dates in words while the caret is in the title, and Return at its end leaves them on their line (D-123). Messages:

- App to page: `run {"id": "newTask"}` makes the caret's line, or selected lines, `- [ ] … #task` in one Undo step. `run {"id": "tasksTag"}` adds or takes off the tag on the caret's checkbox line; `run {"id": "tasksTag", "args": {"position": n}}` does it on the line a `context` named, or answers `false` if that line has changed or its tag state no longer matches the `tagged` that was reported.
- Display only, with no message: a task's dates show in words, and, only with `tasks: true`, an undated task's `#task` as a symbol, while the caret is in its title; without `tasks`, the Markdown shows when the person goes into them or selects them (D-123). With `tasks: true`, readable dates are chips that stay: the Markdown never shows, the caret passes them in one press and never rests after them, a click on a date, reminder or repeat chip asks for its choices (below), a click on them or between them leaves the caret at the end of the task's title, only a click on the Completed chip selects them, and a first Backspace or Delete beside them selects them so a second removes them. Copy, cut and Undo use the exact text; dates the page cannot read stay as written. `revealTask` leaves them in words.
- Page to app, only with `tasks: true`: `chip {session, revision, line, text, field, rect}`. The person pressed a chip: `field` is `due`, `reminder` or `repeats`, and `rect` is the chip in the page's coordinates, for the app to open that field's choices beside it. A click, VoiceOver's press, or Return or Space on selected chips (the first chip with choices) sends it. A click or press puts the caret at the end of the task's title first (before `#task`, where the line has it), so typing after it never replaces a date; Return and Space keep the chips selected. The Completed chip only selects. The page edits nothing. Nothing is sent when another line reads the same; the page says so. The app answers only with `setTaskLine`, so a line that changed meanwhile answers `changed` and is left alone. No new way to write.
- Page to app: the existing command `state` carries `newTask` and `tasksTag`. `tasksTag.active` is true when the line is tagged (the title is "Remove from Tasks"), and `enabled` false when there is nothing that may change.
- Page to app: `context` gains `task` (the clicked position) and `tagged` (boolean) when the clicked line has a command.
- Page to app, only with `tasks: true`: `context` also gains `session`, `revision`, `line` and `text` (as in `chip`) when the clicked line is a checkbox line, tagged or not, that no other line reads the same as. The right-click date items, their checkmarks and their choices use this line, as it was when the menu opened, never the caret's. The app shows them only for an open task it can date, and writes with `setTaskLine`, which refuses a line that has changed since.
- While a find has a match under a task line's chips or symbol, the page shows that part as written, so the person sees what a replace would change. When Find closes with the selection starting or ending inside text the chips hide again, the caret goes to the end of the task's title.

No other line change is accepted from either message.

One difference reaches every host, with or without `tasks`: where a checkbox is followed by two or more spaces or tabs and then only `#task`, the list marker takes one of them and the others are text, so the caret can sit between them.
