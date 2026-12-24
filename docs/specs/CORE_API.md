# Core API (private alpha)

The Rust core (`core/crates/commonplace-core`) owns every read and write of note
files. Apps reach it through `core/crates/commonplace-ffi` (UniFFI 0.29.4). The
core makes no network calls, writes no logs and knows nothing about PSC.

Changing anything here needs owner approval (AGENTS.md).

## Folders

| Folder | Holds |
|---|---|
| Library | The notes: `.md` files, possibly in subfolders. Nothing private is written here, apart from short-lived `.cp-tmp-*` files during a save. |
| State | Private recovery copies: `history/<id>/`, `deleted/`, `recently-deleted/`, `recovered/`. |

`Vault::open(library, state)` creates both and refuses them if either is inside
the other.

## What counts as a note

Every `.md` file under the library, at any depth. Skipped: names starting with
`.`, links and other reparse points, and the top-level `attachments` folder.

- **Title** is the file name without `.md`.
- **Id** is the top-level `id:` UUID in the frontmatter. A file without one gets
  an in-memory id that lasts for the session (`has_stable_id = false`); the line
  is written on the first real edit. An `id:` that is not a UUID is never
  changed.
- If two files carry the same id (a copied file), one keeps it and the other gets
  its own in-memory identity.

## Operations

