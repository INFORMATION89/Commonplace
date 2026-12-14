# Commonplace — Decision Log

Each entry: date, decision, why, alternatives, consequences, status. Changing an accepted decision needs a new entry approved by the owner.

**Numbering rule:** before using a number, check `main` and every open PR for the highest D-number in use, and take the next free one. (Several branches ran in parallel and collided at D-037..D-041; AL-5 now uses D-045..D-049, Codex's W1 uses D-037..D-044, E1 search uses D-050.)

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
- **Decision:** See DEVELOPMENT_PLAN.md §9 and AI_USAGE_POLICY.md §8.1.
- **Why:** The owner is on a limited plan, so this maximizes progress per session.

## D-010 — Organization: Books → Sections → Pages, plus Loose notes (2026-11-28, Accepted)
- **Decision:** Top-level folders are books. Folders inside books are sections, and nesting is allowed. Notes are pages. Top-level notes are loose notes for quick capture. Moodboards arrive in v2 as a canvas page type.
- **Why:** The notebook-shelf model is easy to understand. It maps 1:1 to files on disk, so the library stays portable. Links and tags cover cross-references.
- **Alternatives:** A plain folder tree, which feels generic. Tags or collections only, which get messy and don't match the disk layout.

## D-011 — Tasks with timed reminders and links in v1; location reminders in v2 (2026-11-28, Accepted)
- **Decision:**
  - Tasks are Markdown checkboxes in any page or loose note. Timed reminders are stored in the text (`⏰ date time`) or in frontmatter (`remind:`). The native app schedules them as system notifications.
  - Wiki-links work between pages, sections and books, with autocomplete, backlinks and link updates on rename.
- **Why:** Tasks keep their context and quick capture still works. Everything stays plain Markdown, compatible with Obsidian conventions.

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

## D-031 — Writing direction (2026-12-08, Owner-confirmed design direction; implementation not authorized)
- **Decision:** Live Preview default with minimal syntax and Markdown source as the only two editable views. Contextual toolbar and slash commands. Curated adjustable typography; prefer semantic-role fonts (A) and section overrides (B). Optional focus mode. No separate reading mode; arbitrary inline font selection is not selected.
- **Why:** Comfortable everyday writing with more typographic freedom than fixed page styles while preserving plain Markdown.
- **Open:** Font catalog, controls, section anchors, inheritance, metadata, sync and export appearance; writing milestones are not approved. See [writing research](WRITING_EXPERIENCE_RESEARCH.md). D-003 and current storage/sync contracts remain intact.

## D-032 — Desktop spatial and list direction (2026-12-07–08, Owner-confirmed design direction; implementation not authorized)
- **Decision:** Personal-desk Home canvas, structured Binder bookshelf, contained Notebook canvas, contextual sticky notes including page overlays, connected global/scoped List with optional split editor and Show on canvas. Layout and filing are separate. List defaults: last-edited grouping, title/preview/path and collapsible sidebar. Quick view switching and configurable defaults are goals. Visual export is a future requirement; Craft-inspired personalization and Wada palettes are desired. Motion-UI is a design reference, not a runtime dependency requirement.
- **Why:** Spatial organization and conventional retrieval should coexist on the same library.
- **Open:** Binder/notebook mapping to D-010, sticky identity, anchors, view modes, layout persistence/sync, exact controls, export formats and palettes. See [desktop research](DESKTOP_DESIGN_RESEARCH.md). No format, dependency, storage migration or milestone change authorized; D-010 and D-011 remain in force.

## D-033 — Consolidated development batches (2026-12-07–08, Owner-confirmed working method)
- **Decision:** Opus coordinates architecture/acceptance and reviews; Sonnet implements related work independently in substantial batches. Reuse existing sessions or request one, no subagents, no unnecessary back-and-forth, batch CI and diagnose failures before rerunning. Opus avoids routine coding. Preserve independent data-safety review, owner testing, approval for material decisions and merge/release gates.
- **Why:** The owner confirmed this method worked well in the AL-3 batch; reduces context transfers and unnecessary CI without sacrificing quality.
- **Consequences:** Supersedes one-task-per-session/fresh-context instructions and Opus-only-by-exception wording in D-009. No change to product scope, security, coverage or licensing rules.

## D-034 — Actual-model attribution (2026-12-09, Owner requirement)
- **Decision:** Every agent must sign its own contributions with its actual model identity, including its version where known. See [rules §14](../rules.md#14-git-and-delivery) for the canonical format and scope. Do not use generic client or provider branding as a substitute, guess versions or rewrite historical attribution.
- **Why:** Make authorship and independent review traceable across implementation, research, documentation and coordination.
- **Consequences:** Applies prospectively to all agents, including model-generated commit messages, PRs, reviews, substantive comments and reports. No application behavior or Git history changes.

## D-036 — Parallel product delivery and proportional verification (2026-12-12, Owner-approved methodology)
- **Decision:** Retain AL-1–AL-5 as the reliability/private-beta track. Proceed independently with approved product slices, starting with W1 and a minimal visual system that evolves with the application. Develop complete user workflows rather than entire technical layers. Preserve the existing W1 proposal and D-035 on its branch; W1 screen approval is separate. Sonnet and Codex own non-overlapping batches; Opus coordinates and reviews.
- **Verification:** Match new checks to change risk. Preserve existing safety coverage, independent high-risk reviews, required CI, physical acceptance, synthetic-data restrictions, and owner merge/release approvals. Infrastructure work requires a demonstrated product need or risk. Design feedback should be early and practical.
- **Scope:** Roadmap order is approved; later specific designs, contracts, new dependencies, provider changes and releases are not. No application or PSC implementation changes in this documentation update.
- **Why:** Owner-approved development audit, 2026-12-12. Keep user-visible progress moving while reliability work finishes.

Model: GPT-6.2

## D-045 — Windows app moves to .NET 10 (2026-12-13, Owner-authorized AL-5 batch)
- **Decision:** Target `net10.0-windows10.0.19041.0`, SDK 10.0.100 with feature-band roll-forward; CI installs it from `global.json`.
- **Why:** .NET 8 left Microsoft support on 2026-11-10. Packages were checked on NuGet and flow forward; WindowsAppSDK 2.7.0 compatibility is unconfirmed until CI.
- **Consequences:** Compiled only by CI (no SDK in the agent container). Windows smoke test is pending hardware.

## D-046 — Joining an empty shared copy (2026-12-13)
- **Decision:** Both apps show "There is nothing to join yet. Set up your first device first…" when joining finds no shared notes, instead of a storage error. Setting up new is unaffected.
- **Consequences:** The live GitHub error type is unverified, so two error kinds map to the message; nothing is written.

## D-047 — Android interrupted-sync test (2026-12-13)
- **Decision:** Android tests a stop mid-sync plus a restart over the same folders. An instrumented test cannot kill its own process, so this is an equivalent, not a real kill; the real kill stays a Pixel step.

## D-048 — Accessibility outside the editor (2026-12-13)
- **Decision:** Android: per-note descriptions on row buttons, headings, a polite live region for sync progress, 48dp minimum targets, Compose semantics tests. Windows: explicit automation names on dialog fields and choices; existing tokens and theme resources only. Editor screens untouched (W1 belongs to Codex, D-035).
- **Consequences:** TalkBack, Narrator, keyboard-only and high-contrast checks are pending device.

## D-049 — PSC sync-safety fixes live in PSC PR #94 (2026-12-13)
- **Decision:** Reconnecting keeps the base record, network failures are `ProviderError`, idle syncs write no status record, stopping and revoked sign-in are tested. Certificate validation: recommendation only (reqwest 0.13 after a spike); no dependency added without the owner's approval.
- **Consequences:** Commonplace stays pinned to 1107ca2 until PR #94 is merged.

