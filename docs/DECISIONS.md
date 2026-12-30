# Commonplace — Decision Log

Each entry: date, decision, why, alternatives, consequences, status. Changing an accepted decision needs a new entry approved by the owner.

## D-001 — Desktop-first, macOS first, Windows second (2026-11-28, Superseded by D-014)
- **Decision:** Build the MVP for macOS first, then port it to Windows within the MVP. The owner owns both platforms.
- **Why:** SwiftUI is mature and AI writes it reliably, and macOS has strong native tooling. Windows follows quickly because the core and editor are shared.
- **Alternatives:** Windows first. Its text tooling is weaker and AI is less reliable with WinUI 3.

## D-002 — Shared Rust core with UniFFI bindings (2026-11-28, Accepted)
- **Decision:** All non-UI logic (files, index, search, conflicts, history) lives in one Rust library used by every app.
- **Why:**
  - One implementation of data-safety logic across Mac, Windows, Android and iOS.
  - It's fully testable on the Linux cloud sessions where coding happens.
  - The same approach is used in production by Firefox on Android and iOS.
- **Alternatives:** Separate logic per platform. That triples the work and multiplies data-loss risk.
- **Consequences:** C# uses the community `uniffi-bindgen-cs`. Fallback: a hand-written C API (see plan §2.2).

## D-003 — CodeMirror 6 editor embedded in a WebView (editing area only) (2026-11-28, Accepted)
- **Decision:** The note editor is CodeMirror 6, embedded only in the editing area. The rest of the app stays native.
- **Why:**
  - Proven live-preview Markdown editing; it's the same technology as Obsidian's editor.
  - One editor for all platforms.
  - It edits the raw Markdown text, so files are never silently rewritten.
- **Alternatives:** Fully native editors per platform. That's months of high-risk work per platform.
- **Consequences:** A narrow, documented exception to the "no web views" rule (rules.md §7). Requirements: no network, a strict CSP, vault-bounded asset serving, and a theme that matches the native app.

## D-004 — v1 scope: notes, images, tags, search, list; canvas and Android in v2 (2026-11-28, Historical scope; platform timing superseded by D-014, extended by D-010, D-011)
- **Decision:** See DEVELOPMENT_PLAN.md §1.
- **Why:** The owner wants a usable product sooner. Image attachments are included and stored as plain files, so they work with any synced folder now and with real sync later.

## D-005 — Folder-based cross-device use in v1; real sync (PSC) in v2 (2026-11-28, Historical; timing superseded by D-014, external folders deferred by D-016)
- **Decision:** In the MVP, the vault is a normal folder. It may sit inside iCloud Drive, OneDrive or Dropbox. The core detects external changes and conflict copies and never overwrites silently.
- **Why:** This gives Mac↔Windows use immediately without building a sync engine before PSC has a contract.

## D-006 — Filename is the title; UUIDv7 IDs in frontmatter, assigned lazily (2026-11-28, Accepted)
- **Why:** This is the Obsidian convention and fully portable. Assigning IDs lazily means opening an existing vault never modifies its files.

## D-007 — Search index outside the vault (2026-11-28, Accepted)
- **Why:** Keeping the index out of the vault means cloud folders never sync or conflict on it. The index is fully rebuildable from the notes.

## D-008 — AI-friendly text project files (XcodeGen, SDK-style csproj) (2026-11-28, Accepted)
- **Why:** AI agents must never hand-edit Xcode `.pbxproj` files. Text configs can be reviewed in diffs.

## D-009 — Development model policy: Sonnet default, Opus by exception (2026-11-28, Superseded by D-033)
- **Decision:** See [AI_USAGE_POLICY.md](../AI_USAGE_POLICY.md).
- **Why:** The owner is on a limited plan, so this maximizes progress per session.

## D-010 — Organization: Books → Sections → Pages, plus Loose notes (2026-11-28, Accepted)
- **Decision:** Top-level folders are books. Folders inside books are sections, and nesting is allowed. Notes are pages. Top-level notes are loose notes for quick capture. Moodboards arrive in v2 as a canvas page type.
- **Why:** The notebook-shelf model is easy to understand. It maps 1:1 to files on disk, so the library stays portable. Links and tags cover cross-references.
- **Alternatives:** A plain folder tree, which feels generic. Tags or collections only, which get messy and don't match the disk layout.

### D-010 addendum — Explicit binders and books

Owner approved the list organization direction. Model: GPT-6.2 Sol