| Operation | Behaviour |
|---|---|
| `list_notes()` | All notes, newest first. Changes nothing. |
| `search_notes(query)` | Notes whose title or text contain every whitespace-separated word of `query`, ignoring case (Unicode lowercase), newest first. Each hit is the note's details plus a plain-text `preview`: the first non-blank, non-heading line after the `---` id block, with Markdown marks removed and cut at 140 characters (display only; file bytes are never changed). An empty query returns every note, so one call serves the list and search. Read-only: writes nothing, keeps no index or state, logs nothing. A file that is not valid text is left out. (D-054) |
| `read_note(id)` | `meta`, `text` (without a byte-order mark; line endings untouched) and `hash` (BLAKE3 of the file's bytes). |
| `create_note(title?)` | New note in the library root containing only its id. A taken title gets a number. |
| `save_note(id, text, base_hash)` | See below. |
| `rename_note(id, new_title)` | Renames the file; its bytes are not touched. Refuses a taken name, ignoring letter case, and never replaces a file. |
| `move_note(id, destination)` | Moves the file into `destination`, a visible folder inside the library (`""` is the root), making the folder if missing. Keeps its name, bytes and id, and returns its `meta`. `AlreadyExists` if a note with that name is there (letter case ignored); `UnsafePath` for an absolute path, a hidden folder or the attachments folder. The source folder is left in place. |
| `trash_note(id)` | Not on Android. Keeps a copy in `State\deleted`, then moves the file to the Recycle Bin. |
| `delete_note(id)` | Moves the note to Recently Deleted and returns its `DeletedNote` (`deletion_id`, `path`, `title`, `deleted_ms`). |
| `list_deleted()` | Recently Deleted, newest first. Only complete entries. |
| `restore_deleted(deletion_id)` | Puts the exact bytes back at the original path and returns the note's `meta`. `Conflict` if a file is there now; the entry stays. |
| `purge_deleted(deletion_id)` | Removes the entry for good. Apps ask the user first. |
| `search_notes(query)` | Notes whose title or text contain every word, newest first, each with a preview (D-054, E1). Read-only. |
| `read_looks()` | The text of `.commonplace/looks.json` and its `hash`. A missing file, or one that is not text, reads as empty text. The core never interprets the file. |
| `save_looks(text, base_hash)` | `Saved { file }` if the file is still the version `base_hash` names (atomic write); `Changed { file }`, with nothing written, if not. A file this app did not write is first kept in `State/recovered/looks/<hash>.json`. Over 4 MiB is refused. |
| `add_attachment(name, bytes, note_id)` | Keeps `bytes` in `attachments/` under a readable name (a taken name, in any letter case, gets a number) and returns `path` (inside the library) and `link` (from the note's folder, percent-encoded). Flushed before it returns. Only the listed file types, up to 10 MiB. |
| `read_attachment(path)` | The bytes of a file in `attachments/`. A path that leaves the folder, has empty, `.` or `..` parts or a backslash, or passes through a link, is `UnsafePath`. |

### Saving

1. If the file still has `base_hash`, the previous version goes to history and
   the file is replaced atomically. A version this app wrote itself is kept at
   most once every 2 minutes; any other version is always kept. History holds 50
   versions for 30 days.
2. If the file changed or disappeared, nothing is overwritten: `text` is written
   next to it as `<title> (conflict <UTC time>).md` with a new id, and
   `SaveResult::Conflict { copy }` is returned.
3. If `text` already equals the file, nothing is written.

The core writes `text` as given, keeps the file's byte-order mark, and never
re-serialises Markdown or frontmatter. The one thing it adds is the `id:` line.

## Renaming without replacing

Windows and macOS give the file a second name with a hard link and remove the
first. Android and Linux use `renameat2` with `RENAME_NOREPLACE`, because Android
does not let an app make hard links. If the kernel or filesystem cannot do that
(`EINVAL`, `ENOSYS`, `EOPNOTSUPP`), the core creates the destination only if the
name is free, writes and flushes it, reads it back, checks the original is
unchanged, and only then removes the original. If that removal fails, both files
are kept and the error says so.

## Recently Deleted

Kept in `State/recently-deleted/<deletion id>/`, never in the library. Nothing
expires.

| File | Holds |
|---|---|
| `note.md` | The note's exact bytes. |
| `entry.txt` | UTF-8 `key=value` lines, each ending in a line feed. |

`entry.txt` keys: `format` (`1`), `path` (inside the library, `/` separators),
`id` (only if the file carried one), `deleted` (Unix milliseconds, UTC) and
`blake3` (hex, of `note.md`). In values, `\\`, `\n` and `\r` stand for a
backslash, line feed and carriage return. Unknown or repeated keys make the entry
unreadable.

- **Delete** writes `note.md`, then `entry.txt`, each atomically and flushed, then
  removes the original. If the original cannot be removed or has changed, it
  stays and the entry is dropped.
- **Restore** checks the bytes against `blake3`, creates the file only if the name
  is free (ignoring letter case), reads it back, then removes the entry.
- **Purge** removes `entry.txt` first, then `note.md`.
- **Open** moves a folder missing either file to `State/recovered/`. An entry this
  version cannot read is left where it is and not listed.

A crash between the last two steps of a delete or restore can leave a note both in
the library and in Recently Deleted. Restore then reports `Conflict`; nothing is
overwritten.

## Errors

`NotFound`, `AlreadyExists`, `Conflict` (a restore found its place taken),
`InvalidName { reason }`, `NotText`, `UnsafePath`, `TooLarge { limit }`, `Io { message }`. Messages never contain note text. Across the FFI `Io` carries
`detail` instead of `message`.

## Title to file name

`: / \ |` become `-`; `"` becomes `'`; `< >` become `( )`; `? *` and invisible
direction marks are dropped; control characters become spaces. Leading and
trailing dots and spaces are trimmed. Windows device names such as `CON` get a
`_`. Titles are cut to 120 characters / 200 bytes.

## Looks and attachments

Both are for the evaluation library first ([EDITOR_HOST](EDITOR_HOST.md), D-053).

- `.commonplace/looks.json` sits in the library; a name starting with a dot is never a note.
  The temporary file of its atomic write is next to it, in that folder.
- `attachments/` is the top-level folder the core already skips when listing notes. Nothing
  in it is ever replaced, renamed or removed by the core. The attachment types are
  `ATTACHMENT_EXTENSIONS` in `config.rs`; `editor/src/config.mjs` lists the same ones for its
  file picker and a test keeps the two equal.

## Rules for apps

- Send every write through one place, so a sync library can coordinate with it
  (`NoteStore` on Windows).
- Run one app instance per data folder.
- A text control that rewrites line endings must restore them before saving
  (`LineEndings` on Windows), and open a note read-only if it cannot. Android's
  Compose text field keeps them as they are; a test checks that.

## Pins and the grouped list (built in Batch 2; D-056, D-059)

| Name | What it does |
| --- | --- |
| `list_pinned() -> Vec<String>` | Pinned note ids in pin order. Reads only. A missing, damaged or non-text file means "nothing pinned" and never blocks opening notes; repeated ids, blank or malformed lines and ids of notes that no longer exist are dropped. |
| `ensure_id(id, base_hash) -> NoteContent` | Writes the id the note already has in memory as its `id:` line, so it can be pinned. Asked for by name, never done on opening, listing or launch. `base_hash` is the version last read; a file that changed since gives `Conflict` and nothing is written. A note that has an id is returned unwritten. Only the `id:` line is added, with a front matter block if there is none: byte-order mark, line endings, end of file and other keys stay. The earlier version goes to history and the write is atomic, so the file's modified date changes. Front matter that is not a plain, closed key/value block, or an `id:` that is not a UUID, is refused with `InvalidName`. |
| `pin(id)` / `unpin(id)` | Pin puts a note last in the order (pinning twice changes nothing; `NotFound` for an unknown note; refused for a note whose file has no id of its own yet, because `pin` itself never writes a note, D-006; the app calls `ensure_id` first; at most `MAX_PINS` = 500; the file is never read past `MAX_PINS_BYTES`, a larger file means nothing pinned; the refusal for a note without an id is `InvalidName` with a reason, as the core has no better-fitting error and adding one is a core API change). Unpin is silent for a note that is not pinned. Both write `.commonplace/pins.txt` (one id per line) atomically. Pins follow the id, so a rename keeps them. Never synced. |
| `grouped_notes(query, now_ms, utc_offset_seconds) -> Vec<NoteGroup>` | The list as shown. Empty query: a `Pinned` group (pin order) first, then `Today`, `Yesterday`, `Previous7Days` (2 to `RECENT_WEEK_DAYS` = 7 days ago), `Previous30Days` (up to `RECENT_MONTH_DAYS` = 30) and one `Month` group (with `year`, `month`) per older month, newest first, in the person's time zone given by `utc_offset_seconds`; a future date counts as today; a pinned note appears only under Pinned. A search: one `Results` group. Headings, month names and "no year for this year" stay in each app. |
| `group_hits(hits, pinned, now_ms, utc_offset_seconds)` (also `group_notes` in the Swift/Kotlin binding) | The same grouping for a list the app already holds, without reading anything. The Mac app uses it. |

## Batch 2 additions (approved, D-114)

Model: Claude Sonnet 5.6. Approved by the owner on 2026-12-21, relayed by the coordinator ([D-114](../DECISIONS.md#d-114--batch-2-storage-and-reminder-contracts)). All writes keep the existing rules: atomic, hash-checked where a file is replaced, no note text in logs or errors. Built in the core: A, C (read and save), D (`create_note` takes an optional `folder`). E and F are not built yet.

### A. Creation date

- `create_note` writes `created: <UTC, RFC 3339, seconds, Z>` in the frontmatter beside `id:`. No other operation writes or changes it, and it is never backfilled.
- `NoteMeta` gains `created_ms: Option<i64>`. A missing, repeated or unreadable value is `None` ("Unknown"); the bytes are left as they are. A UUIDv7 id time is never shown as Created.
- Old client: keeps the line, as it keeps all other frontmatter. Duplicate names: no effect. Move and rename: bytes unchanged. Conflict copy: keeps the source value with its new id. A future Duplicate writes a new value. Interrupted write: the note exists whole or not at all.

### B. Last Edited

No change: it stays the file's time. A sync or restore that rewrites a file resets it. This is recorded as a limitation.

### C. Book and sticky details

One file, `.commonplace/library.json`, beside `roles.json`, which is unchanged.

```json
{"format": 1,
 "books": {"<book uuid>": {"path": "Travel/Japan", "symbol": "airplane", "color": "wada-carmine"}},
 "stickies": {"<note id>": {"type": "sticky", "tint": "wada-hermosa-pink"}}}
```

- `read_library() -> {text, hash}` and `save_library(text, base_hash) -> Saved | Changed`, with the same rules as `save_looks`: nothing is written on `Changed`, and unknown keys and entries are preserved.
- A sticky is an entry whose `type` is `sticky`. Converting back to a note removes only `type`, so its `tint` returns with it. `tint` is `wada-pale-lemon-yellow` (the default when absent), `wada-hermosa-pink`, `wada-glaucous-green`, `wada-pale-kings-blue`, `wada-grayish-lavender-a` or `wada-apricot-orange`.
- A book's `symbol` is a concept name (`book`, `airplane`, `camera`, `briefcase`, `pencil`, `music`, `leaf`, `star`), never a system symbol. `color` is `wada-` and the ink's name in the bundled Wada palette, lowercase with hyphens (`wada-cerulian-blue`); absent means Automatic. A book's `color` may also be `pair-` and a cover name (Mac). Older inks and names a client does not know are kept, and unknown ones are drawn as the default.
- A newer `format` or a damaged file means plain defaults, read-only. It is never rewritten. Bytes that are not UTF-8 are a `NotText` error; only a missing or zero-byte file is new, and whitespace alone is damaged. An unreadable file never stops notes from loading: the app keeps the last details it read and says so once.
- A `path` with no folder is shown as unresolved. It is never matched by name alone. An in-app move or rename updates `path` after the files move; a crash in between leaves it unresolved.
- Duplicate names: books are told apart by path, notes by id. A note with no id of its own cannot become a sticky until a normal edit writes its id; the app never rewrites it for this.
- Old client: ignores the file, shows ordinary notes and folders. Conflict: on `Changed` reread and apply the one change again. Offline changes on two devices are not merged: the file is not synced yet (sync carries `.md` only), so type and tint stay on one device.

### D. Creating a note in a place

- `create_note(title?, folder?)`: `folder` follows `move_note`'s destination rules; omitted means the root, as now.
- The folder is checked when the file is written. If it is gone or unsafe the call fails and the caller keeps the draft; it never writes somewhere else.
- A binder or book listed in `roles.json` may have no folder yet (nothing was ever put in it). The app makes that folder, never through a link, just before creating the note. An unlisted missing folder still fails.
- Names: a taken title gets a number in that folder. A move during capture is followed by id. Interrupted: no file, or a whole note holding its id. Old client: an ordinary note in a folder.

### E. Tasks and reminders in the checkbox line

Commonplace's own spelling, readable Markdown and close to what the Obsidian Tasks and Reminder plugins read ([limits](#third-party-compatibility-limitations-not-acceptance-items)):

`- [ ] Send booking details ⏰ 2026-12-24 09:00 📅 2026-12-25 🔁 every week`

A deadline time is plain text before the markers, in exactly this form and only on a line with `📅`:

`- [ ] Send booking details (due 17:00) ⏰ 2026-12-24 09:00 📅 2026-12-25 🔁 every week`

Anything else is ordinary text and is never rewritten.

The Mac app reads these lines (`Notes/Tasks.swift`) and writes them from Set Due Date, Set Reminder and completing a repeat (`Notes/TaskSchedule.swift`). Cases shared by the tests, and later by the other apps: [fixtures/tasks/lines.json](../../fixtures/tasks/lines.json).

- `📅` due date. `⏰` reminder date and time. `🔁` repeat rule. Times are local wall-clock time.
- Only the edited line is spliced; every other byte stays. Unreadable or repeated markers are shown as plain text and not rewritten. A marker followed by a variation selector still counts as that marker, so the line is not understood: it is never ticked as an ordinary task, advanced or rewritten.
- A line with a repeat the app cannot follow (`every fortnight`, `every week when done`) keeps all its dates as written: they are changed only in the note. A change is also refused when the new line would not read back as the schedule asked for, for example a date without a time after a typed `(due 17:00)`.
- A task is identified by note id plus the exact line, checked again at the moment of acting. Two identical lines, or a changed line, open the note for review with no write.
- Monthly from the 31st uses the last day of shorter months, written `every month on the last` (the spelling Tasks [recommends](https://github.com/obsidian-tasks-group/obsidian-tasks/blob/main/docs/Getting%20Started/Recurring%20Tasks.md)). Monthly from the 29th or 30th keeps that day in the rule (`every month on the 30th`) and Commonplace uses the last day when a month is shorter.
- **End date ([D-116](../DECISIONS.md)).** `every week until 2027-03-01`: the rule, then `until` and a date. Completing never creates an occurrence after it; completing the last one checks the box and adds no date. A person may move a task past it: the task stays open, and completing it is final. The end day changes only when the person changes it.
- **Rules that name their day ([D-125](../DECISIONS.md)).** `every week on Monday`, `every month on the 15th` or `on the last`, `every March on the 3rd` (and `every February on the 29th`); an `until` still follows. The due date may differ from the named day: completing goes to the next named day after the due date, past today. A name that is not an English weekday or month, or a day the month never has, is unreadable and left alone.
- **Moving a repeating date.** For a weekly, monthly or yearly rule the Mac asks Only This One or All Future, when the answers differ. Only This One writes the old day into the rule if the rule names none, and keeps the schedule. All Future makes the rule follow the new day. A move that keeps the rule's days keeps it as written. A reminder moves by as many days as the date.
- **Original day.** Only This One moved earlier adds `, moved from YYYY-MM-DD` at the end of the rule, after any `until`. Completing goes to the first rule day after that day, the due date and today, and removes the clause; when that passes the end day the box is ticked and the line is otherwise unchanged. Moving again keeps the first original day; reaching it, All Future, another repeat or none removes it. A clause that does not parse, is out of order, or names a day not after the due date makes the repeat unreadable. Versions without this clause cannot move such a task on. Known limits: a last occurrence that carries the clause keeps those words in its completed line. A task postponed past its next occurrence and then pulled back with Only This One counts from the postponed day, because no original day is kept after a later move (4 January to 13 January to 5 January goes on to 18 January, skipping the 11th); the question shows that date.
- **29 February.** A yearly repeat from it falls on 28 February in ordinary years and returns in leap years, written `every February on the 29th`. Monthly repeats keep their original day the same way.
- **Completing** from the note, the Tasks list or a notification is one operation: the same line moves to the next occurrence after today (missed ones are skipped, nothing is duplicated), and Undo restores the exact earlier line while it still reads as left.
- Old client: sees the text. Move and rename: unaffected. Conflict copy: holds the same lines; alerts are scheduled only from the original, and the copy asks. Interrupted: ordinary note save.

#### Third-party compatibility (limitations, not acceptance items)

Commonplace's deadlines, reminders, repeats and notifications do not depend on any of this ([D-115](../DECISIONS.md#d-115--task-scheduling-needs-no-obsidian-trial-2026-12-21-owner-decision)). Known from the plugins' documentation and published parser source on 2026-12-21 (default branches, not a pinned release). **Nothing was installed or run.**

- Tasks reads its fields from the end of the line and stops at the first text it does not recognise ([auto-suggest, order of items](https://github.com/obsidian-tasks-group/obsidian-tasks/blob/main/docs/Editing/Auto-Suggest.md)). `⏰` is not one of its fields, so `📅` and `🔁` are written after it. `(due 17:00)` and `⏰` stay in its description.
- Tasks dates cannot include a time ([dates](https://github.com/obsidian-tasks-group/obsidian-tasks/blob/main/docs/Getting%20Started/Dates.md)), so it does not see a deadline time.
- Reminder takes `📅` as the alert date and ignores `⏰` unless its "Distinguish between reminder date and due date" setting is on. It reads `⏰` in the user's configured date format ([Tasks interoperability](https://uphy.github.io/obsidian-reminder/guide/interop-tasks.html)).
- When Tasks completes a repeat it moves `📅` and leaves `⏰` at its old date.
- Tasks skips months too short for `every month on the 30th`.
- Whether Tasks accepts `every month on the last`, `until YYYY-MM-DD` or the rules that name their day (`every week on Monday`, `every March on the 3rd`, `every February on the 29th`) or `, moved from YYYY-MM-DD` is unconfirmed.

### F. Task calendar, snooze and delivery

As proposed in [DESIGN_DIRECTION](../DESIGN_DIRECTION.md#task-and-reminder-trial). Scheduling state is per device and private (State folder), rebuilt from note lines; it is never written to the library. Permission denial keeps the reminder. A snooze changes only the alert on that device.

## Folder move and rename, saved order, binder color (owner approved 2026-12-22)

Model: Claude Sonnet 5.5. Approved by the owner through the coordinator: "yes, I approve all three". Nothing beyond this.

### `move_folder(from, to_parent, new_name) -> {old_path, new_path}`

- Moves or renames a folder with everything in it: `to_parent` is a library folder ("" is the library) and `new_name` its name there. Renaming keeps the parent; moving keeps the name.
- One rename of the folder itself, so it happens whole or not at all. Notes keep their bytes and ids; the core's remembered paths follow. Nothing is replaced: a taken name (any file or folder, compared without regard to capitals) is `AlreadyExists`. On Linux and Android the system refuses to replace; elsewhere the check runs under the vault lock and the system refuses a folder with anything in it.
- A change of capitals on the folder itself (`work` to `Work`) is allowed; the same name on a different folder is not.
- Refused: the library root, a destination equal to or inside the folder (`InvalidName`), hidden or attachment folders and any path through a link (`UnsafePath`), a name that is empty, hidden, padded or has a slash (`InvalidName`), a missing source or parent (`NotFound`).
- The core does not touch `roles.json`, `library.json`, pins (they follow ids), Recently Deleted entries (they keep the old path) or anything open. The app saves every open editor under the folder first, then moves the folder, then rewrites roles and library entries, and refuses the move if any save fails. Links in notes to files by relative path are not rewritten, as with `move_note`.

### `library.json`: `order` and `binders`

Both are additive keys in the same file, with the same hash-checked save, preservation of unknown keys, and rules for a damaged or newer file. No `format` change.

```json
{"order": {"": ["Travel", "Work"], "Travel": ["Japan", "Italy"]},
 "binders": {"Travel": {"color": "wada-carmine"}}}
```

- `order`: for a parent path ("" is the library), the names of its child binders and books, first to last. A name not listed goes after the listed ones, alphabetically. A listed name that does not exist is ignored. A move or rename rewrites the affected keys and names in the same step as the book `path` entries.
- `binders`: by path, as books are told apart. `color` is a bundled Wada ink name as for books; absent is Automatic. A binder has no symbol.