- Binders and books have explicit roles backed by ordinary library folders. A binder can contain books and directly filed notes. A book keeps its identity when moved to a different binder.
- Existing notes and folders remain at their current paths and stay browsable. Role assignment is explicit. Empty books and binders remain visible. Loose Notes continues to show root notes, and All Notes shows each note once.
- Start with filing and unfiling one note through **Move To…** before tackling populated container moves. Keep canvas placement separate from filing.
- This updates the depth-based labels for the future organization experience. Role storage, compatibility for existing libraries, move safeguards and PSC behavior still need a contract. See the [hierarchy review](LIST_AND_CANVAS.md#how-sections-and-notebooks-fit-existing-libraries).

### D-010 addendum — Hybrid storage for List

Owner approved option C · Model: GPT-6

Portable library JSON carries book identity, symbol and Wada color, plus sticky type and tint associated with the same note across moves. The source note’s Markdown carries the checkbox, deadline, repeat rule and reminder. PSC should carry both kinds of shared data. Device permissions, notification defaults, local delivery overrides and scheduled system alerts stay on the device. Syncing a reminder does not confirm delivery elsewhere.

This settles where the information belongs. The exact format, stable identifiers, older-client behavior and conflict handling still require review before new writes. Preserve unknown data and unrelated Markdown. Do not assume an existing path identifies an item after a move. No migration or PSC protocol change is authorized here.

## D-011 — Tasks with timed reminders and links in v1; location reminders in v2 (2026-11-28, Accepted)
**Location reminders move to Android 1.0: [D-137](#d-137--location-reminders-in-android-10-places-stay-on-the-phone-2026-12-26-owner-decision).**

- **Decision:**
  - Tasks are Markdown checkboxes in any page or loose note. Timed reminders are stored in the text (`⏰ date time`) or in frontmatter (`remind:`). The native app schedules them as system notifications.
  - Wiki-links work between pages, sections and books, with autocomplete, backlinks and link updates on rename.
- **Why:** Tasks keep their context and quick capture still works. Everything stays plain Markdown, compatible with Obsidian conventions.

### D-011 addendum — Optional task due dates

**Recurring tasks · Option B approved · Model: GPT-6.** Offer Daily, Weekly, Monthly and Yearly in Schedule. Completing an occurrence advances the due date on the same checkbox in its original note. Leave custom intervals, weekday combinations and schedules relative to completion for later. See [T11](DESIGN_DIRECTION.md#task-and-reminder-trial) for proposed calendar behavior and verification.

**Notification actions · Option B approved · Model: GPT-6.** Offer Open Note, Complete and Snooze. Open Note reveals the original checkbox. Complete updates that checkbox only when its identity is certain. Snooze postpones the alert and preserves the deadline. Keep Reschedule in Commonplace. See [T9b](DESIGN_DIRECTION.md#task-and-reminder-trial).

**Reminder notifications · Option C approved · Model: GPT-6.** Each device has its own default for reminders, including those received through PSC. Allow individual reminders to override that default locally. Settings → Notifications holds Allow Reminders on This Device, Show Task Content, Default Reminder Time and Notification Sound. Schedule holds Alert on This Device. Changing local delivery preserves the shared reminder and other devices’ choices. See [T9a](DESIGN_DIRECTION.md#task-and-reminder-trial).

**Tasks are created explicitly · Owner decision · Model: GPT-6.2 Sol.** Tasks lists only deliberately created tasks. A reminder is an optional alert date and time on a task, with no separate item, creation command or count. A task can have a reminder without a deadline. Ordinary Markdown checkboxes stay in their notes. They do not appear in Tasks, affect its count or schedule alerts by themselves. This supersedes the earlier aggregation rules. Preserve existing checklists and intentionally scheduled items. Review how to carry forward existing alerts before changing writes.

**Known limit (2026-12-22).** A note with no `id:` in its file is told apart only by its path. Renaming or moving it loses its snoozes and this device's alert choices for its tasks, which return to the device default, and Complete on an alert already waiting only opens the note.

**Schedule · Option C approved · Model: GPT-6.** Use one Schedule popover with Today, Tomorrow and Next Week above independent Due Date and Reminder sections. Opening either value focuses its section. Offer one Cancel and Save pair for the whole schedule. See [T2b](DESIGN_DIRECTION.md#task-and-reminder-trial). Device delivery defaults remain separate.

**Inside notes · Option C approved · Model: GPT-6.** Show the deadline followed by the reminder inline when they fit. Move the pair below the task text when space is tight. A plain checkbox needs no extra controls. Keep completed dates visible with less emphasis. See [T2a](DESIGN_DIRECTION.md#task-and-reminder-trial). The separate Tasks list keeps its own row layout.

**Unified Tasks destination · Owner approved · Model: GPT-6.3 Astra.** Place Tasks between Loose Notes and Recently Deleted in the library sidebar. Show tasks and reminders together in the secondary list, grouped by Overdue, Today, Upcoming and No Deadline. A reminder can be set independently of a deadline. Each item links back to its original checkbox. Opening reveals that line and completing it updates the original note. See [T5](DESIGN_DIRECTION.md#task-and-reminder-trial).

**Only scheduled tasks · Owner approved (2026-12-22).** Tasks lists only checkbox lines carrying a due date, reminder or repeat, completed ones included. A plain checkbox stays in its note, unchanged. A reminder is an alert on its task, never a row of its own.

Owner approved including due dates with optional times in the initial tasks and reminders design. A due date is a deadline for completing a task. A timed reminder is when to alert someone. A Markdown checkbox may have either, both or neither. See the [experience review](DESIGN_DIRECTION.md#tasks-and-reminders-in-context). Portable representation, calendar rules and PSC interoperability need validation before implementation.

Model: GPT-6.2 Sol

### D-011 addendum — Mentioning a task adds a short ID (2026-12-23, owner agreed; design only)

- **Decision:** Mentioning a task in another note may add a short ID, such as `^k3f9`, to the end of the original task’s line. Commonplace hides it. Other text editors show it.
- **Why:** The mention needs a reliable way back to one exact task, even when its wording changes or two tasks read the same.
- **Limits:** Add an ID only when a task is mentioned for the first time. Change nothing else in that note, and never overwrite on conflict.
- **Still open:** the exact link format, and what happens when the original is deleted, moved or edited on another device. Those need a storage contract and an independent review before any code.

Model: Claude Opus 5.6. See [Tasks inside notes](LIST_AND_CANVAS.md).

## D-012 — PSC built now as a Rust library with Commonplace as first client; Google Drive sync ships in v2, GitHub after (2026-11-28, Historical; sync timing and provider order superseded by D-014)
- **Decision:**
  - v1 ships as a complete local app, without built-in sync.
  - The PSC foundation (decisions, contract, Google Drive proof of concept) runs in parallel in the PSC repository.
  - In v2, Commonplace signs in through PSC to Google Drive and syncs into a `Commonplace` folder. GitHub is the second provider.
- **Why:** v1 stays a good app sooner, and PSC gets built properly for the whole app family instead of being rushed.
- **Consequences:**
  - The core exposes a `SyncPort` interface, which does nothing in v1.
  - Under the `drive.file` scope, the app only sees files it created. Files added to the Drive folder by other means stay invisible to it; to be confirmed in task P.3.

## D-013 — v2 research: link saving (2026-11-28, Accepted)
- **Decision:** Research how Craft saves and previews links before designing Commonplace's link saving for v2.

## D-014 — Windows and Android first; real PSC sync in private alpha (2026-12-07, Accepted)
- **Decision:** Windows (WinUI 3/C#) first, Android (Kotlin/Jetpack Compose) immediately after, as the first consumer pair. Implement a minimal real Markdown notes app before PSC 1.0. This supersedes the platform order in D-001, the Android timing in D-004, and the no-PSC-until-v2 timing/provider order in D-005/D-012. Preserve local-first operation, native shells and the approved future full editor/core architecture. macOS follows; do not remove existing PSC macOS support.
- **Why:** Validate the shared sync SDK with the owner's PC and phone, before committing to stable contracts or broad UI scope.
- **Consequences:** Private alpha with synthetic notes; GitHub via pinned PSC SDK first, no direct provider implementation in Commonplace. Bring the minimal PSC Windows binding forward; prove its C# integration, secure credentials and native coordination before claiming support. No full public Windows release, extra provider or breaking format decision implied. Advanced note functionality remains deferred until the first sync milestone. Explicit owner approval still required for merges and distribution. See [PSC #86](https://github.com/INFORMATION89/Personal-Systems-Coordinator/issues/86).

### D-014 addendum — Whole-library sync (owner decision)

**"Sync is manual" is extended for 1.0 by [D-138](#d-138--sync-by-itself-while-the-app-is-open-2026-12-26-owner-decision).**

Start with one optional PSC connection for the entire library. All existing and future Markdown notes in that library are in scope, including loose notes and notes in folders. Omit individual note and folder switches so people can predict what a sync includes. A person can keep the library local by leaving sync off. The [alpha sync contract](specs/SYNC_CONTRACT.md#2-folders-and-scope) still applies. Sync is manual and excludes attachments and local history.

Model: GPT-6

## D-015 — Windows alpha ships unpackaged and self-contained (2026-12-07, Accepted for the alpha)
- **Decision:** The WinUI 3 app is built unpackaged, with the Windows App SDK included and the Rust library linking the C runtime statically.
- **Why:** It builds and starts without certificates, Developer Mode or installers.
- **Consequences:** No Start menu entry, automatic updates or package identity. Revisit before any distribution.

## D-016 — Private library and state folders (2026-12-07, Accepted for the alpha)
- **Decision:** Notes live in `%LOCALAPPDATA%\Commonplace\Library`, recovery copies in `...\State`. One app instance per data folder. There is no folder picker.
- **Why:** PSC's Windows file coordination only supports app-private folders written by one process (D-014).
- **Consequences:** Choosing your own folder, including cloud-drive folders (D-005), waits until after the alpha.

## D-017 — Note identity and file names (2026-12-07, Accepted for the alpha)
- **Decision:** As D-006: a note without an `id:` is not rewritten when opened; it gets one on its first real edit. A conflict copy gets a new id. Titles map to file names by the fixed rules in `docs/specs/CORE_API.md`. The core reads the one `id:` line itself and adds no YAML library.
- **Why:** Same names on every platform, and no re-serialising of the user's frontmatter.

## D-018 — The editor adapts line endings; the files keep their own (2026-12-07, Accepted)
- **Decision:** The Windows text box turns every line break into one character. The app restores the file's own endings for everything you did not edit, and opens a note read-only if the control cannot hold its text exactly.
- **Why:** "Never rewrite text you didn't change."

## D-019 — Recently Deleted lives in the shared core (2026-12-07, Accepted)
- **Decision:** `delete_note` moves a note into `State/recently-deleted/` (format in `docs/specs/CORE_API.md`), with Restore and a confirmed permanent delete. Nothing expires. Windows keeps using the Recycle Bin for now.
- **Why:** Android has no system trash for private files. One implementation gives every platform the same safety.
- **Consequences:** Deleted notes are local to the device. Sync (AL-4) has to decide what a deletion means on the other device.

## D-020 — Renaming never replaces a file on Android (2026-12-07, Accepted)
- **Decision:** Android and Linux rename with `renameat2` and `RENAME_NOREPLACE` through `rustix` 1.1.6, with a create-new, verify, then remove fallback.
- **Why:** Android refuses the hard links Windows and macOS use.

## D-021 — Android storage, backup and network (2026-12-07, Accepted for the alpha)
- **Decision:** Notes and state are two folders under `getNoBackupFilesDir()`. Automatic backup and phone-to-phone transfer exclude everything. The app has no internet permission; the two the PSC package declares are removed.
- **Why:** Notes must not leave the phone before the owner turns on sync.
- **Consequences:** Uninstalling the app or losing the phone loses the notes. AL-4 adds the internet permission back, with sync.

## D-022 — Sync runs beside the writer, which holds every write (2026-12-08, Accepted)
- **Decision:** `syncNow` runs on a background thread, not on the note writer's queue. First the open note is saved and writes already queued finish; then every write is refused or deferred until PSC returns. The editor stays editable.
- **Why:** On the writer, a long sync would also block reads and the app's last save when it is put away. Windows writes on the interface thread, so queueing a sync there would freeze the window.
- **Time limit:** PSC's budget (2 minutes) is checked between steps. A request already on its way ends within 30 seconds. The app does not force the hold open, because PSC still holds the files then.
- **Consequences:** Amends sync contract §3. Tests cover: no write while the lease is held, text typed during a sync saved byte for byte, a sync over its time limit, and leaving the app mid-sync.

## D-023 — AL-4 uses its own empty test repository (2026-12-08, Accepted by the owner)
- **Decision:** PSC at the pinned revision `429f89f` can set up only an empty repository. AL-4 uses a new, empty, private repository made for this test. The existing PSC test repository is not touched.
- **Why:** Joining a repository that PSC did not set up is not possible, and its own live checks of joining never ran.
- **Consequences:** A real user's first-time setup (creating the repository and installing the GitHub App) still needs a design before beta (AL-5).

## D-024 — Android hands PSC the phone's certificate authorities (2026-12-08, Accepted (Opus); surfaced to the owner in the AL-4 report)
- **Problem:** PSC `429f89f` looks for trusted certificates where desktop Linux keeps them and finds none on Android. Every secure connection failed on the Pixel and showed as "offline". PSC's tests never made a real connection from Android.
- **Decision:** Before connecting, the app writes Android's system certificate authorities (`AndroidCAStore`) to a private file and sets `SSL_CERT_FILE` for its own process. PSC is unchanged. Certificate checks stay on.
- **Conditions:** The file is in no-backup storage and is rebuilt, atomically, once per app process before the first connection. If no authority is found or the write fails, connecting and syncing say "Couldn’t set up a secure connection", not "offline". Neither the file nor the list is logged.
- **Why:** The only fix that needs no PSC change. It leaves out authorities the user switched off or added, like other Android apps.
- **Consequences:** Remove it when PSC uses Android's own certificate check (PSC follow-up). Windows is not affected.
- **Acceptable for the private alpha, a release blocker for AL-5 (Opus, 2026-12-12):** certificate checks stay on and only system authorities are used. Its replacement needs a new PSC dependency (`rustls-platform-verifier`, or reqwest 0.13), which the owner must approve. Known limits until then:
  - It bypasses Android's TrustManager, so Android's extra per-authority distrust rules and any Network Security Config do not apply.
  - The authority list is read once per app process.
  - `SSL_CERT_FILE` is set for the whole process, not only for sync.

## D-025 — Offer to sync before disconnecting (2026-12-08, Accepted)
- **Problem:** PSC forgets what was last synced when it disconnects, so a delete that was never sent comes back after reconnecting.
- **Decision:** Both apps offer "Sync, then disconnect" (default), "Disconnect without syncing" with a plain warning, and Cancel. They stay connected unless the sync went through completely and found no new conflict.
- **Why:** The apps cannot cheaply tell whether something is unsent, so both choices always show. A new conflict must be reviewable before PSC's record of it is dropped.
- **Consequences:** Amends sync contract §4 case 7. PSC is unchanged.

## D-026 — A conflict stays listed until a decision still matches it (2026-12-08, Accepted (Opus))
- **Problem:** PSC keeps every conflict record for good, so the apps must work out which still wait. Judging by which files exist could silently stop listing a real conflict.
- **Decision:** A conflict is hidden only by the user's own choice on that device. The choice is stored with the two paths, how many records PSC has for them, and the SHA-256 of the file at the copy's path (or "absent"). PSC's records have no id or time, but it adds one per conflict and removes none, so a new conflict at the same paths always shows. When there is nothing to choose between (a file is missing or unreadable) the entry says "needs review" and offers **Dismiss**, which changes no file. A copy not yet written cannot be dismissed. If the records cannot be read, nothing is treated as decided and the app stays connected.
- **Why:** Showing a decided conflict once too often costs a tap; hiding an undecided one loses a version.
- **Consequences:** Editing or deleting a copy that was kept lists the conflict again. The choices are private, not synced and not backed up, and hold no note text. Conflicts decided by earlier AL-4 builds show once more.

### D-026 addendum — Device labels in recovery and note details

Owner-approved design direction · Model: GPT-6.2 Sol

- Identify each version by its device when known. Use a consistent device color alongside its name and platform or device icon.
- Show the original creation device and the most recent editing device as separate facts in Note Info. Show each fact only when known. Import, sync and restore do not establish who created or edited a note.
- The [recovery review](DESIGN_DIRECTION.md#finding-and-restoring-work) treats “where” as the device and platform. Physical location, how device labels travel and how they are stored remain open. The current sync contract stays in force.

## D-027 — A new conflict copy is held until one more sync has seen it (2026-12-08, Accepted (Opus))
- **Problem:** PSC writes a conflict copy but does not add it to its list of local files until the next scan. A copy deleted before then is never seen as deleted, so it stays on the other device for good. Found live on the Pixel.
- **Decision:** After a sync that left a new copy, the app runs one more sync by itself. Until a sync has completed that started with the copy in the Library, the app refuses to apply a conflict choice, or to delete or rename that copy, and says "This copy is still being synced. Sync once more, then try again." The review screen offers **Sync now**. **Dismiss** changes no file and stays available.
- **How it is kept:** a private list of the copies a finished sync has seen (paths and counts only; not synced, not backed up, written atomically, removed on disconnect). A copy not on the list is held, so a missing or unreadable list holds every copy. If PSC's conflict records cannot be read, only files named like a conflict copy are held.
- **Why:** Keeping what was seen, instead of what is waiting, leaves no gap if the app ends between the sync and the save.
- **Consequences:** A sync that makes a conflict does two passes. A delete or rename made outside the app (File Explorer) before the second pass still stays on one device only. PSC is unchanged; remove this when PSC indexes a copy as it writes it.

## D-028 — Stop cannot interrupt the final upload (2026-12-08, Accepted (Opus))
- **Problem:** PSC publishes all changes to GitHub as one batch and does not check Stop or the time limit while doing it. A large send went on after Stop and reported "Sent 60".
- **Decision:** Accept it. Amend sync contract §3. After Stop, both apps disable the button and say "Stopping… If the last upload has already started, it will finish first." The result shown is what really happened.
- **Why:** The apps cannot tell which step PSC is in. PSC checks Stop just before the upload and not after it succeeds, so it never reports "stopped" for changes that were sent.
- **Consequences:** Writes can be held for as long as the upload takes. Text typed meanwhile stays in the editor; closing or leaving the app keeps a recovery copy. Remove the wording when PSC checks inside the upload (PSC follow-up).

## D-029 — A network lost mid-sync may show the storage message (2026-12-08, Accepted (Opus))
- **Problem:** Cutting the Pixel's network during a download showed "Sync could not read or write on this device". From reading PSC `429f89f`, a request that fails after connecting is `HttpError::Failed`, which the GitHub adapter reports as a storage error. The internal error was not logged.
- **Decision:** Ship as is and amend sync contract §7.
- **Why:** No note is lost and the next sync recovers. The app cannot tell this apart from a real storage failure, and the fix belongs in PSC.
- **Consequences:** PSC follow-up: report `HttpError::Failed` as a network error. AL-5 candidate: wording that also mentions the connection.

## D-030 — No delete or rename until the first sync after connecting (2026-12-08, Accepted by the owner)
- **Problem:** PSC only knows what to remove elsewhere once it has a record of what both sides held, and connecting (or reconnecting) starts without one. A note deleted or renamed after connecting, before the first sync, came back with that sync.
- **Decision:** Until one sync since connecting has finished and seen everything, both apps refuse deleting and renaming a note, change nothing, and offer **Sync now**: "Sync once first, so this deletion reaches your other devices." ("…this change…" for a rename). The apps have no folder delete or move; one added later takes the same hold.
- **How it is known:** the saved "last successful sync" of this connection, which connecting clears and disconnecting removes. It is app-private, never synced and written atomically. A saved connection that cannot be read counts as not synced. A failed, stopped or incomplete sync does not count.
- **Not chosen:** syncing by itself on connect, because no note leaves the device before the user starts a sync.
- **Consequences:** Right after connecting while offline, notes cannot be deleted or renamed until a sync works (or after disconnecting). Not covered: deleting or renaming in File Explorer before the first sync, and deleting while disconnected; both can still come back.

## D-031 — Writing direction (2026-12-08, Owner-confirmed; mode and syntax behavior superseded by D-037)
- **Decision:** Live Preview default with minimal syntax and Markdown source as the only two editable views. Contextual toolbar and slash commands. Curated adjustable typography; prefer semantic-role fonts (A) and section overrides (B). Optional focus mode. No separate reading mode; arbitrary inline font selection is not selected.
- **Why:** Comfortable everyday writing with more typographic freedom than fixed page styles while preserving plain Markdown.
- **Open:** Font catalog, controls, section anchors, inheritance, metadata, sync and export appearance; writing milestones are not approved. See [writing research](WRITING_EXPERIENCE_RESEARCH.md). D-003 and current storage/sync contracts remain intact.

## D-032 — Desktop spatial and list direction (2026-12-07–08, Owner-confirmed design direction; implementation not authorized)
- **Decision:** Personal-desk Home canvas, structured Binder bookshelf, contained Notebook canvas, contextual sticky notes including page overlays, connected global/scoped List with optional split editor and Show on canvas. Layout and filing are separate. List defaults: last-edited grouping, title/preview/path and collapsible sidebar. Quick view switching and configurable defaults are goals. Visual export is a future requirement; Craft-inspired personalization and Wada palettes are desired. Motion-UI is a design reference, not a runtime dependency requirement.
- **Why:** Spatial organization and conventional retrieval should coexist on the same library.
- **Open:** Binder/notebook mapping to D-010, sticky identity, anchors, view modes, layout persistence/sync, exact controls, export formats and palettes. See [desktop research](DESKTOP_DESIGN_RESEARCH.md). No format, dependency, storage migration or milestone change authorized; D-010 and D-011 remain in force.

### D-032 addendum — The desk is the main view

**Timing: after 1.0 ([D-136](#d-136--10-scope-for-mac-and-android-2026-12-26-owner-decision)).**

Owner decision · 23 December 2026 · Model: Claude Opus 5.6

The desk is the main view of the library and always has the library's contents on it. List is the secondary view. List is being developed first because it is the easier place to start, not because it matters more. This replaces earlier wording that Home is not a rendering of the whole library, and that people choose what to place there. A note that belongs to a notebook still appears inside its notebook, not loose on the desk. See [what follows from this](LIST_AND_CANVAS.md#the-desk-is-the-main-view). Implementation is not authorized.

### D-032 addendum — Mac List controls

Owner-approved placement · Model: GPT-6

Use the [Mac control map](LIST_AND_CANVAS.md#mac-control-placement) for current and future List actions, including narrow windows. Keep creation beside View Options, container creation on the Binders heading and writing controls in the editor. Introduce each control with its working feature. This settles placement only. Batch release, storage changes and safety reviews remain separate.

### D-032 addendum — Mac List presentation and selection

Owner-approved design · Model: GPT-6

Start with Standard rows, one meaningful preview, dates on and Last Edited newest first. Offer Compact without previews. Keep distinguishing paths, pinned notes once and one count during search. Title sorting leaves Date grouping. Returning to Date restores Last Edited. Keep density and date visibility on this Mac and presentation order per library. See [L21–L27](LIST_AND_CANVAS.md#density-previews-and-sorting-on-mac).

Right-click inside a selection targets the set, outside targets the clicked item. Show selection and mixed pin counts. Keyboard and palette commands follow their originating focus and must recheck identities. An empty focused list has no note targets. See [L28–L36](LIST_AND_CANVAS.md#selection-and-keyboard-on-mac). Recovery remains paused and batch moves require separate safeguards.

### D-032 addendum — Browsing books on Mac

**Book personalization · Owner approved option B · Model: GPT-6.** Each book can have a curated monochrome symbol and an independently chosen Wada color. Default to the book symbol. Keep books recognizable as books, including without color. See [book symbol and color](LIST_AND_CANVAS.md#notebook-symbol-and-color) for proposed controls and acceptance checks. This decision does not authorize storage changes.

**Book colors are Wada pairs · Owner decision · 22 December 2026 · Model: Claude Opus 5.5.** A book’s color is one Wada combination with two parts: a cover color and a band color. Show it as a small book cover with a printed label band in the sidebar, the open book header, group headings and location lines. Keep the chosen symbol independent. See [book cover pairs](LIST_AND_CANVAS.md#notebook-cover-pairs). This replaces the single-ink shortlist in B3 and does not authorize storage changes.

**No outline on books · Owner decision · 22 December 2026 · Model: Claude Opus 5.6.** Offer eight pairs, including two bright covers: Apricot Yellow and Orange. Draw no outline around a book anywhere, in light or dark. This replaces the hairline edge chosen earlier the same day. The book’s name always sits beside or on its cover, so color never identifies a book alone.

**Books color their pages · Owner decision · 22 December 2026 · Model: Claude Opus 5.6.** Direction B is the chosen visual direction. An open book gives its Wada pair to the note list and the page: a full-width cover heads the list, both surfaces take a pale tint, and headings, links and quotes use the book’s ink. The sidebar and controls stay neutral. In All Notes the list stays neutral and the open note keeps its book’s colors. Notes outside a book use the neutral look. A paper or color someone picked for a note wins over its book. The full-width cover replaces the small cover in the open book header. See [book color on the page](LIST_AND_CANVAS.md#notebook-color-on-the-page) for proposed values, checks and open questions. This does not authorize implementation or storage changes.

**Color in the Mac note list · Owner direction, not final · 22 December 2026 · Model: Claude Opus 5.6.** In All Notes, a note’s title takes the cover color of its book, adjusted until it reads. Everything else in the row stays neutral except the small cover beside the book’s name. Inside a book, titles and times are plain, because one color on every title would say nothing. A small solid card and the book’s name in color head the list instead of the full-width cover, and the pale tint stays. This changes the list part of “Books color their pages” above and the cover-title sizes in “Book screens” below; the redrawn sizes are proposals. See [color in the note list](LIST_AND_CANVAS.md#color-in-the-note-list). It does not authorize implementation.

**Page grain · Owner decision · 22 December 2026 · Model: Claude Opus 5.6.** Book pages carry the same subtle grain as Everyday. See [paper and grain](WRITING_EXPERIENCE_RESEARCH.md#everyday-paper-and-grain).

**Book screens · Owner decision · 22 December 2026 · Model: Claude Opus 5.6.** Cover titles step from 46 to 30 to 24 pt before they are cut short. New Note Here is the main button in an empty book, with Move a Note Here… as a quieter link. An arrow beside the cover title opens the book’s menu. A window showing only the note keeps a small cover and the book’s name in the toolbar. Details are in [book color on the page](LIST_AND_CANVAS.md#notebook-color-on-the-page). Implementation is not authorized.

Owner-approved design · Model: GPT-6.3 Astra

Create a book with a name, visible destination and Wada color. A binder shows its child books followed by directly filed notes. View Options offers Include Nested Notes. Opening a book replaces the secondary list and Back restores the prior visit. Keep empty books visible with creation actions. Offer Book Info and contextual management. See [B1–B10](LIST_AND_CANVAS.md#notebooks-from-creation-to-return).

Search started inside a book defaults to that book. Show the scope and allow switching to All Notes in one action with the same query. This refines Mac presentation of D-054 results. Direct creation, populated moves and persistence still require their respective safeguards.

### D-032 addendum — Standalone stickies in List

**Sticky paper · Owner decision · 22 December 2026 · Model: Claude Opus 5.5.** Offer three paper finishes for a sticky: Plain (default), Ruled and Grid. Ruled and grid lines are printed faintly in the sticky's own ink. No grain, curled corners, photographic texture or printed header labels. The finish is chosen per sticky, independently of its color. See [sticky paper](LIST_AND_CANVAS.md#sticky-paper). Storage and PSC transfer follow the same open decision as sticky color.

**Sticky shadow · Owner decision · 22 December 2026 · Model: Claude Opus 5.6.** Use one soft shadow wherever a sticky appears as a piece of paper. Keep list rows flat. Stickies overlap only where someone places them, with a hairline ink-color edge there.

**Sticky editor · Option B approved · Model: GPT-6.** Give the writing background a subtle Wada paper tint and the folded-paper symbol a stronger tint. Preserve normal editing and the existing appearance inheritance rules. See [sticky color behavior](LIST_AND_CANVAS.md#sticky-notes-in-list) for the proposed transition to Automatic.

Owner-approved design · Model: GPT-6.3 Astra

Show standalone stickies alongside notes with a type filter. Omit a separate Stickies sidebar destination initially. Use a folded-paper symbol and a subtle Wada row tint, defaulting to Pale Lemon Yellow. Open the normal editor with a sticky indicator and immediate body focus. A title is optional. Derive the list label from the first meaningful line until the person supplies a title. Pinning is independent. Allow conversion both ways while retaining the same note, content and links.

See [List behavior](LIST_AND_CANVAS.md#sticky-notes-in-list). Storage, PSC transfer and page annotations remain separate decisions.

### D-032 addendum — Quick Sticky on Mac

**Window appearance · Option A approved · Model: GPT-6.** Use a minimal paper window with native rounded corners, a slightly stronger version of the sticky’s Wada tint and compact visible controls. Keep formatting available through slash commands and the selection toolbar. Follow the [Mac control placement](LIST_AND_CANVAS.md#mac-control-placement) for Float on Top and the footer.

Owner-approved design · Model: GPT-6.3 Astra

While Commonplace is running, a configurable global shortcut or File menu command opens one movable Quick Sticky window. Focus the body immediately, autosave to Loose Notes and preserve the main window’s writing position. Escape hides an unfinished capture for resumption. Done or Command-Return finishes it and returns to the previous app when available. Offer Float on Top independently of list pinning and Open in Commonplace for continuing with the same note. See [Q1–Q7](LIST_AND_CANVAS.md#quick-sticky-on-mac). A menu bar icon and capture while the app is closed remain future options.

### D-032 addendum — Home and moodboard formats

20 December 2026 · Owner approved the format direction. Model: GPT-6

- **Home uses option C**, JSON Canvas with optional Commonplace details. Preserve a usable standard layout for other readers. Reserve extra fields for behavior the standard cannot express.
- **Moodboards use option A**, standard JSON Canvas 1.0 in `.canvas` files. Keep them portable without requiring Commonplace. Any extension to moodboards needs a new decision.
- Both share the same open foundation. A custom JSON format (B) would require a separate translation step for other apps. Standard JSON Canvas alone lacks the richer Home behaviors. See the [comparison and compatibility checks](LIST_AND_CANVAS.md#one-json-file-per-board).
- This settles the board format question in D-032. File locations, exact Home fields, attachment transfer, PSC scope, conflict handling and implementation remain open. D-014’s Markdown-only alpha scope still applies.

### D-032 addendum — List control placement

21 December 2026 · Owner approved placement direction. Model: GPT-6.2 Sol

Keep binder and book navigation in the sidebar or the phone’s library navigation. Put View Options beside New Note in the desktop list header, with Search Notes below. Use the list’s overflow on compact layouts. Book identity and note location belong in the rows. Full dates belong in Note Info. Put item actions on native row menus, with keyboard and touch paths. See the [placement map](LIST_AND_CANVAS.md#where-the-list-controls-go).

This approves where the controls go. The hierarchy, durable dates, exact menu inventory and file operations remain separate decisions.

## D-033 — Consolidated development batches (2026-12-07–08, Owner-confirmed working method)
- **Decision:** Opus coordinates architecture/acceptance and reviews; Sonnet implements related work independently in substantial batches. Reuse existing sessions or request one, no subagents, no unnecessary back-and-forth, batch CI and diagnose failures before rerunning. Opus avoids routine coding. Preserve independent data-safety review, owner testing, approval for material decisions and merge/release gates.
- **Why:** The owner confirmed this method worked well in the AL-3 batch; reduces context transfers and unnecessary CI without sacrificing quality.
- **Consequences:** Supersedes one-task-per-session/fresh-context instructions and Opus-only-by-exception wording in D-009. No change to product scope, security, coverage or licensing rules.

## D-034 — Actual-model attribution (2026-12-09, Owner requirement)
- **Decision:** Every agent must sign its own contributions with its actual model identity, including its version where known. See [rules §14](../rules.md#14-git-and-delivery) for the canonical format and scope. Do not use generic client or provider branding as a substitute, guess versions or rewrite historical attribution.
- **Why:** Make authorship and independent review traceable across implementation, research, documentation and coordination.
- **Consequences:** Applies prospectively to all agents, including model-generated commit messages, PRs, reviews, substantive comments and reports. No application behavior or Git history changes.

## D-036 — Parallel product delivery and proportional verification (2026-12-12, Owner-approved methodology)
**Verification replaced by [D-135](#d-135--three-testing-levels-and-lighter-agent-rules-2026-12-26-owner-decision).**

- **Decision:** Retain AL-1–AL-5 as the reliability/private-beta track. Proceed independently with approved product slices, starting with W1 and a minimal visual system that evolves with the application. Develop complete user workflows rather than entire technical layers. Preserve the existing W1 proposal and D-035 on its branch; W1 screen approval is separate. Sonnet and Codex own non-overlapping batches; Opus coordinates and reviews.
- **Verification:** Match new checks to change risk. Preserve existing safety coverage, independent high-risk reviews, required CI, physical acceptance, synthetic-data restrictions, and owner merge/release approvals. Infrastructure work requires a demonstrated product need or risk. Design feedback should be early and practical.
- **Scope:** Roadmap order is approved; later specific designs, contracts, new dependencies, provider changes and releases are not. No application or PSC implementation changes in this documentation update.
- **Why:** Owner-approved development audit, 2026-12-12. Keep user-visible progress moving while reliability work finishes.

Model: GPT-6.2

## D-037 — Continuous visual Markdown and writing motion (2026-12-13, Owner-approved design direction; implementation not authorized)
- **Decision:** One primary continuous visual Markdown editing surface. Completed inline and block formatting remains visually stable while moving the caret; do not reveal a whole paragraph's Markdown just because it gains focus. Raw Markdown remains editable through a secondary document action rather than a primary two-mode switch. No separate reading mode. Retain Markdown typing, contextual formatting, shortcuts, typography and focus goals.
- **Motion:** Explore a smooth animated caret inspired by the owner's experience in Word. Exact easing, duration, desktop/mobile behavior and implementation remain open. Visual animation must never delay actual input, selection, or accessibility; respect system reduced motion and fall back to the standard caret when needed. No new motion framework approved.
- **Scope:** Supersedes D-031's two-primary-view presentation and cursor-dependent syntax revelation, not Markdown ownership, source fidelity, security, existing CodeMirror architecture or native shells. Existing W1 APK is a feasibility baseline, not final UX. Record design sessions before authorizing a consolidated implementation batch. No app, PSC, dependency, format or release changes authorized.
- **Evidence:** Owner feedback from W1 and writing design session 01; see [writing research](WRITING_EXPERIENCE_RESEARCH.md).

Model: GPT-6.2

## D-038 — Contextual text editing and caret behavior (2026-12-13, Owner-approved design; implementation not authorized)
- **Markdown transformation:** Recognized structural prefixes at valid positions transform after the completing space (e.g. heading, list, quote). Inline formatting transforms when a valid expression is complete. Moving through finished text does not reveal markers. Literal, escaped, code and unsupported text remain available and intact.
- **Continuation:** Completing typed inline Markdown exits the style. Editing within an existing formatted span retains its style. Formatting explicitly activated via toolbar or shortcut continues until toggled off. Exact navigation at hidden-marker boundaries and mixed selection behavior need detailed design/feasibility.
- **Structure:** Enter continues a list; Enter on an empty item exits it. Backspace at the start of an empty heading, quote or list item removes its structural formatting rather than unrelated content. Respect nested-list behavior and undo.
- **Caret:** Smooth nearby movement during typing, arrow navigation and deletion; distant repositioning is immediate. The logical insertion point always updates immediately. Preserve native touch selection, IME and accessibility; use standard caret with reduced motion. Exact distance, duration and easing are open.
- **Scope:** Refines D-037. No application, architecture, dependency, storage, PSC or release changes authorized. Continue design research on controls and commands before a consolidated implementation brief.

Model: GPT-6.2

## D-039 — Contextual formatting controls and command discovery (2026-12-13, Owner-approved design; implementation not authorized)
- **Desktop:** Floating selection toolbar plus explicit manual access when no text is selected. Adapt secondary actions to content type while keeping common actions and their positions predictable. Preserve keyboard shortcuts and accessibility.
- **Mobile:** Both keyboard-adjacent and floating selection-control arrangements are configurable. Preserve native selection handles, clipboard and IME; avoid overlap with selection or keyboard. Default, configuration placement and fallback on constrained screens remain design questions.
- **Slash commands:** Trigger at the beginning of an empty paragraph or via explicit invocation; searchable supported Markdown actions, keyboard/touch navigation and dismissal. Do not intercept ordinary slashes, URLs, paths or code. Cancellation must preserve typed content.
- **Motion:** Subtle coordinated transitions for toolbars, control states and command menus; respect reduced motion, preserve focus and avoid layout shifts or delayed input. No new animation framework approved.
- **Scope:** Refines D-037/D-038. No application, dependency, format, PSC, merge or release authorization. Continue typography and document-layout design before consolidated implementation approval.

Model: GPT-6.2

### D-039 addendum — Link labels and offline site icons

**Global link display · Owner approved · Model: GPT-6.3 Astra.** Offer Title, Site / Title and Simplified Address as app-wide defaults. Each link can override the default with any of these or Custom text. Choosing a display format preserves the full destination and honors explicitly supplied wording.

Owner-approved direction · Model: GPT-6.3 Astra

Use a compact page title for web links and offer a choice to include the parent website, for example **Apple / iPhone 18**. Respect the words the person supplied.

**Curated icons · Owner approved · Model: GPT-6.** Bundle a curated set of monochrome website symbols with the shared editor. Use the destination host to choose a symbol for both labeled links and plain web addresses. Use a globe for unknown or unsuitable sites. This supersedes downloadable favicons, cache management and permission prompts. Preserve the full URL. See [E15–E18](WRITING_EXPERIENCE_RESEARCH.md#link-display-and-offline-icons).

**Bundled site icons (2026-12-21, owner decision relayed by the coordinator).** Ship a curated set of monochrome symbols for frequently linked sites, chosen by destination host from one shared table. Include a symbol only after its file licence and the brand's use rules are both checked. Unknown sites keep the globe. No retrieval, remote icon service, persistent image cache or tracking. This supersedes the retrieval and cache direction above and in E15–E17.

Model: Claude Sonnet 5.6

## D-040 — Typography customization and synchronized appearance (2026-12-13, Owner-approved design; implementation not authorized)
- **Presets:** Curated, fully editable and reusable typography presets; semantic-role defaults and local overrides, not arbitrary per-word fonts.
- **Inheritance:** Application → binder → notebook → page → heading-defined section or individual paragraph. Each level can override and reset to inherited settings. Nested boundary precedence, exact available role controls and stable anchors remain to be specified.
- **Font sources:** Curated offline collection, installed system fonts where accessible and optional local font imports. Catalog, licensing, safe import, platform availability and fallback behavior require review. No font files or dependencies approved.
- **Controls:** Quick appearance settings plus advanced typography controls. Keep writing tools separate from appearance controls and ordinary Markdown formatting.
- **Synchronization:** Synchronize all Commonplace appearance preferences, including personal defaults, reusable presets and document/collection overrides, through an opt-in supported synchronization path. Do not override OS accessibility settings or force identical physical layout across screens. Sync style intent, not necessarily font binaries; locally unavailable fonts need predictable fallbacks. Data representation, conflict handling, font transfer/redistribution, section anchors, migration and PSC integration remain open. No new provider or network permission approved.
- **Scope:** Refines D-031 and D-037–D-039. Markdown remains authoritative; no proprietary inline syntax, metadata schema or app/PSC implementation authorized. Next: page composition and responsive layout design.

Model: GPT-6.2

### D-040 addendum — Personalization across devices

21 December 2026 · Owner approved the experience direction. Model: GPT-6.2 Sol

- Library defaults, reusable styles and palettes, and explicit note and collection looks should travel through opt-in appearance sync. Each device adapts the result to its screen and system accessibility settings. Show a local font fallback while retaining the chosen typeface.
- Keep viewport, focus, toolbar options and shortcuts device-local initially. Distinguish resetting to an inherited value from restoring the current style’s default for a control. Preserve D-109’s explicit width and spacing choices when switching styles.
- Whether editing a saved style updates every note that uses it remains open. The existing [personalization review](F7.md#personalization-across-devices) covers the proposed interactions. Appearance sync still requires a separate PSC scope and implementation decision.

## D-041 — Responsive document composition and collapsing metadata (2026-12-13, Owner-approved design; implementation not authorized)
- **Surface:** Centered adjustable writing column that adapts to available space; automatic responsive margins (not manually configurable margins). Continuous scroll, not fixed print pages. Compact, comfortable and spacious density presets with editable spacing values, independent of font selection.
- **Title:** Expressive document title at the top, transitioning to a compact native header when scrolled. Title identity remains separate from Markdown H1 and uses existing safe rename semantics.
- **Metadata:** Optional document metadata, with the owner's preference to explore collapsing it alongside the title. Breadcrumb/navigation path, last successful local save time and possible sync status are useful candidates; date, tags and origin remain optional. Exact content, ordering, placement, transition and narrow-screen behavior are open to refinement. Never conflate local save with successful remote sync; errors must remain discoverable even when collapsed.
- **Wide content:** Allow suitable images, tables and code to extend beyond the preferred text column; fit or scroll within the element on narrow screens, without horizontal overflow for ordinary prose. No expansion of supported Markdown dialect is authorized.
- **References:** Quiet (https://quiet.md/; official repository https://github.com/s1dashu/quiet-md) joins the design research references. Learn from its visual editing, folder stacks, theme/font separation, focus modes and document information row. Do not adopt GPUI, DocxXML, sync infrastructure or third-party assets by assumption.
- **Scope:** Refines D-037–D-040. No implementation, format, dependency, PSC, merge or release authorization. Continue visual identity and focus design.

Model: GPT-6.2

## D-042 — Personalized palettes, automatic document identity and focus (2026-12-13, Owner-approved design; implementation not authorized)
- **Palettes:** Actual curated Wada combinations plus custom user palettes. Preserve combination provenance and derive legible UI roles. Support accent-only, tinted and expressive document treatments. Independent application and document palettes with optional inheritance; derived dark palettes with optional manual refinement.
- **Automatic color:** The owner wants diverse document appearances without selecting every color manually; explore automatic palette selection based on title or another stable document attribute. Exact selection algorithm, assignment timing, rename behavior, inheritance precedence, palette catalog changes, and initial treatment remain open. A deterministic assignment from an approved curated pool, stable across devices, with explicit manual override and reset to automatic, is a proposed approach, not an approved algorithm. Avoid analyzing note contents or relying on remote services for assignment. No new metadata or storage design approved.
- **Decoration:** Optional covers, images and restrained decorative details; no AI-generated artwork or new bundled assets authorized. Keep accessibility and writing comfort central.
- **Focus:** Independently configurable chrome hiding, sentence/paragraph emphasis and typewriter scrolling. Preserve clear exit, keyboard/touch accessibility, contrast, reduced motion and native selection. Focus changes presentation only; preserve document and undo.
- **Scope:** Appearance synchronization goal D-040 applies. Preserve actual Markdown, privacy, native shells, and PSC contracts. Palette files, provenance/licensing, contrast derivation, sync representation, asset rights and specific settings remain open. No app implementation, dependency, format, PSC, merge or release authorized. Continue platform adaptations.

Model: GPT-6.2

## D-043 — Adaptive writing environments and automatic color assignment (2026-12-13, Owner-approved design; implementation not authorized)
- **Automatic palettes:** Owner selected stable document identity, with regenerate and manual override, and added that automatic color assignment should use an inferred title. Retain both requirements: title-informed automatic selection associated with a stable note identity. A candidate is to use an existing explicit/inferred title locally when initially choosing a verified palette and retain that choice for the note; the exact inference, assignment, persistence, rename and regeneration behavior remain open. Do not assume title inference requires AI, remote processing, a new content index or a change to title/file identity. Respect manual and inherited appearance choices. Do not silently upload titles or content.
- **Responsive navigation:** Adapt panes to available window space rather than fixed device classes; retain user pane preferences and editing state. Compact single-pane, wider optional navigation/list/editor compositions are the intended direction, not new W1 library prerequisites.
- **Input adaptation:** Adapt formatting controls to available space and input modality while retaining D-039's configurable mobile placements and accessibility alternatives. Native selection, keyboard/IME and pointer behavior take precedence over animation.
- **Appearance controls:** Native adaptive panels, sheets and popovers with consistent settings semantics. On compact screens prioritize essential metadata and reveal details on demand; save errors and sync conflicts remain discoverable.
- **Scope:** Synchronize appearance intent under D-040, not physical geometry or OS accessibility preferences. Refines D-041/D-042 without changing Markdown, native shells, CodeMirror boundary or PSC. Sessions 01–07 form the approved initial writing design baseline. See the consolidated design and proposed sequencing in [writing research](WRITING_EXPERIENCE_RESEARCH.md#consolidated-writing-design). No implementation, dependency, metadata, sync, merge or release authorization.

Model: GPT-6.2

## D-044 — W1 Batch 1 implementation authorization (2026-12-13, Owner-approved)
- **Authorization:** Implement only Batch 1 of the consolidated writing design (D-037–D-043) and its acceptance criteria. Reuse the existing Mac/Android feasibility work and approved CodeMirror editor boundary. This supersedes the implementation hold for this bounded batch only.
- **Deliverable:** Continuous visual Markdown and secondary raw source access; contextual Markdown transformations/continuation, smart structural editing, stable formatting, undo/selection fidelity; adaptive desktop/mobile controls with configurable mobile placement, contextual slash commands; nearby caret and subtle control motion where feasible with reduced-motion fallback; minimal reusable semantic typography/spacing/color roles, adaptive column and automatic margins, simple title/header. Preserve approved resizing. Deliver working Mac harness and isolated Android APK using synthetic notes.
- **Not authorized:** Native real-note save/sync integration, full collapsing metadata system, full typography/preset/inheritance system, palette catalog or inferred-title color assignment, covers, full focus suite, new library/pane infrastructure, Windows/macOS product expansion, appearance sync, new storage/schema/PSC changes, new dependencies or architecture changes. These remain planned design directions; Batch 2 and later work require separate authorization. No actual note content or credentials in the preview.
- **Execution:** Codex owns this implementation; Sonnet continues independent AL-5, Opus coordinates shared boundaries. Reuse existing session/branch and actual implementation evidence; reconcile documentation without overwriting parallel work. Proportional targeted checks, preserve all safety/security coverage and required CI; avoid repeated full CI. Report real limitations and the smallest alternatives for material feasibility blockers. Owner feedback and explicit merge/release approval remain required; no claim of physical acceptance without evidence.
- **Source:** Explicit owner approval of Batch 1, 2026-12-13. See [consolidated design](WRITING_EXPERIENCE_RESEARCH.md#consolidated-writing-design).

Model: GPT-6.2

## D-045 — Native writing controls and fuzzy document search (2026-12-14, Owner-confirmed design directions; implementation not authorized)

- **Native presentation:** The owner requests genuinely native macOS menus and formatting controls, an integrated transparent toolbar without a distinct background, and stable contextual controls without distracting scroll animation. Progressive scroll-edge blur and precise anchoring are design/feasibility proposals. Preserve D-003's shared CodeMirror editing area and D-039's contextual/manual controls.
- **Formatting:** Owner explicitly chose option B, a native searchable Aa formatting popover with visual style previews. Keep fuzzy formatting/slash command discovery. Standard menu-bar and keyboard access complement the popover. Exact command list and slash-menu presentation remain open.
- **Find in note:** Owner explicitly wants fuzzy matching enabled by default. Owner prefers the context-rich results inspector (option C) over the compact floating control (B), but has not finalized the layout. The preferred approach to evaluate is a native inspector with excerpts and a compact adaptation; exact search, matching/ranking, keyboard shortcuts and replacement behavior require refinement.
- **Why:** Native interaction conventions, predictable selection and the ability to inspect the context of a match before navigating. Avoid imitation system menus and duplicated editing logic.
- **Consequences:** Review the remaining formatting inventory, utility choices, native context menu, toolbar composition and appearance controls before authorizing a consolidated completion batch. The reported selection anomaly remains an acceptance blocker; M1 checklist success is not W1 acceptance. Keep real-note integration gated separately.
- **Scope:** Design-only refinement of D-037–D-044. No new implementation, dependency, file format, appearance storage, PSC, merge or release authorization. See [December 14 design checkpoint](WRITING_EXPERIENCE_RESEARCH.md#december-14--mac-evaluation-and-writing-completion-design-checkpoint) for owner feedback, proposals, comparison evidence and open issues.

Model: GPT-6.2

## D-046 — Consolidated W1 completion design and safety boundaries (2026-12-14, Owner-approved design; implementation not authorized)

- **Decision:** Approve the product design and final planning directions from sessions 08–13, as consolidated in the [W1 completion brief](WRITING_EXPERIENCE_RESEARCH.md#w1-writing-completion--consolidated-design-brief). This refines D-037–D-045. Native docked inspector, fixed rightmost search, customizable toolbar, approved Markdown inventory and interactions, keyboard-first command system, appearance surfaces and roles, accent-default Wada palettes, title/metadata and focus are confirmed. The brief distinguishes approved choices from open technical contracts.
- **Data:** Separate Markdown from appearance metadata; property-level inheritance; preserve moved section styling; managed attachment copies and non-destructive resize. Synchronize appearance preferences through PSC as a product goal; toolbar/shortcuts platform-specific, inspector layout and editing position device-local initially. Exact persistence, anchors, asset lifecycle, shortcut mapping, sync and secure bridge contracts remain open and require review.
- **Delivery:** One consolidated independent Codex assignment after separate implementation authorization; isolated synthetic-note Mac evaluation, Android compatibility, ordered internal checkpoints, focused engineering review and acceptance. Real-note integration is a separate safety gate. No new framework, dependency, format, schema, PSC implementation, real-note access, merge or release authorized by this design decision.
- **Why:** Preserve the completed design and reduce fragmented implementation work without bypassing established safety or engineering review.

Model: GPT-6.2

## D-047 — W1 completion implementation authorization (2026-12-14, Owner-approved)

- **Authorization:** The owner authorized one consolidated implementation batch for the [W1 completion brief](WRITING_EXPERIENCE_RESEARCH.md#w1-writing-completion--consolidated-design-brief) (D-037–D-046), taken over from PR #15 on the same branch. Ordered checkpoints: A editor correctness, B Markdown editing, C native macOS interface, D search and keyboard, E typography, palettes and focus.
- **Deliverable:** A separate, directly runnable Mac evaluation app using synthetic documents, an updated Android preview where feasible, an engineering audit, verification evidence, proposals for open contracts and an owner checklist. Existing M1 and W1 apps are preserved.
- **Not authorized:** Real-note access, production autosave, persistent attachments, appearance sync, PSC changes, new storage schemas, merge or release. Material dependency, architecture, security and format decisions still return to the owner.
- **Source:** Explicit owner assignment, 2026-12-14.

Model: Claude Opus 5.5 (claude-opus-5-5)

## D-048 — W1 completion implementation choices (2026-12-15, engineering, within D-047)

- **Evaluation connection only.** The practice Mac window and page exchange plain messages about invented notes (editor/src/host.mjs). This is not the real-note bridge, which still needs its own approved contract.
- **No new packages.** Four modules already locked and bundled are named directly. More code languages would need owner approval.
- **Fonts and palettes** are unmodified files with recorded digests and licences. The Wada set is a licensed transcription, not checked against the printed book.
- **Page scrolling** moved from the editor to the page, so macOS draws its own toolbar edge effect.
- **Temporary state.** Appearance, shortcuts, toolbar, positions and added files last until quit. Open storage questions and recommendations are in [W1 results](testing/W1_COMPLETION.md#contracts-that-need-your-decision).

Model: Claude Opus 5.5 (claude-opus-5-5)

## D-049 — Move Up/Down on a heading moves its section (2026-12-16, owner decision)

- **Rule.** With the caret (or a selection inside the heading line) on an ATX or Setext heading, Move Up/Down moves the whole section, as dragging does. It swaps only with the neighbouring sibling section: same level, same parent. A higher heading, a skipped level, the note's intro text or the end of the note means nothing moves, so no text changes which heading it belongs to.
- **Long notes (2026-12-23).** Commands that carry a whole block (move, drag, Select Block, indent, fold) first read the note to its end. If that takes longer than `reading.wholeParseMs` they do nothing, never part of the block; asking again carries on. Model: Claude Sonnet 5.6.
- **Unchanged.** A paragraph, item, quote, code block or several selected blocks move exactly as before. A heading inside a quote or list item is not a section. Dragging can still land anywhere.
- **Why.** Moving a heading alone left its text behind, which surprised people. The owner chose the section move on 2026-12-16.

## D-050 — W1 refinement choices (2026-12-16, owner decisions)

- **Primary platform.** The macOS desktop is where W1 is developed and evaluated. The editor stays portable; Android gets applicable shared improvements; Windows follows when hardware is available. Real notes stay gated.
- **Mac CI job** builds and checks the evaluation app and keeps builds as downloads for 90 days.
- **Inspector button** replaces the toolbar's Search. Search stays in Edit > Find, Command-F and the ••• menu.
- **Relative spacing.** (Replaced in part by D-051: the named densities, free percentages and measures are gone.) Line and paragraph spacing are percentages of the typography style (100% is the style's own); the three named densities are fixed pairs of them. The column may be a percentage of the available width.
- **One attachment action.** "Attach File…" covers pictures and files. Only listed kinds are accepted.

Model: Claude Sonnet 5.5 (claude-sonnet-5-5)

## D-051 — Appearance values are a few named choices (2026-12-17, owner decision)

- **One table** (`editor/src/appearance.mjs`) defines every choice; the Mac panel, Quick Appearance, Settings and the browser panel draw from it. Nothing is stored between sessions.
- **Column** Narrow, Regular, Wide = 50, 70, 90% of the available width (Narrow and Regular also stop at 34 and 44 em). **Line Spacing** Tight, Regular, Loose = 90, 100, 115%. **Paragraph Spacing** Small, Regular, Large = 50, 100, 250%. Each is a three-stop slider.
- **Text Size** and each style's size are percentages in steps of 5 (80–160). Per style: Weight Regular, Semibold, Bold; Letter Spacing Tight, Regular, Wide; Space Above (headings) Small, Regular, Large = 50, 100, 150% of the style's own. Line Height is no longer a panel control.
- **Pictures** are centred. "Automatic" (no stored width) is natural size, never wider than the column, never enlarged, never taller than 60% of the window. Widths move in steps of 5% (20–100) from either edge; the Size menu offers Automatic, Small 40, Medium 70, Full 100.
- **Full screen (Mac).** With a full-height inspector AppKit's transparent toolbar shows a differently coloured rectangle at the far left, and the window background has no effect on it (measured on a real screen). The title bar is therefore a standard, non-transparent one while in full screen and transparent again when windowed; the switch is made in the window's full-screen callbacks. The checks wait for the system's did-enter and did-exit notices and report NOT RUN when they never come.
- **Block handle** appears on hover, a click selects the block (or section), a drag shows a card and an open slot, and Escape or leaving the writing area cancels. A heading's section lands only before a heading of the same or higher level, or at the end.

Model: Claude Sonnet 5.5 (claude-sonnet-5-5)

## D-053 — Mac app with the writing editor, on an evaluation library (2026-12-17, owner decisions and engineering)

Number chosen to avoid D-045–D-052, which open branches use more than once; reconcile those when they merge.

- **Owner decisions.** A new note starts with the cursor in its title. Deleting acts at once and offers Undo; notes stay in Recently Deleted until removed. Each note's look is remembered in one small file in the notes folder. The owner asked for research before choosing where pictures live.
- **Pictures:** one shared `attachments` folder. The core already reserves it (D-004 and the original plan), quiet.md uses the same shape, and renaming a note then changes no file or link. A folder per note needs every rename to move files and rewrite links; Obsidian users rely on plugins for that. Cost: the folder is one flat list.
- **One editor, one window.** The approved W1 window, toolbar and panels become the app. M1 supplies the notes model, storage, recovery and list. The M1 plain editor and its line-ending code, and the separate W1 practice app, are removed once their tests are carried over.
- **The page owns open text; the app asks for it when saving.** No second live copy to disagree with. Contract: [EDITOR_HOST](specs/EDITOR_HOST.md).
- **Approved by the owner:** the five core additions and the editor messages in that contract, for the evaluation library only.
- **Not included:** real notes, sync, folders, several windows or tabs, spatial Home. The real library needs the owner's approval after the safety checks.

Model: Claude Opus 5.5 (claude-opus-5-5)
## D-052 — Mac app project, core linking and storage (2026-12-14, Accepted for M1)
- **Decision:** `apps/macos/project.yml`, built with XcodeGen 2.49.1 (checksum-verified in CI, MIT, build time only); SwiftUI `NavigationSplitView`; macOS 14 or later; Swift 6 language mode. The core is the existing `commonplace-ffi` cdylib, universal (arm64 and x86_64), install name `@rpath/libcommonplace_ffi.dylib`, embedded in `Contents/Frameworks`. Swift bindings are generated into build output (module `CommonplaceCore`), compiled as their own static target in Swift 5 mode. Notes live in `~/Library/Application Support/Commonplace/Library`, private copies in `.../State`. Development builds are ad-hoc signed and not sandboxed. Line-ending preservation is ported to Swift (`LineEndings.swift`) until a shared core version is approved. No read-only mode: the Mac text view holds any UTF-8 text.
- **Why:** A dynamic library matches Windows and Android and avoids two static Rust libraries (with PSC) in one app in M4.
- **Alternatives:** Static linking (duplicate runtime symbol risk); committing an Xcode project (ruled out by D-008).
- **Consequences:** Sandboxing, a hardened runtime, real signing and notarisation are needed before distribution. Recently Deleted is used for delete; the system Trash is not.
## D-054 — Note list previews and local search (2026-12-13, Owner-approved E1 scope; renumbered from a second D-050)
- **Decision:** One read-only core function, `search_notes(query)`, returns note rows with a plain-text preview. An empty query is the full list. Matching is plain substring matching per word with Unicode lowercase folding; every whitespace-separated word must appear in the title or the text. No fuzzy matching or ranking; results are newest first, as in the list. Notes that cannot be read (not valid text, deleted mid-search) are skipped, never an error and never quoting note text. No index, no new files or state, no note text in logs.
- **Why:** The note list and search are the first everyday-use screens. Scanning files on demand is simple and safe for the library sizes in scope.
- **Consequences:** Matching reads every note on each query, which is fine for hundreds of notes; an index would need a new decision if libraries grow far beyond that. The `id:` block is not searchable. The preview strips Markdown for display only.

## D-055 — The library is three columns with hide states (2026-12-17, owner decision)
- **Decision:** The library screen is **sidebar | list | note**, the layout of Notes and Mail. The sidebar holds places and the library commands (New Note, Search Notes, Recently Deleted); the list column holds the search field and the rows; "…" keeps only note commands. Three hide states: all three, hide sidebar, note only. The window remembers the choice and adapts when narrow (D-043). Notes search lives in the list column; ⌘F follows keyboard focus; Escape first closes popups or the selection, then moves focus to the note's row. Rows have a right-click menu; a short swipe shows Pin and Delete, a full swipe deletes with Undo.
- **Why:** It is the shape Android (list and detail panes) and Windows (navigation view) use, so one behaviour carries over to all three.
- **Alternatives:** Two columns (the M2 evaluation app); a search tab in the inspector.
- **Consequences:** Spec: [LIBRARY_UI](specs/LIBRARY_UI.md). Built in Batch 2, not in M2-F1. Focus mode hides both columns.

**Mac sidebar follow-up · Owner decision · Model: GPT-6.2 Sol.** Remove the Commands section entirely. New Note lives in the list header with its existing fallback when the list is hidden. Search Notes lives in the list search field. New Binder and New Book live in the collection heading’s add menu. Keep existing menu bar and keyboard routes. This supersedes the Mac sidebar command rows above. The collection heading’s display name is still open.

## D-056 — Pinned notes are stored by the core (2026-12-17, owner decision; storage approved)
- **Decision:** Pin is the second swipe action. Pinned ids are kept in one small core-owned file beside `looks.json` in the library's `.commonplace` folder, in pin order. It is written atomically; a missing or damaged file means "nothing is pinned" and never blocks opening notes; a note deleted outside the app is dropped. The notes' own text is never touched. Syncing pins stays behind the sync safety gate.
- **Why:** Same safety rules as looks, and one implementation for every platform.
- **Consequences:** A CORE_API and file-format addition, written before it is built (Batch 2), with tests for the three cases above and an independent review.

## D-057 — ⌘K opens the command palette; Add Link moves to ⇧⌘K (2026-12-17, owner decision)
- **Decision:** ⌘K / Ctrl+K opens the command palette; Add Link becomes ⇧⌘K / Ctrl+Shift+K and can be changed in Settings › Keyboard Shortcuts. Today's "Find Command…" is the palette's starting point. What it searches (commands, notes, later binders and notebooks) and how it looks is still to be designed.
- **Supersedes:** the writing plan's Cmd-K for links.
- **Consequences:** Built in Batch 2 after a short design pass; until then the shortcuts are unchanged.

## D-058 — No shortcut hint after a toolbar click (2026-12-17, owner decision)
- **Decision:** The brief "Bold ⌘B" message after clicking a toolbar button is removed, with its setting. Shortcuts are taught by tooltips, menus and command search. The control's own VoiceOver announcement is enough.

## D-059 — Date grouping and pins move into the Rust core (2026-12-17, owner decision)
- **Decision:** Grouping the list by last edited (Today, Yesterday, earlier) moves from the Mac app into the core, with pins, so Android and Windows group identically. Rule: if another platform would need the logic, it does not go in Swift.
- **Consequences:** A CORE_API change, recorded in [CORE_API](specs/CORE_API.md) before it is built (Batch 2). Numbers D-054 to D-059 were taken after the highest used on any open branch (D-053); other branches that use D-045 to D-052 more than once reconcile when they merge.

Model: Claude Sonnet 5.5 (claude-sonnet-5-5)

## D-060 — The window title is a breadcrumb whose name fades in (2026-12-17, owner decisions; superseded by D-061)
- **Decision:** The window title shows the note's folders inside the library, then its name (`Architecture › Material studies › Concrete`), with Saved or Edited as the subtitle. The name segment is hidden while the note's own title is in view and fades in when it scrolls away. Never above the library root, no absolute path; long paths shorten in the middle, never the name; assistive technology reads the whole path. Folder segments are display only until Batch 2. Replaces the plain "note name" title of the earlier B8 decision.
- **Bridge addition (owner approved, "Yes, approve"):** one additive page-to-app event, `titleVisible {session, visible}`, sent only on change, session-checked, no note content ([EDITOR_HOST](specs/EDITOR_HOST.md)). It replaces an unused, session-less `titleVisible` message from M2.
- **Why:** Matches the desktop design research (a breadcrumb and a direct route Home) and Apple Notes' title behaviour.
- **Spec:** [LIBRARY_UI §5](specs/LIBRARY_UI.md).
- **Withdrawn:** an app-to-page `inset {top}` call (approved earlier the same day) is not part of the bridge. WebKit's obscured insets already put the page's top at the toolbar's bottom edge, so adding the inset counted the toolbar twice and showed the title and the name together. Only the `titleVisible` boolean remains. The name appears when the title is fully under the bar (8 px) and goes as soon as it is back below the edge; the dead band between stops flicker.

Model: Claude Sonnet 5.5 (claude-sonnet-5-5)

## D-061 — The title is as in Apple Notes; the note list is an AppKit table (2026-12-18, owner decisions after testing)
- **Decision:** (1) No note name in the toolbar. The list column shows the place ("All Notes", "Recently Deleted") with the note count below it; the note's toolbar holds only buttons and Saved/Edited as a small label in a fixed-width slot. `NSWindow.title` stays the note's name, hidden, so the Window menu, Mission Control and VoiceOver name it. Folder paths stay in list rows. Supersedes D-060 (breadcrumb, animation, `Breadcrumb.swift`, its timing tokens).
- **Bridge change (owner approved):** the page-to-app event `titleVisible` is removed from [EDITOR_HOST](specs/EDITOR_HOST.md), with the editor's scroll watching.
- **Escape and ⌘Return:** Escape in the note closes what is open, then collapses a selection, and never moves focus; ⌘Return moves focus to the open note's row. The Escape key monitor and its id list are removed.
- **(2) The Mac note list is an `NSTableView`** (view-based, inset style, sections as group rows) in place of the SwiftUI `List`, for native swipe (`rowActionsForRow`: Delete first, so a full swipe deletes; then Pin or Unpin) and animated row changes (remove, insert and move rows from a diff, never a whole reload). It replaces a view, not a system or dependency; list state stays in `NotesModel`.
- **Shared behaviour:** [LIBRARY_UI §3–§5](specs/LIBRARY_UI.md); Android and Windows copy Apple Notes the same way.

Model: Claude Sonnet 5.5 (claude-sonnet-5-5)

## D-062 — The picture pass: stable, movable, no bars (2026-12-18, owner feedback C11–C14)
- **Decision:** Pictures keep their place and size while typing (identity by address, proportions remembered), are moved by dragging the picture as a block, show no caret beside them, have no handle bars (the pointer at the edge is the control), and show the width only while it is changed. Two quick presses on an edge open the sizes list (the "%" button no longer shows).
- **Why:** Owner feedback C11–C14 after testing M2 F2. Apple Notes behaviour where it covers it. No bridge or file-format change.
- **Not reproduced:** C5, C6, C8 (and C9, C10) could not be shown in a browser test; guard tests for C5 and C8 were added and pass. They stay open until seen in the real window.

Model: Claude Sonnet 5.5 (claude-sonnet-5-5)

## D-063 — Proportionate testing and parallel batches (2026-12-18, owner decision)
**Testing parts replaced by [D-135](#d-135--three-testing-levels-and-lighter-agent-rules-2026-12-26-owner-decision).**

- **Decision:** Testing matches what can break. Standard platform controls, system materials and system colours are trusted for appearance, text size and contrast; no light/dark picture pairs or tests for them. Each behaviour is tested once. Rigorous regression tests and independent review stay for anything that can lose data (saving, files, deletion and undo, pins, sync, recovery, migration). Work runs as parallel batches split by area, each on its own branch merged by the coordinator into the single PR line: code first, test once at the end, push once, report once.
- **Why:** The owner found batches too slow, with the same behaviour checked repeatedly across suites, appearances and pictures.
- **Where:** [AGENTS.md, Testing](../AGENTS.md#testing).

Model: Claude Opus 5.5 (claude-opus-5-5)

## D-070 — Dragging and tables, Notion-style (2026-12-18, owner videos E1–E3; editor batch 4)
- **Decision:** (1) Letting go at or above the top edge drops the block first in the note; letting go beside or below the window still cancels. A cancelled drag flies back to a place inside the window and never fades away. (2) While a block is carried, the note draws no caret or selection; the card is smaller and slightly see-through (`dragging.cardScale`, `cardOpacity` in `config.mjs`) and becomes full size and opaque as it lands. The landing is measured once: the card's destination is worked out from the layout and the neighbours glide from where they are drawn, over the same time. (3) Tables: a cell has a thin outline; while a cell is edited the note's own caret and selection layers are hidden, so no bar or caret shows outside the table; "+" buttons at the right and bottom edges add a column or row; the block handle stays available while a cell is edited (starting a drag closes the cell); right-clicking a cell makes it current, so the existing `table.*` commands apply from the menu and the command list. (4) C6: the list marker's line height is capped so it is never taller than its line.
- **Why:** E1–E3 from the owner's videos. No file-format or bridge change (the `context` message already carries `table`).
- **Not reproduced:** C5, C8 (guard tests pass in Chromium; known mistake 19c), C9, C10. C6 was not seen in Chromium either; the marker fix is a precaution that needs a look in the real window.

Model: Claude Sonnet 5.5 (claude-sonnet-5-5)

## D-080 — The message is a glass capsule (2026-12-18, Mac batch 4, brief from the owner)
- **Decision:** a message (Undo, a failure) is one line in a capsule of the system's glass (`NSGlassEffectView` on macOS 26, the standard material before): the text, a plain-text **Undo** and a small close (×) in place of "Dismiss". An Undo goes by itself after `AppConfig.undoMessage` and **stays while the pointer is over it** (the time starts again when it leaves; `NotesModel.holdNotice`). Other messages wrap to three lines and stay until closed; the full text is its tooltip and its VoiceOver label. VoiceOver announces it when it appears. It sits over the writing area, so hidden columns and focus mode do not hide it (KNOWN_MISTAKES 18).

Model: Claude Sonnet 5.5 (claude-sonnet-5-5)

## D-081 — ⌘K is a Spotlight-style glass panel built from the menus (2026-12-18, Mac batch 4)
- **Decision:** a native floating panel on glass with a large field (no web view). Empty: **Recent** (the notes opened this run, newest first, filled from the library's newest; `AppConfig.paletteRecent`) then **Suggested** (the first enabled commands of the menus named in `AppConfig.paletteSuggestedMenus`). Typing: **Notes** (name matches above text matches, from the core's own search) and **Commands**, the section with the best match first and the best match selected. Return runs, arrows move (the pointer too), Esc closes and the keyboard goes back where it was; ⌘K toggles.
- **Commands are the menu bar's own items** and their own validation: a disabled item is never listed, nothing is listed by hand (the few system items offered are named in `AppConfig.paletteSystemActions`). Added to the menus: Pin/Unpin Note (⇧⌘P), Show in Finder, View › Focus, View › Appearance Mode (Light, Dark, System, remembered). The page's command aliases are no longer searched (menu names only).
- **No new storage:** recent notes live in memory (`RecentNotes`), so "Recent" starts from the library's newest after a launch.
- **Escape after the palette:** closing ends the typing in the palette's field first, hands the keyboard back to the note and tells the page to focus. In the self-test run (the app is not truly in front) Escape in the page still does not work after the palette; see HANDOFF.

Model: Claude Sonnet 5.5 (claude-sonnet-5-5)

## D-082 — Focus mode is three separate switches (2026-12-18, Mac batch 4)
- **Decision:** View › Focus: **Enter/Leave Focus Mode** (⇧⌘F), **Hide Interface** (sidebar, note list, inspector and toolbar; leaving puts back exactly what was showing, the person's own hide choices are not overwritten), **Emphasize Paragraph** and **Typewriter Scrolling** (the editor's own, through its existing commands; `editor/` is unchanged). Entering turns on hide interface and paragraph emphasis; typewriter is opt-in. Each switch is remembered on this Mac and is what the next "Enter" uses. A quiet **Exit Focus** capsule appears when the pointer reaches the top edge (band `Metric.focusBand`), fading unless Reduce Motion. Esc (the page's own, when nothing else is open), the capsule and the shortcut leave focus mode, which also turns the other two off.
- **Known limit:** with hide interface off, Esc has no page handler to leave focus (the shortcut and menu do). If the editor session adds Esc for emphasis-only focus, nothing here needs changing.

Model: Claude Sonnet 5.5 (claude-sonnet-5-5)

## D-083 — The note list looks like Apple Notes on macOS 26 (2026-12-18, Mac batch 4)
- **Decision:** the list is drawn in the window's own colour; the place, the count and the search field are the top of the column on every macOS version (changed from a top accessory with rows scrolling under it, see the D-109 addendum), so header, list and Tasks share the column's one background. Bold section headings (sticky, in the window colour), thin separators inset from both edges (none under the selection or a heading), and the system's rounded selection: accent when the list has the keyboard, grey when not (text colours follow).
- **Seen:** on a tinted palette the accessory's scroll-edge area was the system's lighter surface, not the paper, with a hard edge above the first heading; the full-screen band check treats the list column as its own surface.

Model: Claude Sonnet 5.5 (claude-sonnet-5-5)

## D-071 — Table grips, the picture ring, motion for what appears (2026-12-18, owner feedback G2, G3, G4, G6; editor batch 5)
- **Decision:** (1) Tables: hovering a cell shows a grip at its row's left and its column's top. Clicking a grip selects the whole row or column (highlighted); Delete or Backspace removes it as one undo step; dragging a grip moves it (one undo step, new `rowTo` and `columnTo` actions in `table.mjs`). Right-clicking a grip makes that row or column's cell current, so the Mac's right-click menu offers the `table.*` commands for it. The grip's own pop-up menu is not drawn by the page: the host's right-click menu serves. (2) The `context` message gains one additive field, `tableLine` ("row" or "column", or null), saying the pointer is on a grip. No message type or existing field changed; a host that ignores it keeps working. (3) A picture whose line holds the caret or selection shows a thin accent ring hugging it (same corner radius, small gap; `pictureRing` in `config.mjs`); when the selection is exactly that line, the grey selection box is not drawn, and the focus outline is off. (4) Things that appear on hover or selection (table "+", grips, the ring) fade in over `motion.appearMs` (160 ms); none with Reduce Motion.
- **G4, measured:** an empty line is exactly as tall as the same line with text (30 px each) beside a picture, table, heading or code block, so there is no empty-line style to equalise. The picture still moves one line when text is typed on the blank line under a table: Markdown needs a blank line between a table and the text under it, so the editor inserts one (see `separateFromTables` in `markdown.mjs`). That shift is the file format, not a styling fault, and was left alone.
- **Not done:** the slash and table menus are drawn by the host (the Mac app), so their motion belongs to the Mac session.

Model: Claude Sonnet 5.5 (claude-sonnet-5-5)

## D-084 — One message component for the whole app (2026-12-18, Mac batch 5, owner feedback G5)
Every transient message (undo-delete, failures, save problems, and the page's brief words such as copy) goes through one `MessageCenter` and is drawn by the one D-080 capsule, in one place (bottom centre of the writing area). One at a time; the newest replaces the old. How long each kind stays is in `AppConfig` (brief 3 s, Undo 10 s, problems 15 s); the pointer over a message pauses it; VoiceOver announces it. An action button only for Undo (nothing exists to retry). Alerts stay only where a decision is needed or the app cannot go on. Problems used to stay until closed; they now go after 15 s because the save state in the toolbar keeps saying "Not saved" if the problem remains.

## D-085 — ⌘K with no results (2026-12-18, Mac batch 5, G1)
"No Results" has its own fixed room under the field, the Suggested commands still show below it, and the glass is the regular style with a tint of the window colour (`Metric.paletteTint`) so the note behind cannot compete with the typing.

## D-086 — Motion (2026-12-18, Mac batch 5, G6)
All timings are in `Timing`: palette in 0.2 s growing from 0.96, out 0.1 s; message in 0.2 s with a 6 pt rise, out 0.15 s; focus mode's columns slide together over 0.25 s. Reduce Motion (and a locked-screen test run) leaves a cross-fade or none. Columns shown or hidden by hand already animate through the system.

## D-087 — Focus exit button (2026-12-18, Mac batch 5, G7)
A small glass button in the window's top trailing corner, present all the time while the interface is hidden, faint (0.35) until the pointer is near, tooltip "Leave Focus Mode (⇧⌘F)" read from the menu. It replaces the hidden top-edge capsule.

## D-088 — Table right-click menu (2026-12-18, Mac batch 5, G2)
Flat groups with separators (insert row, insert column, delete row/column, Align Column ▸, Move ▸, Delete Table) built from the page's `table.*` commands; the layout is `AppConfig.tableMenu`. Titles are the page's own ("Add Row Above"), not "Insert…": the editor session owns them.

## D-072 — Focus mode motion, table command titles, the bullet's caret (2026-12-18, owner feedback H3 and the open list; editor batch 6)
- **Decision:** (1) The dimming fades (`motion.focusFadeMs`) when the active paragraph changes and when paragraph or sentence emphasis is turned on or off; typewriter scrolling glides over `motion.typewriterMs` instead of jumping; Reduce Motion makes both instant. (2) Table commands are titled "Insert Row Above/Below" and "Insert Column Left/Right"; the ids (`table.rowAbove`, `table.columnBefore`, …) are unchanged. (3) The list bullet is drawn by CSS from `data-mark`, so the widget's box is what the editor measures: the caret after "- " now waits where the text will start instead of inside the bullet.
- **Checked, no change needed:** the page sends no hint toast on toolbar presses (it only sends real notices such as refusals); Tab in a plain paragraph keeps focus and does nothing, in a list it indents (existing tests). The blank line under a table is left as it is (G4 follow-up, owner decides after F4).

Model: Claude Sonnet 5.5 (claude-sonnet-5-5)

## D-089 — Focus mode keeps one real toolbar button (2026-12-18, Mac batch 6, H3/H4)
In focus mode the toolbar stays and shows only "Leave Focus Mode", a normal toolbar item added after the inspector button (the trailing slot), same size and style as the others; every other item hides with the system's own fade (before macOS 15, which cannot hide single items, the whole toolbar hides). The floating corner button is gone. Why the F4 transition showed no fade: the toolbar hid instantly, the columns only slid, and the page swapped in one frame. Now the columns slide and fade together over `Timing.focus`, and a picture of the page is held over it and faded out (the cross-fade). Reduce Motion: no slide, fade only.

## D-090 — Swipe actions are chosen in Settings (2026-12-18, Mac batch 6, H2a/e)
Each side of a note row holds up to two of Pin or Unpin, Delete, Rename, Show in Finder, kept as preference text (`AppConfig.swipeKeys`); the default is the old one (right-to-left: Delete, Pin). The first is the full-swipe action. A click anywhere outside the list now puts an opened row back. The progressive blur, softer spring and bounce-back (H2 b–d) need our own swipe tracking in place of the system's `rowActions` and are not built.

## D-091 — Color Use is one slider; it tints the note page only (2026-12-18, Mac batch 6, H1)
Accent Only, Tinted and Expressive are three stops of the same slider the layout sliders use. With Tinted or Expressive the window, list and toolbar use the system's plain colour; with Accent Only they keep matching the page's plain paper, as before.

## D-092 — Style changes are coalesced (2026-12-18, Mac batch 6)
While a style change is running for a property, only the newest value waits. Hovering over fonts no longer queues work the page then does one by one before the font goes back.

## D-096 — Our own swipe on the note list (2026-12-18, Mac batch 7, H2 b–d)
The system's row actions are replaced by `SwipeController`: two fingers sideways move the row with the fingers (a pull past the buttons is drawn at a share, the rubber band); on lifting, distance and the fingers' speed decide open, closed or full; it settles on a spring made from the system's two numbers (how long it seems to take, how much it bounces) and bounces back when it closes. The buttons come in from the edge and fade in. A full swipe runs the side's first action (Delete keeps its Undo). One row is open at a time; a click outside the buttons or scrolling closes it. VoiceOver reaches every action as a custom action of the row. Reduce Motion: a short slide, no bounce. The arithmetic is `SwipeLogic` (tested); every number is `AppConfig.swipe` or `Metric`. The Settings choice of actions (D-090) is kept.

## D-097 — The slash command list is a standard popover (2026-12-18, Mac batch 7)
It was a custom glass panel; it is now an `NSPopover` (system material, arrow, shadow) that never takes the keyboard. The selection bar above the text stays a glass bar like the toolbar (it is a toolbar, not a menu). The message capsule and ⌘K keep their glass by D-080 and D-081. Every other menu or popover was already a system `NSMenu` or `NSPopover`.

## D-098 — No hint under the floating bar (2026-12-18, Mac batch 7)
"Bold ⌘B" was the system tooltip of the floating bar's buttons, not a toast. Those tooltips are removed; shortcuts are taught by the menus and ⌘K.

## D-073 — Handle zone, focus on the title, steady scrolling past pictures (2026-12-18, owner feedback and video; editor batch 8)
- **Decision:** (1) The block handle appears only while the pointer is within `dragging.hoverZone` (56 px) left of the block's text, not anywhere over the paragraph; touch and keyboard access are unchanged. (2) In focus mode the title dims like any paragraph, and the text steps back while the caret is in the title. (3) Focus emphasis already follows typing, arrows, Command-arrows and Return. (4) C10: a picture's proportions are read before it is drawn, its widget gives CodeMirror an `estimatedHeight`, and a picture drawn from known proportions no longer moves the page when its file is read again (that was adding the picture's whole height while scrolling up). No Markdown or bridge change.
- **Not covered:** editing a table cell does not move the emphasised paragraph (the note's own selection stays where it was).

Model: Claude Sonnet 5.5 (claude-sonnet-5-5)

## D-100 — The system's swipe on the note list again (2026-12-18, Mac batch 8; replaces D-096)
The owner found our own swipe inverted and odd and asked for the native one. `tableView(_:rowActionsForRow:edge:)` is back (trailing edge = swipe left, leading = swipe right); the custom tracking and its numbers are removed. Its blur and bounce cannot be tuned, and that is accepted. The Settings choice, a click elsewhere closing it, and full-swipe Delete with Undo are kept; VoiceOver gets the actions from the system.

## D-101 — Swipe settings (2026-12-18, Mac batch 8)
A grouped form with a "Swipe Left" and a "Swipe Right" section, each with "Full swipe" and "Second action"; only the second may be "None". Since a side always has a full-swipe action, swipe right now starts as Pin (as in Apple Notes); swipe left stays Delete, then Pin.

## D-102 — The slash list: the menu's material, closes on scroll (2026-12-18, Mac batch 8; extends D-097)
It stays a standard popover (of the public surfaces tried beside a real menu, its glass is the closest), with the highlight inset as in a menu. A real `NSMenu` would take the typing from the note. It keeps its arrow. Scrolling the note closes it, as the system's completion lists do.

## D-103 — Full screen keeps the transparent title bar (2026-12-18, Mac batch 8)
The transparent title bar is superseded by [D-117](#d-117--the-toolbar-is-the-systems-own-2026-12-22-owner-decision).
Switching it off in full screen put a white bar over a tinted page. It now stays transparent, so the page runs under the toolbar with the system's scroll-edge effect. The pale rectangle that was the reason for switching it off appears only with a full-height inspector and no sidebar; in full screen the inspector therefore starts below the toolbar (`allowsFullHeightLayout`).

## D-104 — Focus mode keeps the page's width (2026-12-18, Mac batch 9; the owner chose it)
Entering focus holds the web view at the width it had, centred in the pane, so the text only slides and never re-wraps; focus no longer widens the column. A window narrower than that shrinks it. The pane's side bands are drawn in the page's colour and pass clicks and scrolls to the page. The page-picture cross-fade is removed. The scroll bar is at the right edge of the held page, not of the window.

## D-105 — Focus mode's motion is the system's (2026-12-18, Mac batch 9)
The columns use only `NSSplitViewItem`'s animated collapse; our alpha fade and implicit animation around them are removed. Toolbar items still appear at once: `NSToolbarItem` has no animatable hidden state, and the whole toolbar is not hidden instead.
## D-106 — Android A1 library preview (2026-12-18, owner-approved scope and build upgrades)

Model: GPT-6

The [A1 brief](ANDROID_A1.md) defines the scope. Use the existing Android app
with a separate evaluation ID and first-use samples. This keeps real libraries and W1 separate
while exercising the native save path. Use the Rust search and grouping APIs. Merge previews
onto the complete unfiltered list so unreadable entries keep their normal open error.
Use Material Expressive with local Roboto Flex, compare Haze on the list header with a stock
surface and keep Android's motion settings. No additional editor, gestures, sync, pin commands
or new formats. [Results and limits](testing/ANDROID_A1.md). Review is pending.

## D-107 — Android A2 writing preview (2026-12-18, owner-approved scope)

Model: GPT-6.2-sol

A2 adds the shared CodeMirror writing area with AndroidX WebKit 1.18.0 and reuses
the Android library and Rust writer. The separately installed preview uses
invented notes. The writing page has one editable title. Formatting is docked
by default, with a floating option for a selection. The editor host contract
continues to govern revisions, saving and closing. Typed slash remains literal
until native dismissal can clear the current request under an approved bridge
decision. [Review evidence and limits](testing/ANDROID_A2.md).

## D-108 — The Android minimum is Android 12 (2026-12-19, owner decision)

Model: SubQ Savant 1.4 Free

The owner raised the Android minimum from API 26 (Android 8.0) to API 31
(Android 12). Compile and target stay at 37.1/37. Dynamic color is guaranteed
from Android 12, so the static-scheme fallback is removed. CI tests API 31 and
API 37 emulators in place of API 26 and 37. The design research keeps Android
15-18 as the evaluation priority; this sets the floor, not the target.

## D-109 — Mac F7 appearance and adaptive command palette (2026-12-20, owner decision)

Model: GPT-6

For [Mac F7](F7.md), refine D-040 and D-051. Offer a curated font list plus More Fonts.
Remove individual text-role controls for size, weight, letter spacing, heading spacing and
paragraph spacing from the interface, including Customize Style. Presets determine those
values. Keep overall text size, width and line spacing adjustable. Preview Everyday,
Editorial, Journal and Technical. Choosing a preset applies typography, spacing and layout
and leaves colors alone. Offer curated color swatches and an optional custom color picker
with automatic contrast protection.

Offer application defaults, binder overrides and individual note overrides. Preserve existing
values at hidden levels. New installations follow System with Everyday, System font, 100%
text size, Regular width and line spacing, Automatic color and Accent Only treatment.
Respect explicit appearance choices.

**Approved preset layout defaults**

| Style | Width | Line spacing | Paragraph spacing |
|---|---|---|---|
| Everyday | Regular | Regular | Regular |
| Editorial | Regular | Loose | Regular |
| Journal | Narrow | Regular | Large |
| Technical | Regular | Tight | Small |

When switching styles, keep explicit Width and Line Spacing choices at the scope being edited.
A preset supplies its layout defaults for unset values. Resetting one of those controls uses
the current preset's default for that control. Preserve overall Text Size, color and stored
overrides for hidden controls. Binder inheritance is a separate decision. See [F7-E's preset
research](F7.md#approved-preset-layouts) for the rationale and focused acceptance checks.

Refine D-081 and D-085. Start ⌘K compact and expand with results. Retain native glass,
menu validation, keyboard behavior and space for no results and suggestions.
This design approval does not change storage, editor contracts or other platforms.

Preset layout decision recorded by GPT-6 (version not exposed).

### D-109 addendum — Mac toolbar and style choices (owner decision)

- The gray band at the top of the list (2026-12-23, owner chose option B after removing `.soft` did not help): the place, count and search field are no longer the column's top accessory. They are the top of the column on every macOS version, the list starts below them, and nothing is painted over an edge. Removed with it: `headerInAccessory`, the accessory margin (`Metric.listInset` is one 24 pt value), and the accessory handling in `focusIsInList`. Its commit can be reverted alone; the checkpoint tag `checkpoint/before-list-rebuild` is the state before both list changes.
- The header as a bar over the list (2026-12-23, owner chose J/K): on macOS 26 the note list reaches the window's top and the place, count, search (and the Tasks switch, and Recently Deleted's actions) are a `safeAreaBar` over it; before 26 the same header is a `safeAreaInset` above the list. The table's top inset follows the bar's height (`NoteListView.topInset`). More room opens the list: an empty first line (`Metric.listLead`, 16 pt) scrolls with the content, so a pinned heading never carries it. Tasks headings use `HeadingCount` (VoiceOver says tasks).
Group save status and optional word count on the left of the writing toolbar, in that order, as “Saved · 34 words”. Keep writing controls on the right. Use compact style rows in the inspector and a two-by-two grid for the four built-in styles in Settings. The inspector prioritizes access to nearby controls while Settings gives the previews room for comparison.

The owner chose plain, noninteractive status text with a small icon beside each label. Leave the background clear. Hide the word-count icon and separator with the count. Move **New Note** to the top right of the note list, above Search Notes. Keep the editor’s + for inserting content into the open note. Defer the [F7 follow-up](F7.md#word-count-and-style-picker) until visual refinement and experience research are finished.

Model: GPT-6

### D-109 addendum — Built-in typography updates

**Archivo direction · Owner approved · Model: GPT-6.2 Sol.** Use one shared Archivo family across Mac, Windows and Android for Everyday prose and the principal note, book and sticky titles. Keep native menus and small controls, user overrides and separate preset identities. See the [Everyday preview roles](WRITING_EXPERIENCE_RESEARCH.md#everyday-first-visual-pass).

**Everyday headings · Owner decision · 22 December 2026 · Model: Claude Opus 5.5.** Everyday headings also use Archivo, at 700, so the page keeps one voice without photos.

**Quiet paper and grain · Owner decision · 22 December 2026 · Model: Claude Opus 5.6.** Everyday uses the Quiet paper look, on warm neutral paper. Its page carries a subtle paper grain at the middle of three strengths compared, in light and dark. Book pages carry the same grain over their own tint. Stickies stay without grain. See [paper and grain](WRITING_EXPERIENCE_RESEARCH.md#everyday-paper-and-grain). Implementation is not authorized.

Owner approved the behavior for existing notes. Model: GPT-6.2 Sol

When an approved typography update changes a built-in preset, existing notes that follow that preset pick up its revised defaults for values they inherit from it. Keep explicit overrides, including choices equal to a previous default. This applies to updates of built-in typography. The proposed typefaces and the update behavior for user-created styles remain open. See the [typography comparison](WRITING_EXPERIENCE_RESEARCH.md#stronger-default-typography).

### Names under review

**Sections and notebooks · Owner decision for the designs, not final · 23 December 2026 · Model: Claude Opus 5.6.** Binders are now **sections** and books are **notebooks**. The order is section, notebook, note. The owner chose to use the names on the whole [visual identity canvas](https://claude.ai/artifact/Ne1XDubkKug392cqmAwiun) and in the design notes. Earlier decisions, plans, build notes and the [desktop research](DESKTOP_DESIGN_RESEARCH.md) keep the names they were written with.

- **Clash.** The editor already uses "section" for a heading and the text under it. Call that "text under this heading".
- **In the app · Approved by the owner, not built · 23 December 2026.** Change only the words people see, in one batch on the Mac and in the editor, after the owner accepts the current Mac test build. Stored data, file formats, people's folder names and code names stay as they are. Keep the saved Group By choice working when its label changes.
- **Labels approved with it.** The Mac sidebar heading is "Notebooks", with New Section and New Notebook in its + menu. "This Section" becomes "Text Under This Heading". The editor's fold commands say "heading".
- **Appearance level · Owner decision, given in the Coordinador session · 23 December 2026.** "This Notebook" becomes "This Library". Its description must say that it covers every note in the library and wins over All Notes. Merging the two levels is not part of the rename. It needs its own plan, because saved looks must be carried over.
- **Earlier meaning.** D-010 first used Sections for folders inside a book, one level lower than here.
- **Similar app.** OneNote puts sections inside notebooks, the opposite order, which may confuse people coming from it.

### D-109 addendum — Inspector tabs, style rows and spacing (2026-12-21, owner decision)

- The inspector's Info, Outline, Appearance and Search tabs stay visible in one system segmented control, in every pane. Search's field and Done sit beneath them.
- Inspector style rows drop the "Aa" sample. Each shows the name in the style's body typeface, a short description and a trailing check: Everyday "Clean and versatile", Editorial "Classic serif, long-form writing", Journal "Personal and relaxed", Technical "Precise and monospaced". Saved styles say "Saved style". The Settings comparison cards keep "Aa". This replaces the row design in the addendum above.
- From macOS 26 (2026-12-23, owner requests: "I want to use this type of component for the inspector", then "Inspector not using the actual material glass component", then "Maybe 3 but it doesnt have that sliding glass behaviour", then "which version matches the already existing toolbar buttons? Also apply this style of slider on the new inbox today upcoming all thingy and everywhere else where it applies") the tabs are one shared sliding glass switch (`GlassSwitch`): a single piece of the system's regular glass, the style of the toolbar buttons and `Glass.shell`, that slides to the chosen tab over a quiet track, one 30 pt height in all four places (Craft's is about 30 pt; ours was first 44). Text tabs are as wide as their own label plus an even share of the spare width, so Inbox, Today, Upcoming and All fit a 240 pt list column at the standard text size. It is custom because the native capsule segmented control, tried first, showed a solid blue selection at rest and dividers between segments; the glass slide cannot be had from it. It is used in four places: the inspector tabs, the Tasks views (a pop-up menu stands in when the four names do not fit), the search scope, and the search matching. Menus, radio buttons, Settings, date pickers and the three-stop sliders are unchanged. The choice is made once, when a click or drag is let go. The model is the truth: the glass rests on its value, also when a choice is refused or answered late. Arrow keys move it (clamped, right-to-left aware) and the group is one Tab stop. Older systems keep the plain segmented picker.
- Scope and inheritance explanations move into a help button beside **Change**. Sliders name the chosen stop once, under the slider.

Model: Claude Sonnet 5.5

### D-109 addendum — Paper grain on Mac (2026-12-22)

On Mac the grain shows only on Everyday with Accent Only. It never shows under Increase Contrast, in print, on stickies or on a chosen paper.

Model: Claude Sonnet 5.6

## D-110 — Explicit book roles and the first note move (2026-12-21, owner decision)

Extends [D-010's addendum](#d-010-addendum--explicit-binders-and-books) with the contract it left open. The owner chose option A for both questions.

- **Roles.** Existing notes and folders stay at their paths. The Mac app keeps explicit binder and book roles in `.commonplace/roles.json`, beside `looks.json`, written only when a role changes. A missing file means no roles, so existing libraries behave as before. The app re-reads the file before writing and applies only its own change; a file it cannot read whole (damaged, not UTF-8, an unknown role or an unusable folder) is left unchanged and the person is told. A folder is a book only because the file says so, never because of its depth. Empty books and binders stay visible and openable. The root is Loose Notes and is never a container role. The file is app metadata, not a note; whole-library sync must treat it like the looks file, not as Markdown content.
- **Move.** One core operation, `move_note(id, destination)`, is shared by **Move To…** and dragging a note onto the sidebar. It creates the destination folder, keeps the note's name, bytes and id, and never replaces a same-named note. The open note stays open with the same session and reading place; a failed save or move leaves it where it was and says why. Undo moves it back.
- **Drag safety (21 December 2026, Model: Claude Sonnet 5.5).** A dragged row carries a private type and a per-drag token, and the app remembers which rows it is dragging. A drop counts only when they match. A drag of more than one note is refused whole. Undo moves a note back only while it is still where that move put it.
- **Why.** One durable file is easy to back up, inspect and exclude from sync, and it survives an empty book. One move operation keeps the two entry points from drifting and keeps identity and links intact.
- **Alternatives.** A marker file inside each folder (roles travel with a folder, but hidden files scatter through the library); inferring roles from depth (rejected, it makes moving a folder change its meaning); moving files from the app without the core (rejected, it loses the core's identity and conflict guarantees).
- **Limits.** Mac only for now. Drag and drop needs a real-window check. Relative plain-Markdown links in a note are not rewritten by a move; the app's own attachment links are library-absolute and survive. PSC behavior for roles and moves still needs validation.

Model: SubQ Savant 1.4 Free

## D-111 — Routine work needs no approval (2026-12-21, owner decision)

The owner found that agents asked for approval at every step, and that a session would not act on the coordinator's instructions until the owner repeated them.

- **Decision.** The routine steps in [rules.md §14](../rules.md#14-git-and-delivery) have standing owner approval inside an assigned batch, including one assigned by the session the owner chose as coordinator. Agents report them afterwards.
- **Still the owner's.** Dependencies, unplanned systems, file format, core API and editor bridge changes, uncovered design choices, possible data loss, force pushes, deleting unmerged work, releases, money, accounts, credentials and permission settings.
- **Unchanged.** Independent review for data-safety work, and green CI before a merge.
- **Limit.** This file cannot switch off an app's own permission prompts or an agent's built-in safety rules.

Model: Claude Opus 5.6

## D-112 — The editor toolbar is translucent glass (2026-12-21, owner request)

Superseded on 2026-12-22 by [D-117](#d-117--the-toolbar-is-the-systems-own-2026-12-22-owner-decision), then confirmed again on 2026-12-23 (see the end of this entry). The later decision stands. The app has not caught up: it still uses D-117's system toolbar.

On macOS 26 the title bar is transparent in windowed mode as well as full screen (this refines [D-103](#d-103--full-screen-keeps-the-transparent-title-bar-2026-12-18-mac-batch-8)). The editor column's toolbar uses the system's regular glass tinted with the paper, clipped so its rim never shows and faded at the foot. Text under it is softened, never a solid bar. A window that is not the main window (the system greys glass then) uses a slightly see-through paper wash; Reduce Transparency uses solid paper. The palette or a popover taking the keyboard does not change the bar. No custom blur. Sidebar, list and inspector still reach the top.

Model: Claude Sonnet 5.5

**Confirmed 23 December 2026 (owner decision).** The glass stays. A design guide note that went back to the default toolbar material no longer applies.

Model: Claude Opus 5.6

## D-113 — One editor bridge message for the link display preference (2026-12-21, owner approval relayed by the coordinator)

- **Decision.** Settings → Writing → Links → Default Display offers Title (initial), Site / Title and Simplified Address. The Mac sends it to the page with `linkDisplay` ([Editor host](specs/EDITOR_HOST.md)). Only this preference is added.
- **Limits.** It applies to newly written link names. Saved and typed labels are never rewritten. Hosts that do not send it behave as before.

Model: Claude Sonnet 5.6

## D-114 — Batch 2 storage and reminder contracts

- **Status.** Approved by the owner on 2026-12-21. Relayed by the coordinator session, which quoted the reply "Yes, I approve the full set, continue batch 2".
- **Asked.** A created date in each new note, the file's own date for Last Edited, one library file for book and sticky details, task dates on the checkbox line with deadline times as plain text, the reminder defaults including the last day of shorter months, and creating notes directly inside books and binders.
- **Contracts.** [Core API](specs/CORE_API.md#batch-2-additions-approved-d-114): A, C, D, E and F.
- **Known costs.** The library file does not sync, so type and tint stay on one device. Other Markdown task tools may read these lines differently ([compatibility](specs/CORE_API.md#third-party-compatibility-limitations-not-acceptance-items); [D-115](#d-115--task-scheduling-needs-no-obsidian-trial-2026-12-21-owner-decision)).
- **Editor bridge, approved later the same day.** Checkbox messages only, shapes in [EDITOR_HOST](specs/EDITOR_HOST.md#batch-2-checkbox-messages-approved-2026-12-21-d-114). Relayed by the coordinator session, which quoted: "Yes, I approve the checkbox scheduling change" and "I also approve the minimal editor bridge additions necessary for the already-approved Tasks and Reminders experience. Keep these changes narrowly scoped, documented and independently reviewed."
- **Not covered.** The open sticky's paper message, and any other bridge change. The bridge commits still need independent review.

Model: Claude Sonnet 5.6

## D-115 — Task scheduling needs no Obsidian trial (2026-12-21, owner decision)

- **Decision.** Commonplace's scheduling controls are on. Its deadlines, reminders, repeats and notifications work by themselves, checked by our own regression tests. Readable Markdown and compatibility are kept where practical; other tools' limits are documented [separately](specs/CORE_API.md#third-party-compatibility-limitations-not-acceptance-items) and are not acceptance items. Data-safety checks and independent reviews stay required, and application builds stay deferred.
- **The owner's words**, relayed by the coordinator session: "Obsidian compatibility is desirable but is not a prerequisite for Commonplace's functionality. I do not want to install or manually test Obsidian. Remove the requirement for an Obsidian trial before enabling Commonplace's task scheduling controls. Preserve readable Markdown and compatibility wherever practical. Commonplace's own deadlines, reminders, recurrence and notifications must work independently. Prioritize correct behavior, data preservation and cross-platform Commonplace compatibility. Verify our own Markdown reading and writing through appropriate regression coverage. Document third-party compatibility limitations separately. Keep all required data-safety checks and independent reviews. Continue Batch 2 without waiting for me to test another application. Keep application builds deferred."

Model: Claude Sonnet 5.6

## D-116 — Repeat completion, repeat end dates and sticky paper on the page (2026-12-21, owner approval relayed by the coordinator)

- **Asked.** (1) Checking a repeating task's box inside a note moves it to its next date, using a small editor-to-app message. (2) End dates written "every week until 2027-03-01"; 29 February repeats on 28 February in ordinary years. (3) Open stickies and Quick Sticky show their paper color on the writing page, using a small app-to-editor message.
- **The owner's words**, relayed by the coordinator session: "Yes, I approve all three changes, including the minimal editor bridge additions and repeat-rule format. Please include these requirements: Completing a repeating task from the editor, Tasks list or notification must use consistent behavior. Preserve the original checkbox, note context and recurrence schedule. Provide Undo for advancing a recurring task. Advance overdue recurring tasks to the next future occurrence without creating duplicates. February 29 repeats fall on February 28 in ordinary years and return to February 29 in leap years. Preserve the equivalent original-day behavior for monthly repeats. Support an optional recurrence end date. The final occurrence stays completed. Apply the approved Wada paper tint to stickies, with a slightly stronger tint for Quick Sticky. Respect inheritance, manual overrides, dark mode and readability. Preserve all data-safety protections and independent review requirements. Continue implementation and review. Keep the combined build deferred."
- **Contracts.** [Core API E](specs/CORE_API.md#e-tasks-and-reminders-in-the-checkbox-line), [Editor host](specs/EDITOR_HOST.md).
- **Paper color.** A chosen Sticky Color, else the fixed writing palette the note inherits (its lightest colorful one), else Pale Lemon Yellow. D-043's stable automatic color does not exist yet, so an Automatic scheme uses the fallback.

Model: Claude Sonnet 5.6

**Addendum (2026-12-23): the end day is the person's.** Owner's words: "For tasks copy what other apps do instead." Completing never creates an occurrence after the end day. A person may move a task past it; such a task stays open, and completing it is final. The end day changes only when the person changes it.

Model: Claude Sonnet 5.6

## D-117 — The toolbar is the system's own (2026-12-22, owner decision)

**Status.** Contradicted by the owner's later confirmation of [D-112](#d-112--the-editor-toolbar-is-translucent-glass-2026-12-21-owner-request) (2026-12-23). The app still behaves as below until the coordinator settles it with the owner.

The Mac window uses the default macOS toolbar material, windowed and in full screen. The app sets no title-bar transparency or separator style and draws nothing behind the toolbar: no glass, wash, mask, gradient or scroll-driven fade. Toolbar controls and their places are unchanged. This supersedes D-112 and the transparent title bar of D-103. Relayed by the coordinator session.

Model: Claude Sonnet 5.6

**Addendum (2026-12-23, owner approval relayed by the coordinator), corrected 2026-12-25.** The owner approved removing the line under the note's toolbar. The first attempt, `titlebarSeparatorStyle = .none` on the note's split item, did not remove it and has been taken out. WebKit draws the line itself, as a hard scroll edge, whenever the page is told the toolbar's height (`obscuredContentInsets`). The app now passes that height to the editor instead ([D-134](#d-134--one-editor-bridge-message-for-the-covered-edges-2026-12-25-owner-approval-relayed-by-the-coordinator)), and scrolled text stays sharp under the toolbar. Model: Claude Sonnet 5.6.

## D-118 — Moving and renaming binders and books, saved order, binder color (2026-12-22, owner decision)

Model: Claude Sonnet 5.5

- **The owner's words**, relayed by the coordinator session: "yes, I approve all three" (moving and renaming books and binders that contain notes, saving the sidebar order, saving binder icon colors).
- **Core.** `move_folder(from, to_parent, new_name)`: one rename of the folder, no replacement, cycle and link checks, case-only rename allowed. [Contract](specs/CORE_API.md#folder-move-and-rename-saved-order-binder-color-owner-approved-2026-12-22).
- **Library file.** Additive keys `order` (names of child binders and books per parent) and `binders` (color per path) in `library.json`. No format change.
- **Mac.** The app saves every open editor under the folder (or refuses the move), moves the folder, then rewrites `roles.json` and `library.json`. The rewrite is repeatable. Both files are checked as writable before anything moves.
- **Interrupted move.** The owner approved a temporary record with two fields, `from` and `to` ("yes, I approve both", relayed 2026-12-22), kept only while a move is unfinished. It is written before the move and removed after the labels are written. It is kept in the app's own state folder, not in the library, so a synced library never carries it to another Mac (a second Mac has no record and sees only folders and labels as the first one left them). At launch the app decides from the exact folder names in the parent's listing: moved (finish the labels, which is repeatable), not moved (drop it), or unclear or unreadable (keep it, say so, refuse new moves). Menu: Forget Unfinished Folder Move clears a kept record and changes nothing else; Finish Unfinished Folder Move writes the labels of the new folder, and with both folders still there asks first, naming both, because the old folder would lose its labels to the new one. Before a move, `to` must be free and `from` must exist.
- **Labels under another spelling.** Matching stays exact. Before a move, labels (roles, book entries, binder colors, saved order) kept under another capitalization of the folder's name, including a differently spelled parent, are brought to the disk's spelling as a step of their own, and only when no separate folder with the stored spelling is on the disk. A spelling that cannot be checked refuses the move with nothing written. An entry the disk's spelling already has wins; the other is left where it is. The sidebar can still list both spellings until that first move or rename.
- **Known limits.** Relative links in a note (pictures, attachments) are not rewritten when a folder changes depth. Commonplace still shows them, because the editor drops leading "../" before resolving (`files.mjs`), but the written link would be wrong in other apps. Finish Unfinished Folder Move writes labels only when the new folder is there. A folder is named to the core as the disk spells it, so accented names in another Unicode form still move. If only the parent's saved order holds the other spelling, and no role, color or book does, the folder loses its place in line when renamed. Renaming a folder to the exact capitals that an old label still holds is refused with "There is already a folder with that name there"; nothing is changed.
- **Fixes after review.** A library that cannot be listed refuses the move. `roles.json` is read again just before it is written (it has no hash). A leftover label at the new place never beats the folder that arrived. The folder rename refuses to replace on macOS as on Linux.
- **Not done.** Links inside notes are not rewritten, as with moving one note. Recently Deleted keeps the old path.

## D-119 — Undated tasks use `#task`; New Task writes to a "Tasks" note (2026-12-22, owner approval relayed by the coordinator)

- **Which checkboxes are tasks.** A checkbox line with a due date, reminder or repeat, or the whole tag `#task` (not `#tasks`, `#task/x`, or inside code, a link or a comment). Every other checkbox stays in its note. Existing checklists are never tagged or rewritten.
- **New Task** adds `- [ ] … #task` to the end of the loose note `Tasks.md`, made on first use. A note of that name the app did not set up is used only after the person agrees. If the note used before is no longer `Tasks.md` and there is a `Tasks.md` too, the person is asked which. Nothing is added while that note cannot be read or saved, or while Quick Sticky keeps it.
- **Clearing** a task's last date, reminder or repeat adds `#task` to that line only, also when the note is open (the editor may add it, and take it off again on Undo; owner approval, 2026-12-22); Undo restores the line.
- **Which note.** Remembered on this device only; nothing new is written to the library. Another device asks once.
- **Limit.** An existing checkbox is not tagged from inside the editor: that needs a bridge change, which is not approved.

Model: Claude Sonnet 5.6

## D-120 — View Options and Add live in the window toolbar (2026-12-23, owner request relayed by the coordinator)

- View Options and Add (New Task in Tasks) are native toolbar items at the trailing end of the list column. This replaces their place in the list header.
- Recently Deleted has neither. With the list hidden only Add stays.
- The header keeps Back, book symbol, title menu, count, search, scope and filters.

Model: Claude Sonnet 5.6

## D-121 — Mac Tasks views and Undo (2026-12-23, relayed by the coordinator)

- Tasks views are Today, Upcoming and All (default). Today includes overdue. Upcoming is after today. All is every explicit task; undated ones are under No Deadline. The Inbox view (undated tasks in the Tasks note) was removed on 2026-12-23: the owner could not tell what Inbox was for. A new task without a date still saves to the Tasks note.
- A rename from the list changes only the words of one line, and writes nothing when the line cannot be proved to be the same task.
- Ticking a task always offers Undo.

Model: Claude Sonnet 5.6

## D-122 — The "/" command list is a glass panel (2026-12-23, owner request relayed by the coordinator; replaces D-097 and D-102 for this list only)

The owner asked, as relayed by the coordinator: "could we also rework the / menu? Something more like this, maybe not with the subtitle but in that shape, using swift ui liquid glass and done properly please". Their picture shows a rounded panel with no arrow, opening under the typed text, with roomy rows and a soft gray rounded highlight inset from the panel edge.

- It is the app's `FloatingPanel` with the system's own glass (a material with an edge before macOS 26). It never takes the keyboard, so the note keeps the caret and typing, as D-097 required. The arrowed popover is gone.
- Rows are a symbol and the name, no subtitle, with the shortcut at the trailing edge in secondary text. The highlight is a neutral system fill, inset from the panel edge with its corner concentric with the panel's; with Increase Contrast it is the system's strong selection colour.
- It lines up with the start of the "/" text and sits below it, or above when there is no room below. Like a menu it may run past the window's bottom and sides, to the screen's visible edge; its top stays at the top of the visible text, so it never covers the toolbar. The side is chosen when it opens and kept until it closes, so it does not slide across the typed line while the matches narrow; it crosses only when its side cannot hold one row. When neither side holds every match it shows fewer rows and scrolls. Only when not even one row fits is it hidden, which the page does not know (a known limit). It never covers the line being typed. Its height follows the matches with the app's short ease (none with Reduce Motion).
- Kept from D-097 and D-102: scrolling the note closes it, and the commands and their order. It also closes when the window loses focus, closes or shows another note.
- Not changed: the editor, the bridge and the core. The Task and Mention rows in the picture are a later batch.

Model: Claude Sonnet 5.5

## D-123 — Starting a Task in a note, and Add to Tasks (2026-12-23, owner approval relayed by the coordinator)

The coordinator asked the owner: "Do you approve step 1, including that small connection between the editor and the app?" The owner typed "yes aprove!". Step 1: "Task in the `/` menu: this starts a task inside a note that also shows in Tasks. You could also add an existing checkbox to Tasks, or take it out." This replaces D-119's limit (an existing checkbox could not be tagged from inside the editor) for this command only. No file format change.

- **Task** (`newTask`) writes D-119's line, `- [ ] … #task`. It is beside Checklist in "/", Insert and Command-K, and "task" finds it first. Checklist is unchanged. No default shortcut.
- **Return** at the end of a Task's title starts the next Task. On an empty Task it leaves the list (one level out when nested) and removes the tag. Backspace on an empty Task takes the tag with the box. In a numbered Task, the next one gets a checkbox too; plain numbered checklists behave as before. This is for undated Tasks: after a dated one, a list gets what Return gives any checkbox line there (a numbered one gets `2. ` with no box).
- **Keeping the tag with its box.** Forward Delete cannot remove the space before an empty Task's title, and lines pasted into a title go after the Task's line, which keeps its tag and dates (a line whose markers cannot be told apart, or that ends in a block id, is pasted into as ordinary text). Only a deletion inside one line is ever held back.
- **Add to Tasks / Remove from Tasks** (`tasksTag`) changes the tag only. Dates are never removed; a line in Tasks by its date alone, or an ambiguous line is left alone. In front of a block id the tag can be removed, with the id kept last and as written, but is never added; Task over several lines skips such lines. A right-click command runs only while the line still matches what its menu named. The tag goes before a completion date.
- **Symbol.** An undated checkbox line shows a Tasks symbol in place of `#task`, also while the caret is in its title. A dated line shows its date and keeps `#task` written.
- **Dates in words (2026-12-23, owner feedback).** A task's words and symbol stay while the caret is anywhere in its title, including its end and a line opened from Tasks. The Markdown shows only when the person goes into it (a click on the words, Left or Right), or has it selected, and the words return when the caret moves back to the title or leaves. End, Up, Down and a click past the line go to the end of the title; Return there, or before nothing but closing marks, leaves the dates on their line; further in, it splits the title as before. Deleting to the end of the line from inside the title stops at the title's end, swapping characters across it does nothing, and dropped text lands there, keeping the closing marks of bold, code or a link balanced. Several lines dropped, dragged or pasted on the words go after the Task and its subtasks; into a title, the first line stays there and the rest follow the same way (with `tasks: true`). The dated Return and the words apply without `tasks: true` too (Android); the symbol does not. A deletion that would enter what is hidden, or write the next line onto it, shows it and removes nothing on that press. Presentation only: no text, format or bridge change. Model: Claude Sonnet 5.6.
- **Empty Task.** The line is `- [ ]  #task` (two spaces) until a title is typed, so the box leaves the second space to the text. This part is not limited to the Mac: on every host, a box followed by two or more spaces or tabs and then only `#task` takes one of them, and the rest is text.
- **Hosts.** Both commands and the symbol need `tasks: true`, sent only by the Mac.

Model: Claude Sonnet 5.6

## D-124 — Mac Tasks list: rows that open in place (2026-12-23, owner approval relayed by the coordinator)

The owner approved a mockup with changes, and asked for the date panel to be improved. Replaces the New Task panel, View Options > Show Completed, and on the Mac the quick dates at the top of the Schedule popover (Option C in DESIGN_DIRECTION).

- One click opens a row: title, then Date, Reminder, Repeat and Note as standard buttons with system menus. No extra card behind it: the open row is not the List's selection, so no system fill shows either. The title renames on a double click or Return.
- The date panel has one subject (date and repeat, or reminder), a month calendar, and Cancel and Save below. Saving one subject leaves the other as written.
- "Alert on This Mac" is a switch showing what will happen. Untouched, nothing new is stored.
- A new task is typed into the list. Words are kept until added or discarded with Escape.
- A tick is written at once; the row moves about 2 seconds later. Completed is a section at the bottom, closed by default.

Model: Claude Sonnet 5.6

## D-125 — Moving a repeating task asks: only this one, or all future (2026-12-23, owner approval relayed by the coordinator)

The owner's choice: "Ask me, like Things". Changing the due date of a weekly, monthly or yearly task asks with a standard dialog: Only This One, All Future, Cancel. The dialog says when the task comes up next after each. Daily repeats, a time-only change, and a rule changed in the same edit do not ask; neither does a move where both answers mean the same.

Approved addition to the task line format: `every week on Monday`, and `every March on the 3rd` (the February 29th form, for any day). The end day is unaffected. Android and the editor read the words but do not act on them.

A move that keeps the rule's days (the 5th of one month to the 5th of a later one) keeps the rule as written. A reminder moves with the date and keeps its distance from it.

**Moved earlier (owner decision the same day, relayed by the coordinator).** The line remembers the original day while the task is moved, and completion removes it: `🔁 every month on the 15th, moved from 2027-01-15`, after any `until`. The owner was shown that older versions and the phone cannot move such a task on until updated. Written only for Only This One moved earlier; the first original day is kept until the date reaches it, or All Future, another repeat or no repeat removes it. Completing goes to the first rule day after the original day, the date and today.

Open: when that completion passes the end day, the box is ticked and the clause stays, because removing it in the same edit needs an editor change.

Model: Claude Sonnet 5.6

## Book colors addendum (2026-12-23, relayed by the coordinator)

Pair names are `pair-<cover name>`; derived colors come only from `BookPalette`; the card keeps 3:1 against the sidebar in both modes by lightness only; Automatic stays uncolored. An open note's page takes its notebook's pair, on screen only; a sticky's paper and chosen looks win; Increase Contrast removes the tint.

Model: Claude Sonnet 5.6

## D-126 — Deleting a task from the Tasks list (2026-12-23, owner request relayed by the coordinator)

A task can be deleted by swiping left, from the right-click and More menus, or with the Delete key while it is selected. Delete removes that task's line and nothing else, and offers Undo. When lines are nested under the task, the app asks first and deletes them with it. It refuses, with a message, when the line no longer reads as shown, or when identical tasks make the choice unclear. Undo puts the same bytes back in the same place, and refuses when the lines around that place changed.

Model: Claude Sonnet 5.6

## D-127 — A new task goes to the Tasks note without asking (2026-12-23, owner decision relayed by the coordinator)

A task added with no note chosen goes to the end of the note named Tasks. The app adds the line and changes nothing else in the note. This replaces the earlier question before using a Tasks note the app had not made. With no note named Tasks, the app uses the one it remembers, or makes one.

Model: Claude Sonnet 5.6

## D-128 — One heading for every list (2026-12-23, owner request relayed by the coordinator)

Every list uses one heading component. The system's floating group row gives its material, the same line sits under every heading, nothing paints a background, and no first row of empty space leads the list.

Model: Claude Sonnet 5.6

## D-129 — Sidebar and inspector shortcuts (2026-12-23, owner approval relayed by the coordinator)

Command-\ shows or hides the sidebar, and Control-Command-S still works. Option-Command-\ shows or hides the inspector, and Option-Command-I still works. Known limit: not tried on a Latin American keyboard layout.

Model: Claude Sonnet 5.6

## D-130 — Task dates in a Mac note are chips that stay (2026-12-23, owner feedback relayed by the coordinator)

Where the app has Tasks, a readable date, reminder or repeat in a note always shows as a chip, and its Markdown never shows. Backspace removes date, reminder and repeat together. This replaces D-123's showing of the Markdown on a click or selection for those hosts.

A click on a date, reminder or repeat chip opens its choices and leaves the caret at the end of the task's title (before `#task`), not the chips selected, and so does a click between the chips, which opens nothing, and Left past them; typing next never replaces a date the person only clicked (2026-12-25, owner approval relayed by the coordinator). A click on the Completed chip still selects them. Keyboard selection, Backspace, and Return or Space on selected chips are unchanged.

Model: Claude Sonnet 5.6

## D-131 — Pinning gives a note its id line (2026-12-24, owner approval relayed by the coordinator; addendum to D-006 and D-017)

A note with no `id:` line also gets one when the person pins it, through `ensure_id(id, base_hash)`. Only that line is added, atomically. It conflicts if the file changed elsewhere, and the earlier version goes to history. It never happens on opening, listing or launch. The note's Modified date becomes the time of pinning, once.

Model: Claude Sonnet 5.6

## D-132 — Deleting a binder or book sends its notes to Recently Deleted (2026-12-24, owner choice relayed by the coordinator)

Deleting a binder or book on the Mac removes it, everything nested in it and its notes from the sidebar. The notes go to Recently Deleted and can be restored. A confirmation with the number of notes always comes first. A folder that holds anything Commonplace does not list as a note stays on disk. No core or file format change.

Model: Claude Sonnet 5.6

## D-135 — Three testing levels and lighter agent rules (2026-12-26, owner decision)

- **Why.** The owner: "right now every single change gets a test and slows down development considerably while also taking usage". D-063 asked for testing by risk, but the definition of done still required full checks, green CI on every job and a handoff update for each batch. Agents also loaded a 200 KB handoff.
- **Decision.** [Three levels](../AGENTS.md#testing). Looks, text and layout: build and look once. Normal features: one small test only where the logic is tricky. Code that saves, deletes, moves or syncs notes: a test for the exact risk and one independent review before merge. Sync sign-in, undo, pins, recovery and file format count as level 3.
- **CI.** One run when a PR is ready, on the parts it touches, and none for docs. Emulators and Release builds run for level 3 files and before a release. Pushes to `main` no longer start a run. Agents do not wait for CI or run the full checks locally.
- **Reading.** Agents start with AGENTS.md and the one-page [status](STATUS.md) and open the rest when needed. `HANDOFF.md` became `HANDOFF_LOG.md`.
- **Considered.** A heavier version (full checks before each merge) and a lighter one (no tests or CI below level 3). The owner asked for something in between.
- **Consequence.** A small visual or feature bug can reach the owner or the release run. Android's own tests need an emulator, so they skip level 1 and 2 changes unless the PR edits those tests.
- **Replaces** the testing parts of [D-036](#d-036--parallel-product-delivery-and-proportional-verification-2026-12-12-owner-approved-methodology) and [D-063](#d-063--proportionate-testing-and-parallel-batches-2026-12-18-owner-decision). D-036's product order and D-063's parallel batches stay. D-111 stays; its "green CI" now means the parts the PR touches.

Model: Claude Opus 5.6

## D-136 — 1.0 scope for Mac and Android (2026-12-26, owner decision)

- **Decision.** The owner locked both lists ("Lock it, open the PR"). They live in one place, the [1.0 scope](DEVELOPMENT_PLAN.md#10-scope) in the development plan.
- **Mac.** The D-133 list and manual note-text sync, plus sync by itself while the app is open (D-138).
- **Android.** Sections and notebooks, tasks with timed reminders, location reminders (D-137), sharing into the app, `@` mentions, rescued text, sync while open and a full Pixel check. This is the fixed Android list D-133 asked for.
- **Home, the desk, waits until after 1.0** ("Yes, after 1.0"). D-032 still makes it the main view in the long term.
- **1.1 also gets** sync while the app is closed and, on Android, images, sticky and notebook colors, and widgets.
- **Not decided.** Tags, which are on no list, and the Windows 1.0 list.
- **Replaces** the scope and slice order in D-004 and in the [Android plan](ANDROID_DEVELOPMENT_PLAN.md) where they differ. D-133's order of work and one-week Mac freeze stay.

Model: Claude Opus 5.6

## D-137 — Location reminders in Android 1.0; places stay on the phone (2026-12-26, owner decision)

- **Decision.** Android 1.0 alerts on arriving at or leaving a saved place, such as Home. The owner asked for it "for 1.0 in mobile".
- **Where a place is kept.** Its coordinates stay on the phone and never reach the library, sync or GitHub. The note holds only the place's name. The owner chose "Only on the phone" over keeping places in the synced notes.
- **Consequences.** Places have to be set up again on a new phone. Alerts need location allowed all the time and can arrive a few minutes late, so they need trying outdoors on the Pixel. [Rules §6](../rules.md#6-privacy-location-and-sharing) apply.
- **Still open, each for the owner first:** how the place name is written on a task line (a file format change) and any new dependency.
- **Replaces** "location reminders in v2" in D-011 and D-133. They still alert on Android only.

Model: Claude Opus 5.6

## D-138 — Sync by itself while the app is open (2026-12-26, owner decision)

**The behavior, and one last sync on leaving the app: [D-139](#d-139--how-automatic-sync-behaves-2026-12-26-owner-decision).**

- **Decision.** In 1.0 the Mac and Android apps sync when the app opens and shortly after the person stops typing. The owner chose "Add it while open". **Sync now** stays.
- **Order.** Built last on the Mac before the full checks, once manual sync works there. Android follows in its own turn.
- **Not in 1.0.** Sync while the app is closed. Android decides when background work runs, and a conflict could appear with nobody there.
- **Design first.** This approves the scope, not the behavior. The [sync contract](specs/SYNC_CONTRACT.md) stays as it is until the owner approves a change to it. That design has to cover saving, which is held during a sync (D-022, D-028), deletions that wait for approval, new conflicts, and the promise that nothing leaves the device before a tap on Sync now. The code is testing level 3.
- **Extends** the D-014 addendum and D-133, where sync is manual.

Model: Claude Opus 5.6

## D-139 — How automatic sync behaves (2026-12-26, owner decision)

- **Decision.** [Sync contract, section 9](specs/SYNC_CONTRACT.md#9-automatic-sync-mac-and-android-10). It applies once automatic sync is built and changes nothing for manual sync.
- **What the owner chose.** Sync 30 seconds after typing stops, on opening, on returning and when the connection returns. A small check every minute. At most one automatic sync a minute, and longer waits when the provider asks. It starts after the first **Sync now**, with a switch on each device. Large deletions still wait for approval. A "Removed by sync" list. Quiet retries. Sections and notebooks sync. Both versions are kept, never merged.
- **Wider than D-138.** The owner added one last sync when leaving the app ("Use all four"). Sync while the app is closed still waits for 1.1: the last sync gets one try, right after leaving.
- **Added in the design,** marked ◇ there and approved when the owner said yes to merging it. The main ones: after a conflict your own text stays on screen; your actions stop an automatic sync instead of being refused; the app settles two versions of `roles.json` by itself; Android's last sync uses the system's job scheduler, so no dependency is added.
- **Does not work as first planned.** Frequent syncs make the large-deletion limit rare, because it counts one sync at a time. Renaming a notebook can trigger it on the other device until PSC changes.
- **Considered.** Obsidian's automatic merging, whose own help says it can duplicate text. A full sync every 2 minutes without a check, which holds saving each time. WorkManager on Android, which is a new dependency.
- **Answers** the open question on how Android learns sections and notebooks: `roles.json` syncs.

Model: Claude Opus 5.6

## D-141 — How `@` note mentions are saved (2026-12-26, owner decision)

- **Decision.** The owner saw the safety plan and chose "By hidden ID" and "Yes, like pinning".
- **In the file.** A mention is an ordinary Markdown link to the note's id: `[Trip to Lisbon](commonplace:note/<id>)`. The words are the note's title when the mention was made.
- **On screen.** Commonplace shows the note's current title and opens the note on a click. Showing a new title never writes to a file.
- **Renaming or moving a note** rewrites no other note. Nothing refreshes the saved words later either, so another editor may show an old title.
- **A note without an id.** Its first mention adds the `id:` line with `ensure_id`, as pinning does. If the file changed in the meantime, nothing is written, no mention is added and the app says so.
- **A note that is not found,** for example deleted or not synced yet. The mention keeps its saved words with a dotted underline and offers Choose Another Note… and Turn into Plain Text. The app never removes or changes it by itself.
- **Existing `[[Name]]` links** are never changed. A click opens the note if exactly one note has that name. Typing `[[` opens the same list as `@`, and what it inserts is a mention by id.
- **Not in 1.0.** Mentions of tasks and notebooks, and the Linked From list.
- **Accepted cost.** Obsidian and other editors show the saved words, and a click there does not open the note.
- **Considered.** `[[Name]]` links, which also work in Obsidian. A rename would rewrite every note that mentions the renamed one, which is riskier with sync, and two notes with the same name could be mixed up.
- **Replaces** "link updates on rename" in [D-011](#d-011--tasks-with-timed-reminders-and-links-in-v1-location-reminders-in-v2-2026-11-28-accepted). It does not settle the format for task mentions.
- **Testing level 3** for writing the id and inserting the mention, with one independent review.

Model: Claude Opus 5.6

## D-133 — Mac 1.0 scope and order of work (2026-12-25, owner approval relayed by the coordinator)

**Extended by [D-136](#d-136--10-scope-for-mac-and-android-2026-12-26-owner-decision) and [D-138](#d-138--sync-by-itself-while-the-app-is-open-2026-12-26-owner-decision). Its line on location reminders is replaced by [D-137](#d-137--location-reminders-in-android-10-places-stay-on-the-phone-2026-12-26-owner-decision).**

- **Mac 1.0 is a fixed list.**
  - The toolbar and inspector fix.
  - Renaming the visible words "binders" to "sections" and "books" to "notebooks". Stored data, file formats, folder names and code names stay as they are.
  - Note mentions with `@`. Their safety plan goes to the owner before any of it is built.
  - Full checks and merge.
- **Then the Mac is frozen.** The owner uses it for a week. Only lost notes, crashes and work-stopping bugs are fixed.
- **Next:** Android, then Windows, each from a short fixed feature list.
- **Moved to 1.1:** task mentions, the heading crossfade and most of the app review findings.
- **Unchanged:** location reminders stay in version 2 ([D-011](#d-011--tasks-with-timed-reminders-and-links-in-v1-location-reminders-in-v2-2026-11-28-accepted)) and alert on Android only.

Model: Claude Sonnet 5.6

### D-133 addendum — Note-text sync joins Mac 1.0 (2026-12-26, owner decision relayed by the coordinator)

- **Added.** Note-text sync on the Mac through PSC, behaving as on Android and Windows under the [sync contract](specs/SYNC_CONTRACT.md): manual, Markdown notes only.
- **Order.** Toolbar work, the binder and book rename, Mac sync, note mentions (their safety plan goes to the owner first), then the full checks and merge.
- **Out until 1.1.** Syncing attachments, `library.json` (colors, icons, order, stickies), looks and pins. That needs its own approved decision.

Model: Claude Sonnet 5.6

## D-134 — One editor bridge message for the covered edges (2026-12-25, owner approval relayed by the coordinator)

- **Asked.** May the app send the writing page which parts of it the toolbar and side panels cover, as a new message between app and editor. The owner chose "Yes, add it". The option said it removes the line under the toolbar, runs the grain to the top, should make the inspector slide smooth (untried), and that scrolled text would pass sharp behind the buttons.
- **Decision.** One message, `covered` ([Editor host](specs/EDITOR_HOST.md)). On macOS 26 the app no longer insets the page by the toolbar's height. It sets `obscuredContentInsets` to 1 and back to 0 once, because WebKit otherwise insets a page under a toolbar by itself, and setting only 0 does not stop that. Hosts that do not send it behave as before.
- **Inspector slide (replaced 2026-12-29).** Of the options shown, the owner chose: the text stays still while the inspector slides, then eases to its new place (relayed by the coordinator).
- **Move together (2026-12-29, owner decision relayed by the coordinator).** After trying the above, the owner chose "Move together": the text and the column start and stop together, at the same speed. This holds for the inspector, sidebar and note list. It uses the same `covered` message.
- **Built (2026-12-28).** The web view keeps one width through a slide and the page moves its text from the widths in `covered`. An attempt on 2026-12-25 that changed the web view's width was dropped because the app still moved the text in one frame.

Model: Claude Sonnet 5.6

## D-140 — On the Mac an unsent delete stays deleted after reconnecting (2026-12-26, owner decision relayed by the coordinator)

- **Asked.** PSC at the Mac's pin keeps its sync record on disconnect, so a delete that was not synced travels after reconnecting, against [sync contract](specs/SYNC_CONTRACT.md) §4 case 7. The owner chose "Stay deleted".
- **Decision.** The Mac keeps PSC `52264d4` and that behavior. Windows and Android keep D-025 until their pin moves.
- **Consequences.** The Mac's "Disconnect without syncing" text must not say that deleted notes come back. Amends D-025 for the Mac.

## D-142 — A task without a note is its own file in a Tasks folder (2026-12-28, owner decision)

- **Asked.** Where a task with no note is saved. The owner said "Task without note, goes on tasks folder" and then chose "One small file per task" over one file per list.
- **Decision.** Each such task is one small Markdown file in a Tasks folder, kept out of the ordinary note lists. Tasks written inside a note stay in that note. This will replace the single "Tasks" note of [D-119](#d-119--undated-tasks-use-task-new-task-writes-to-a-tasks-note-2026-12-22-owner-approval-relayed-by-the-coordinator).
- **Why.** Each task has room for details, and two devices that add tasks do not edit the same file.
- **Still open.** The file's exact format, the folder's name and place, how Android and Windows treat it, and what happens to tasks already in the "Tasks" note. Nothing is built, and D-119 stays in force until those are approved.

Model: Claude Opus 5.6

## D-143 — Try a native Mac editor before going further (2026-12-28, owner decision)

- **Why now.** The owner said they did not remember choosing a web view for the editor. [D-003](#d-003--codemirror-6-editor-embedded-in-a-webview-editing-area-only-2026-11-28-accepted) was written on day one with no record of the owner being asked.
- **Decision.** The owner chose "Test native now" over finishing Mac 1.0 first. New Mac 1.0 work waits for the trial: automatic sync and the final checks. Mentions, already built, can still merge.
- **The trial.** A small separate Mac app on practice notes, using Apple's text system. It is compared with the current editor and never merged into the product.
- **Not decided.** Whether to switch. D-003 stays in force until the owner has seen both. Windows and Android would each need their own native editor or keep the web one.

Model: Claude Opus 5.6

## D-144 — Keep the shared web editor; the native trial ends (2026-12-28, owner decision)

Owner: "Keep it, finish 1.0"

- **Asked.** The owner asked for one native editor that works on every platform, then chose "Keep it, finish 1.0" after seeing the research. This ends the trial in [D-143](#d-143--try-a-native-mac-editor-before-going-further-2026-12-28-owner-decision) before it had results. This is also the first recorded owner approval of [D-003](#d-003--codemirror-6-editor-embedded-in-a-webview-editing-area-only-2026-11-28-accepted).
- **Found.** No ready-made native editor for Mac, Windows and Android that fits inside the existing apps. From project pages and web searches; none was tried.
  - [Flutter](https://docs.flutter.dev/add-to-app), [Compose](https://kotlinlang.org/docs/multiplatform/supported-platforms.html) and Qt draw their own text, so they are not the system's editor either. Flutter's page on adding it to an existing app does not mention Windows.
  - [Parley](https://github.com/linebender/parley) (Rust) lays out text; the editor would be ours to build.
  - [Element](https://github.com/element-hq/matrix-rich-text-editor) shares a Rust core under a separate text view on each platform. It covers Android, iOS and web, and is AGPL-3.0.
  - [Obsidian](https://docs.obsidian.md/Plugins/Editor/Editor+extensions) and the Mac-only [MarkEdit](https://github.com/MarkEdit-app/MarkEdit/wiki/Why-MarkEdit) use CodeMirror 6. [Bear 2](https://blog.bear.app/2023/08/behind-the-scenes-of-the-journey-to-bear-2/), which rebuilt its own editor, took just over three years.
- **Consequences.** Mac 1.0 work goes on with automatic sync and the final checks. The Mac's rough edges are fixed in the current editor. Look at this again only if real use shows a problem that cannot be fixed there.

Model: Claude Opus 5.6

## D-145 — Keep each note's last edited date through sync (2026-12-28, owner decision)

- **Why.** After the first real sync on the Mac, the owner saw that received notes had lost their edit date. Sync sends only the text, so each one showed the time it arrived, and sorting by last edited would be wrong on every new device.
- **Asked.** A separate dates file, an "edited" line inside each note, or leaving it for after 1.0. The owner asked which is better long term, then chose: "yes, add the dates file to Mac 1.0".
- **Decision.** One small file per device in `.commonplace/dates/`, tied to a note's exact bytes. Rules: [sync contract 9.12](specs/SYNC_CONTRACT.md#912-last-edited-dates).
- **Not chosen.** A line inside each note travels with it and other apps can read it. But it changes the note on every edit, makes two devices disagree after the same edit, and gives older notes no date until they are edited again.
- **Consequences.** PSC gets one more allowed folder. Android and Windows need the same rule before edits made there carry their date. Other Markdown apps do not see it.

Model: Claude Opus 5.6

## D-146 — Tasks redesign for 1.1 (2026-12-28, owner decision)

The owner designed this in a session with Claude Duet and pasted the result, to be recorded and not built. The screens, keys and open questions are in [DESIGN_DIRECTION](DESIGN_DIRECTION.md#tasks-redesign-for-11).

- **When.** Version 1.1 on the Mac; Mac 1.0 does not change. Android 1.0 uses the new screens from the start.
- **Tasks page.** It fills the window with no note beside it. Its views are Today, Upcoming, All and Completed. All is grouped by note, with tasks that have no note first. Grouping by date stays in View Options.
- **Open task.** It opens in place in the list, with name, notes, date, reminder, repeat and a link to its note.
- **Notes on a task.** In a note, they are the lines indented under the task, editable there or on the Tasks page. A task without a note keeps them in its own file ([D-142](#d-142--a-task-without-a-note-is-its-own-file-in-a-tasks-folder-2026-12-28-owner-decision)).
- **Adding while writing.** After Task in the "/" menu, Date, Reminder and Repeat buttons sit beside the name. What is set stays as a pill, and unused buttons go when the person leaves the line.
- **New Task shortcut.** In a note it opens a small box with a name and the same three buttons. The task is saved without a note, and writing goes on.
- **Repeating tasks.** Completing one fills the circle and shows the next date with Undo, then the task moves. Skip is in its menu. Changing the date still asks Only This One or All Future (D-125).
- **Inside a note.** Tasks have a circle and checklists keep a square. `#task` stays in the file and the app never shows it. Other apps still do.
- **Move To…** takes a task from a note to the Tasks folder or back, with its notes and dates.
- **The old "Tasks" note.** The app offers once to turn each task into its own file. Other text in the note stays.
- **Android.** The same four views, with tasks opening in place. A + button opens the small box, and menus replace shortcuts.
- **Tasks folder.** It reaches the Mac and Android together in 1.1. Until then a new task without a note still goes to the "Tasks" note (D-127).
- **Changes when built:** D-119, D-121, D-123, D-124 and D-127. They stay in force until then.
- **Needs the owner's approval before any code:** the task file's format, any sync change and the "Tasks" note change. This is testing level 3.

Model: Claude Opus 5.6

## D-147 — The synced folder is called Commonplace (2026-12-29, owner decision)

Owner: "Yes agree"

- **Asked.** Should the folder be named `Commonplace`, with a capital C? The apps used `commonplace`, while PSC's design says `Commonplace`.
- **Decision.** All three apps now use `Commonplace`. PSC's own records stay beside it in `PSC`.
- **Why.** People see this folder in their own storage, so it matches the app's name. PSC refuses a changed name once a repository is set up, so it had to be settled before real notes.
- **Consequences.** A repository set up under the old name is refused until its folder is renamed too. Nothing changes on the device or in the repository before that. The steps are in the [sync contract](specs/SYNC_CONTRACT.md#renaming-the-folder-in-an-existing-repository). A new repository is not a way out: PSC does not let a device that has synced once move to another one.
- **The full layout.** Notes sit in their section and notebook folders. `.commonplace` holds sections, notebooks and edit dates. Pictures go in `attachments` when they start to sync in 1.1.

Model: Claude Opus 5.6

## D-148 — What the synced Commonplace folder holds (2026-12-29, owner decision)

- **Asked.** What should follow the owner to their other devices besides notes, sections, notebooks and edit dates, and where should tasks without a note go.
- Owner: "Everything, in 1.1 (Recommended)"
- Owner: "A visible Tasks folder (Recommended)"
- **1.0.** Notes, with sections, notebooks and edit dates. A note with a picture arrives without it.
- **1.1.** Pictures, colors, icons, notebook order, stickies, each note's look and pins also sync. If two devices change different things, both changes are kept.
- **Tasks.** In 1.1, each task without a note is a Markdown file in a visible `Tasks` folder, beside the sections. Commonplace shows those files only on the Tasks page. The app must handle a section already called Tasks without mixing them. This settles the folder's name and place, left open in [D-142](#d-142--a-task-without-a-note-is-its-own-file-in-a-tasks-folder-2026-12-28-owner-decision).
- **Still open.** The task file's format, and what happens to the old "Tasks" note.

| In `Commonplace/` | Holds | Syncs from |
|---|---|---|
| Section and notebook folders | Notes | 1.0 |
| `.commonplace/roles.json`, `.commonplace/dates/` | Sections, notebooks and edit dates | 1.0 |
| `attachments/` | Pictures | 1.1 |
| `.commonplace/`, the app's other library files | Colors, icons, order, stickies, looks, pins | 1.1 |
| `Tasks/` | Tasks without a note | 1.1 |

Model: Claude Opus 5.6
