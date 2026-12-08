# Commonplace — Development Plan

**Status:** Owner-approved delivery revision, 2026-12-07: Windows + Android private sync alpha first. The existing broader MVP plan below is retained as post-alpha design context; follow the alpha milestone before §10's historical sequence. D-014 supersedes conflicting platform, provider and sync timing.
**Date:** 2026-11-28 (revised the same day: organization model, reminders, links, PSC timing)
**Decision log:** [DECISIONS.md](DECISIONS.md) · **Agent rules:** [AGENTS.md](../AGENTS.md) · **Current state:** [HANDOFF.md](HANDOFF.md)

This document is the single plan from first commit to MVP release. Coding agents follow it task by task (§10). Any change to a decision here must first be recorded in the decision log and approved by the owner.

---

## First milestone — private Commonplace sync alpha (active plan)

The first real product slice is a Windows PC and Android phone sharing Markdown notes through PSC. Do not wait for the complete editor, organization system or PSC 1.0. Use this as the foundation of Commonplace, not a disposable parallel app.

**Scope:** native note list and editor, new/open/edit/rename/delete, durable local autosave, opt-in GitHub connection to a private test repo, manual sync, visible last result and actionable errors, conflict copies with keep-both/choose-version/decide-later options, safe disconnect. Plain Markdown editing is sufficient for alpha; the approved CodeMirror editing-area architecture remains the direction for the richer editor. No advanced formatting, canvas, images UI, search, tags, reminders, AI, sharing or custom motion system in this first slice. Standard platform controls and accessibility basics.

**Order and acceptance:**

| Step | Deliverable | Done when |
|---|---|---|
| AL-1 | Pin and validate required libraries; coordinate PSC Windows binding with PSC #85/#86; agree minimal file/save/host contract using existing PSC API | C# and Kotlin packages build from a recorded revision; no new speculative framework or duplicated sync engine |
| AL-2 | Windows native shell and reusable Rust note storage | Create, edit, rename and safely delete disposable notes; reopen offline with exact bytes; atomic save and stale-write protection tested |
| AL-3 | Android native shell using same note semantics | Same local workflow on a real phone; local data remains accessible without network |
| AL-4 | PSC opt-in GitHub sync on Windows + Android, pinned private alpha | PC note appears on phone, phone edit appears on PC; both offline edits preserved; safe deletion, recovery after interruption, no redundant content transfers after convergence, disconnect leaves local notes intact |
| AL-5 | Private beta feedback and regression fixes | Record source revisions, OS/device, expected/observed outcomes, limitations; independently review data safety; use only synthetic data until cleared |

**Progress (2026-12-08):** AL-2 done and merged (PR #10). AL-1 and AL-3 closed, with acceptance met: AL-3 (AL-3.1) merged as `135e8e4` (PR #11), final CI run `48011223786` all 5 checks green. CI root causes fixed on the way: the runner's cmdline-tools 12.x wrote `target=android-0` for the API 37 emulator; API 26 names its backup transport differently; the backup check misread a one-file `grep` count as a leak. AL-4 is in progress and follows [specs/SYNC_CONTRACT.md](specs/SYNC_CONTRACT.md).

**CI rules (owner, from AL-4 on):**
- Keep actions on maintained versions, pinned to a full commit SHA with the version tag in a comment.
- Read the job logs and label a failure as infrastructure or application before any rerun. Never rerun just to get green, and never retry a real test failure.
- No extra CI runs just for maintenance.

PSC runs independently in its own repository. Commonplace owns Markdown and local saving; PSC owns sync, provider authentication and recovery. Use platform-secure credential storage, no credentials or note contents in logs. Windows binding feasibility is a real dependency, not a confirmed capability. Reuse A2 evidence; verify actual SDK on Windows, rather than building a second engine. No paid infrastructure or public distribution implied. Keep the old tasks as later feature references; do not execute the old Mac-first sequence or repeat research already completed. Track work in a focused PR and issue, with owner-approved merges and release gates.

## 0. Broader product direction (post-alpha; historical baseline)

- **What we build first (v1):** a Mac app, then the same app on Windows.
  - Organized as **Books → Sections → Pages**, plus **Loose notes** for quick sticky-note-style thoughts.
  - Markdown editing with live formatting, inline images, and links between pages, sections and books.
  - Tasks with **timed reminders**, tags, search and a list view.
- **How it's built:**
  - The **core** (saving files, search, tags, note IDs) is written once in Rust and shared by every app.
  - The **editor** (the typing area) is written once with CodeMirror, the same editor technology Obsidian uses, and embedded in each app.
  - Everything else (windows, menus, sidebar, settings) is **native**: SwiftUI on Mac, WinUI 3 on Windows.
- **Where your notes live:** ordinary `.md` files and images in a folder you choose. If you put that folder in iCloud Drive, OneDrive or Dropbox, your Mac and Windows PC already share the notes and images. The app detects and protects against conflicting edits. Real sync comes in v2.
- **PSC (your shared sync system):** work on it starts during v1, in its own repository, with Commonplace as its first app. In **v2**, Commonplace signs in to Google Drive through PSC and syncs into a `Commonplace` folder there. GitHub comes after.
- **v2 also brings:** the canvas and moodboards, the Android app, location reminders, and research into link saving (how Craft does it).
- **After v2:** sharing, AI features, iOS.
- **Your role:** you approve big decisions, test each milestone with the plain-language checklists, and supply real art (app icon, any illustrations).
- **AI's role:** Sonnet sessions do the coding, one numbered task at a time. Opus is used only for the rare cases listed in §9.

---

## 1. Scope

### 1.1 v1 / MVP (released as 0.1.0 — Mac, then Windows)

| Area | Included |
|---|---|
| Library | Choose or create a library folder (called the "vault" in technical docs). Open an existing Markdown folder (Obsidian-compatible). Watch for changes made outside the app. |
| Organization | **Books** (top-level folders) → **Sections** (folders inside a book, may be nested) → **Pages** (Markdown notes). **Loose notes**: pages that belong to no book, for quick capture. Book and section order, plus optional book color/icon, are kept in workspace metadata. See §3.1. |
| Pages | Create, rename, move between books and sections, archive (hidden from normal views, kept in place), delete (to system Trash). Autosave. |
| Links | `[[Page]]`, `[[Book/Section]]` and `[[Book]]` links with autocomplete while typing; click to open. A **backlinks** panel shows what links to the current page. Renaming a page or section updates links pointing to it, with a confirmation showing how many pages change. |
| Tasks & reminders | Tasks are Markdown checkboxes in any page or loose note. Any task, or a whole page, can have a **timed reminder** (date and time, optional simple repeat: daily, weekly, monthly, yearly), delivered as a native notification. A **Tasks & Reminders** view gathers open tasks and upcoming reminders from every page. Location reminders come in v2. |
| Editor | Live preview: headings, bold, italic, strikethrough, inline code, code blocks, links, wiki-links, bullet/numbered lists, task checkboxes (clickable), reminder chips (click to edit with a native date/time picker), quotes, horizontal rules, inline images. Moving into formatted text shows its Markdown. Floating formatting toolbar on text selection. Standard shortcuts, undo/redo, spellcheck. GFM tables are kept exactly and shown as styled source; full table rendering comes after the MVP. |
| Images | Paste, drag in, or insert an image. It's copied into the vault's `attachments/` folder and inserted as a standard Markdown image link, shown inline. |
| Tags | `#tag` in text and `tags:` in frontmatter, both recognized. Nested tags (`#travel/japan`). Tag autocomplete. Tag list in the sidebar. |
| List view | All pages, or pages in a book, section, tag or Loose notes. Sort by modified, created or title. Group by date (Today, This week, …). Filter by tag. |
| Search | Full-text search over titles, content and tags, offline. Command palette (⌘K / Ctrl+K) for search and commands. Find in note (⌘F / Ctrl+F). |
| Pinned notes | Pin notes to the top of the sidebar. |
| Origin | Records which device created a note (user-editable device name). |
| Safety | Atomic saves; conflict detection; conflict copies, never silent overwrite; local version history (recent versions kept outside the vault); deletes go to the system Trash. |
| Settings | Vault location, device name, editor text size, attachments folder name. Light/dark follow the system. |
| Platform basics | Native menus and shortcuts, multiple windows, VoiceOver/Narrator basics, reduced motion, dark mode. |

### 1.2 Explicitly not in v1

The canvas and moodboards, the Android app, built-in sync (PSC), location reminders, link saving and bookmarks, sharing, AI features, shopping lists, iOS, Linux, automatic updates, payments, publishing, and table rendering.

### 1.3 Later versions (direction, not yet specified in detail)

- **v2:**
  - Sync through **PSC**: sign in to Google Drive, everything stored in a `Commonplace` folder there. GitHub as the second provider.
  - Desktop canvas (pan/zoom, cards, groups, stacks) on Mac and Windows, and **moodboards** as a canvas page type. Candidate file format: the open JSON Canvas format, to be verified.
  - **Android app** (Compose + Material 3 + Motion UI) with a list-first layout.
  - **Location reminders**.
  - **Link saving:** research how Craft saves and previews links, and design Commonplace's version.
  - Auto-updates for testers.
- **v3:** small-group sharing, optional AI actions (read-only first), iOS app, shopping lists.
- **PSC track (runs in parallel with v1, in the PSC repository):** see §10, phase P.
- Each version gets its own detailed plan section, written and approved before its coding starts, in the same format as this one.

---

## 2. Architecture

```
┌──────────────── Native app (per platform) ────────────────┐
│  SwiftUI (macOS)  ·  WinUI 3 (Windows)  ·  Compose (v2)   │
│  windows, sidebar, list, palette, settings, menus         │
│        │                               │                  │
│        │ generated bindings (UniFFI)   │ message bridge   │
│        ▼                               ▼                  │
│  ┌──────────────┐               ┌─────────────────────┐   │
│  │  Rust core   │◀── file I/O ──│ Editor (CodeMirror) │   │
│  │ (shared lib) │   via native  │ in a WebView, only  │   │
│  └──────────────┘               │ inside the editor   │   │
│        │                        └─────────────────────┘   │
└────────┼──────────────────────────────────────────────────┘
         ▼
   Vault folder (.md + attachments/)   App data dir (index, history)
```

### 2.1 Components and responsibilities

| Component | Language / framework | Owns | Must not |
|---|---|---|---|
| `core/` | Rust (stable), UniFFI bindings | Vault scanning, reading and writing notes and attachments, books and sections, frontmatter, IDs, tag/link/task/reminder extraction, link updates on rename, search index, conflict detection, version history, file watching, workspace metadata, a `SyncPort` interface (no-op in v1; PSC plugs in here in v2) | Know about any UI; make network calls in v1; schedule notifications (the native app does that) |
| `editor/` | TypeScript + CodeMirror 6, bundled with Vite | Text editing, live preview, formatting toolbar, tag autocomplete UI, bridge messages | Touch the file system; make network calls; load remote resources |
| `apps/macos/` | Swift + SwiftUI (AppKit only where SwiftUI lacks a capability), WKWebView for the editor | App shell, navigation, list, sidebar, palette, settings, menus, accessibility, bridging core ↔ editor, scheduling reminder notifications (UserNotifications) | Contain business logic that belongs in core |
| `apps/windows/` | C# + WinUI 3 (Windows App SDK), WebView2 for the editor | Same as macOS, for Windows; reminders use Windows scheduled app notifications (exact API checked in task 5.3) | Same |
| `apps/android/` | Kotlin + Jetpack Compose + Material 3 + Motion UI | **v2** | — |

### 2.2 Key technical decisions

Each entry is recorded in [DECISIONS.md](DECISIONS.md) with its reasoning.

1. **Shared Rust core with UniFFI.** UniFFI generates the Swift and Kotlin bindings; C# uses the community generator `uniffi-bindgen-cs`. Fallback if the C# generator proves unreliable: a thin hand-written C API in `core/ffi-c` called through C# P/Invoke. Decide only if task 5.1 fails.
2. **Editor = CodeMirror 6 in a WebView, editing area only.** This is a documented, narrow exception to the "no web views" rule. CodeMirror edits the raw Markdown text and draws formatting on top of it, so the file is never rewritten behind the user's back. This also satisfies the round-trip rule.
3. **Plain files are the truth; the index is disposable.** The SQLite index lives in the app's local data folder, not in the vault, so cloud folders never sync or conflict on it. Deleting the index loses nothing; it is rebuilt.
4. **Folder-based cross-device use in the MVP.** The vault can sit inside any cloud-synced folder. The core must handle files changing underneath it, files that exist only in the cloud, and conflict copies made by those services.
5. **Filename is the note title** (Obsidian convention, fully portable). Renaming a note renames its file.
6. **Stable IDs in frontmatter** (`id:` using UUIDv7) for notes created by Commonplace. Existing notes get an ID only when the user edits them in Commonplace. The app never rewrites files just because it opened them.
7. **No servers and no network access in the MVP.** No telemetry and no accounts. The WebView has a strict content security policy and a local-only content source.
8. **Text-based project files so AI can edit them safely.** The Mac project is generated from `project.yml` with XcodeGen, because AI must never hand-edit `.pbxproj`. The Windows project uses SDK-style `.csproj` files.
9. **Monorepo.** All components live in this repository and are versioned together. PSC is the exception: it's a separate repository and is consumed as a pinned dependency from v2.
10. **Organization maps 1:1 to folders.** Books and sections are real folders, so the library stays portable. The app adds only ordering, colors and icons, stored in workspace metadata.
11. **Reminders are stored in the Markdown text and scheduled by the native app.**
    - The core extracts reminders into the index.
    - The native app schedules the nearest upcoming reminders with the operating system. How many is set in one config place, because systems limit pending notifications.
    - The app reschedules on launch and whenever reminders change.
    - Reminders fire even when the app is closed.
    - If the library is in a cloud folder open on two computers, both computers notify. That's acceptable in v1; v2 sync can add de-duplication.

### 2.3 Repository layout

```
/AGENTS.md, /CLAUDE.md        agent rules (read first)
/core/                        Rust workspace
   crates/commonplace-core/   domain + storage + index
   crates/commonplace-ffi/    UniFFI interface (thin)
/editor/                      CodeMirror package → dist/ bundled into apps
/apps/macos/                  XcodeGen project.yml + Swift sources
/apps/windows/                WinUI 3 solution
/fixtures/vaults/             test vaults (edge-case Markdown, Obsidian samples, conflicts)
/docs/                        plan, decisions, specs, tasks, handoff, testing checklists
/.github/workflows/           CI
```

### 2.4 Data flow for the main operations

- **Open note:** the native app calls `core.read_note(id)` and gets the text plus a content hash. The native app sends the text to the editor (`load`).
- **Edit and save:** the editor sends a `changed` message (debounced, about 500 ms of idle time, value set in one config file). The native app calls `core.save_note(id, text, base_hash)`. The core compares `base_hash` with the file on disk:
  - **Match:** the core writes atomically (temporary file, flush, rename), stores a history snapshot, updates the index, and returns the new hash.
  - **Mismatch** (changed elsewhere): the core writes the user's version as a conflict copy, never over the other version, and returns `Conflict`. The app shows a banner offering to compare or keep both.
- **Paste image:** the editor sends the image bytes and MIME type to the native app. The native app calls `core.add_attachment(note_id, bytes, ext)` and gets back a relative path. The editor inserts `![](attachments/…)`.
- **Show image:** the editor requests `cp-asset://vault/attachments/x.png`. The native app serves the file through a custom URL handler (WKURLSchemeHandler on Mac, WebView2 virtual host on Windows). Only files inside the vault can be served.
- **External change:** the file watcher tells the core, which updates the index and emits an event. If the changed note is open:
  - **No unsaved edits:** the editor reloads it.
  - **Unsaved edits:** the conflict flow above runs.

---

## 3. File format specification (MVP)

### 3.1 Vault layout

```
MyLibrary/
  Groceries idea.md                 ← loose note (no book)
  Travel/                           ← book
    Japan/                          ← section
      Kyoto plan.md                 ← page
    Packing list.md                 ← page directly in a book
  Recipes/                          ← book
  attachments/2026-11-28-143012-a1b2.png
  .commonplace/
    workspace.json     pinned pages, book/section order, colors/icons, saved views (portable, small, sync-safe)
    devices.json       device labels (id → human name)
```

- **Mapping:**
  - Top-level folders are **books**. Folders inside books are **sections**, and nesting is allowed.
  - `.md` files are **pages**. `.md` files at the top level are **loose notes**.
  - Reserved top-level names (`attachments/` and hidden folders) are never shown as books.
- **Archive:** archiving a page sets `archived: true` in its frontmatter, so it keeps its place in its book. Archived pages are hidden from normal views and shown in an Archive view.
- `attachments/`: the folder name is configurable per vault and stored in `workspace.json`.
- Attachment filenames follow the pattern `YYYY-MM-DD-HHMMSS-<4 random hex>.<ext>`, which keeps them unique across devices without a central counter.
- Hidden folders such as `.obsidian/`, `.git/` and `.trash/` are ignored. Commonplace never touches them.

### 3.2 Markdown dialect

- Baseline is **CommonMark + GFM**: tables, task lists, strikethrough and autolinks.
- Supported extensions:
  - YAML frontmatter.
  - `#tags`: letters, digits, `_`, `-`, `/`. They must start with a non-digit and don't count inside code.
  - **Wiki-links:** `[[Page]]`, `[[Page|shown text]]`, `[[Book/Section/Page]]` (path form when names are ambiguous), `[[Book]]` and `[[Book/Section]]` (links to a book or section). Obsidian-compatible. Resolution: an exact path first, then a unique page name, otherwise the link is shown as ambiguous.
  - **Reminders on tasks:** `- [ ] Call mom ⏰ 2026-12-01 09:00`, with an optional repeat: `🔁 every week`. This follows the Obsidian Tasks and Reminder plugin conventions; task 0.2 verifies the exact syntax so files stay compatible. Times are local wall-clock time; the device's time zone applies.
  - **Page reminder:** frontmatter `remind: 2026-12-01T09:00`.
- **Anything unknown is kept byte-for-byte.** The core never re-serializes Markdown. It edits only frontmatter keys it owns, using minimal text edits that leave every other key, comment and its order untouched.
- Line endings and encoding: files are read as UTF-8 (a BOM is accepted and kept) and the existing line-ending style is kept. New files use LF.

### 3.3 Frontmatter keys owned by Commonplace

```yaml
---
id: 0193a1b2-...        # UUIDv7, stable across rename/move
created: 2026-11-28T14:30:12-06:00   # ISO 8601 with offset
created_on: dev_7f3c... # device id; human label resolved via .commonplace/devices.json
tags: [recipes, travel/japan]
archived: true          # only when archived
remind: 2026-12-01T09:00 # only when a page-level reminder is set
---
```

- No `modified` key: the file's own modification time is used, which avoids sync churn.
- Other keys are preserved and never removed.
- Recognized from other apps: `tags` (list or string) and `aliases`.

### 3.4 Workspace metadata

- `workspace.json` has a `schema_version` field and a key `pinned` listing note IDs.
- Unknown fields are preserved. Writes are atomic.
- Conflict rule: entries from both versions are merged, never last-write-wins.

### 3.5 Local app data (outside the vault, rebuildable or private)

- `index.sqlite`: notes, tags, links and a full-text (FTS5) table. A schema version change triggers a full rebuild.
- `history/<note-id>/…`: recent versions of each note. Default limits are 50 versions or 30 days, defined in one config place.

---

## 4. Core API (initial contract, refined in task 1.1)

Main types: `Vault`, `NoteMeta { id, path, title, created, modified, tags, pinned }`, `NoteContent { text, hash }`, `SaveResult { Saved(hash) | Conflict(copy_path) }`, `SearchHit { id, title, snippet }`, and `VaultEvent { Added | Changed | Removed | Renamed | ConflictDetected }`.

| Function group | Functions |
|---|---|
| Vault | `open_vault(path)`, `close`, `rebuild_index`, `subscribe(events)` |
| Books and sections | `list_books`, `create_book`, `create_section`, `rename_container` (updates links), `move_container`, `reorder`, `set_book_style(color, icon)` |
| Notes | `list_notes(query: ListQuery)`, `read_note`, `create_note(container or loose, title)`, `save_note(id, text, base_hash)`, `rename_note` (with link-update preview), `move_note`, `archive_note`, `trash_note` |
| Links | `resolve_link(text)`, `suggest_links(prefix)`, `backlinks(id)` |
| Tasks and reminders | `list_tasks(filter)`, `upcoming_reminders(window, limit)`, `set_reminder(note_id, task_line, datetime, repeat)`, `complete_task` (each is a minimal text edit) |
| Attachments | `add_attachment(note_id, bytes, ext)` |
| Tags | `list_tags`, `suggest_tags(prefix)` |
| Search | `search(text, limit)` |
| Workspace | `pin` / `unpin`, `device_name` / `set_device_name` |
| History | `history(note_id)`, `restore(note_id, version)` |

**Errors are typed** (for example `NotFound`, `Conflict`, `Io`, `InvalidName`, `CloudPlaceholder`) and never crash the app.

## 5. Editor bridge contract (initial, refined in task 2.1)

All messages are JSON with `type` and a schema version. The bridge is defined once in `editor/src/bridge/types.ts`; the Swift and C# mirror types are checked by contract tests.

| Direction | Messages |
|---|---|
| Native → editor | `load {text, noteId, readOnly}`, `theme {colors, font, size}`, `focus`, `command {name}` (bold, heading, …), `tagSuggestions {items}`, `linkSuggestions {items}`, `linkResolved {target, state}`, `attachmentInserted {path}`, `reminderSet {line, datetime, repeat}` |
| Editor → native | `ready`, `changed {text, version}`, `requestTagSuggestions {prefix}`, `requestLinkSuggestions {prefix}`, `pasteImage {base64, mime}`, `openLink {href}` (web links open in the browser; wiki-links open in the app), `editReminder {line}` (native shows the date/time picker), `selectionFormatState {…}` |

The editor never receives file paths outside the vault and never makes network requests.

---

## 6. Design guidelines

- **Follow each platform's design guidelines:** Apple Human Interface Guidelines on macOS; Fluent 2 and Windows design guidelines on Windows; Material 3 on Android in v2.
- **Standard values only:**
  - Use system spacing, fonts (SF Pro / Segoe UI Variable), colors, accent color and control sizes.
  - Never invent pixel values when a system value exists.
  - App-specific values (the editor content width, for example) are defined once as design tokens:
    - Swift: `DesignTokens.swift`
    - C#: `DesignTokens.xaml`
    - Editor: CSS custom properties fed by the native `theme` message, so the editor always matches the app.
- **Standard components first:**
  - Mac: `NavigationSplitView`, `List`, `Table`, `.searchable`, `Settings` scene, `commands`.
  - Windows: `NavigationView`, `ListView`, `AutoSuggestBox`, `ContentDialog`, Mica.
- **Icons:**
  - Use system icon sets: SF Symbols on Apple only; Segoe Fluent Icons / Fluent UI System Icons on Windows; Material Symbols on Android.
  - AI may propose icon choices, draw simple glyphs when no system icon fits, and make mockups.
  - **AI does not generate art.** The app icon and any illustrations are real art from the owner.
- **Motion:** use system animations, respect reduced-motion, keep motion subtle. The neo-skeuomorphic tactile direction is a v2 design pass, alongside the canvas.
- **Accessibility:** every control has a label, full keyboard navigation, VoiceOver/Narrator tested on the main flows, minimum contrast from system colors.
- **Mockups:** before each UI phase, the agent produces a short screen list and low-fidelity mockups for owner approval (tasks 3.0 and 5.0).

---

## 7. Quality and guardrails

| Guardrail | How |
|---|---|
| Formatting and lint | Rust: `cargo fmt` + `clippy -D warnings`. Editor: Prettier + ESLint (strict TypeScript). Swift: `swift-format`. C#: `dotnet format` + analyzers as errors. |
| Tests | Rust: unit tests and property tests (round-trip, conflicts) on the fixture vaults. Editor: Vitest plus Playwright tests in a real browser. Apps: XCTest/XCUITest on Mac, MSTest + UI smoke test on Windows. |
| CI | GitHub Actions for every PR: core and editor on Linux, Mac app on macOS, Windows app on Windows. A PR can only be merged when CI passes. |
| Data-safety suite | Required tests: never lose or rewrite unknown content; conflict instead of overwrite; behavior when power is lost mid-save; mass-delete protection; behavior with cloud placeholder files. |
| Performance budgets | With a 10,000-note fixture vault: cold index under 10 s; search under 100 ms; opening a note under 100 ms; no dropped frames while typing. Budgets are defined in `docs/specs/PERFORMANCE.md` and checked by benchmark tests. |
| Dependencies | Only those listed in §8. Adding any other dependency requires the owner's approval and a recorded license check. |
| Licenses | `docs/LICENSES.md` inventory. `cargo-deny` and npm license checks run in CI. |
| Security | No network access, a strict editor CSP, vault-bounded file serving, and no secrets in the repository. |
| Review | Every PR: CI plus a self-review against the task's acceptance criteria. Data-safety PRs also get an independent review session (§9). |
| Versioning | SemVer `0.x` before 1.0. The MVP release is `0.1.0`. File-format changes need a migration plan. |

## 8. Approved libraries (verify current version and license in task 0.2; pin exact versions)

- **Core (Rust):**

  | Purpose | Crate |
  |---|---|
  | Bindings | `uniffi` |
  | Markdown parsing (tags, links, titles) | `pulldown-cmark` |
  | YAML reading | `saphyr` or `yaml-rust2`, whichever is better maintained at check time |
  | Index and search | `rusqlite` (bundled, FTS5) |
  | File watching | `notify` |
  | IDs | `uuid` (v7) |
  | Hashing | `blake3` |
  | Errors | `thiserror` |
  | Logging (content-free) | `tracing` |
  | Atomic writes | `tempfile` |
  | Trash | `trash` |
  | Tests | `proptest`, `insta` |

  If a pick is found unmaintained, the agent proposes the replacement to the owner before switching.
- **Editor:** `codemirror` 6 packages (`@codemirror/*`, `@lezer/markdown`), TypeScript, Vite, Vitest, Playwright, ESLint, Prettier. Live preview is our own CodeMirror decorations plugin; a third-party live-preview package may be adopted only after owner approval in task 2.0.
- **macOS:** SwiftUI, WebKit (WKWebView), XcodeGen, swift-format. No third-party UI libraries.
- **Windows:** WinUI 3 / Windows App SDK, current .NET LTS, WebView2, CommunityToolkit.Mvvm, `uniffi-bindgen-cs`.

## 9. AI development workflow

- **Default model: Sonnet.** It's set in `.claude/settings.json`. One task per session: start fresh (`/clear`) between tasks so context stays small.
- **Use Opus only for:**
  1. Changing an architecture decision.
  2. A data-loss or conflict bug that Sonnet failed to fix twice.
  3. The independent reviews of data-safety PRs (tasks marked 🔒) and the pre-release review (task 6.3).
  4. Planning the next version (v2).

  Everything else uses Sonnet. Haiku may do pure documentation formatting.
- **Where each task runs:**
  - ☁️ **Cloud session:** Linux. Core and editor work, which is fully testable there.
  - 🍎 **Claude Code on the owner's Mac:** the desktop app with a local folder. Mac UI work, so it can build and run the app.
  - 🪟 **Claude Code on the owner's Windows PC:** Windows UI work.
  - Cloud sessions may write Mac or Windows code, but it then must be built by CI before the task counts as done.
- **How a task is run:** the owner opens a session and says *"Do task X.Y from docs/DEVELOPMENT_PLAN.md."* The agent:
  1. Reads `AGENTS.md`, `HANDOFF.md` and the task.
  2. Works on a branch.
  3. Writes tests first where practical.
  4. Runs all checks.
  5. Opens a PR that fills in the template.
  6. Updates `HANDOFF.md`.
  7. Stops.
- **Stop and ask the owner** whenever a task would need:
  - a new dependency,
  - a new system or abstraction not in this plan,
  - a format or contract change,
  - a hard-coded value that should be configurable,
  - or a design choice the plan doesn't cover.

  Present options with pros and cons in plain language.
- **Research before building:** check the official docs for the exact pinned version before using an API. Don't rely on memory.

## 10. Step-by-step task list (post-alpha historical baseline)

These task IDs remain references for later MVP features, not the active delivery order. Reuse relevant steps inside AL-1–AL-5; do not implement Mac-first or defer PSC integration. "Done" means acceptance evidence, green CI and merged PR.
Legend: ☁️ cloud · 🍎 owner's Mac · 🪟 owner's Windows PC · 🔒 data-safety task (independent review required) · 👤 needs owner input.

### Phase 0 — Foundation (no product code)

| # | Task | Where | Acceptance |
|---|---|---|---|
| 0.1 | Agent infrastructure: `AGENTS.md`, `CLAUDE.md`, `.claude/settings.json`, `HANDOFF.md`, PR template, task template | ☁️ | Done in planning (2026-11-28) |
| 0.2 | Library check: confirm latest stable versions, maintenance and licenses of §8. Write `docs/LICENSES.md`. Flag any problem to the owner. | ☁️ | Inventory complete; no "unresolved" items |
| 0.3 | Write specs from §§3–5: `docs/specs/FILE_FORMAT.md`, `CORE_API.md`, `EDITOR_BRIDGE.md`, `PERFORMANCE.md` | ☁️ | Specs match this plan; owner skim-approves |
| 0.4 | Fixture vaults: edge-case Markdown (unknown syntax, odd frontmatter, CRLF, BOM, emoji, huge note), an Obsidian-style vault, cloud conflict-copy names, and a 10k-note generated vault (script, not committed files) | ☁️ | Fixtures + README describing each |
| 0.5 | Repository skeleton: folders, empty Rust workspace, editor package, XcodeGen stub, WinUI stub, CI workflows (lint + test + build per component), `cargo-deny` | ☁️ | CI green on all four jobs |

### Phase 1 — Rust core (☁️ fully)

| # | Task | Acceptance |
|---|---|---|
| 1.1 | Domain types and error types; finalize `CORE_API.md` | Compiles; API doc updated |
| 1.2 | 🔒 Vault scan + safe read (UTF-8/BOM/line endings) + atomic write | Round-trip on all fixtures is byte-identical |
| 1.3 | 🔒 Frontmatter: read; minimal-edit owned keys; preserve everything else | Property tests: unknown keys/comments/order preserved |
| 1.4 | IDs and `created`/`created_on` assignment rules (§2.2-6) | Opening never modifies a file; first edit assigns an ID |
| 1.5 | Tag, wiki-link, task and reminder extraction (pulldown-cmark); ignore code | Tests over fixtures |
| 1.6 | SQLite index + FTS5 search; incremental rebuild by size/mtime/hash | 10k vault meets the §7 budgets |
| 1.7 | 🔒 Save with `base_hash` conflict detection + conflict copies; detect cloud conflict-copy files | Conflict tests pass; never overwrites |
| 1.8 | 🔒 Version history store + restore + retention | Tests incl. retention limits |
| 1.9 | Books/sections/loose-note mapping; create/rename/move/archive/trash for pages and containers; name validation per OS | Cross-platform name tests |
| 1.9b | 🔒 Link resolution, backlinks, link update on rename (preview + minimal edits) | Tests: only link text changes; ambiguous links reported |
| 1.9c | Tasks and reminders: list, set, complete, repeat rules, upcoming-reminder query (time-zone aware) | Tests incl. time-zone/DST changes |
| 1.10 | Attachments: add, unique naming, vault-bounded path resolution | Path-escape tests (`../`) rejected |
| 1.11 | File watcher → events; debounced; handles bulk changes | Tests with simulated external edits |
| 1.12 | Workspace metadata (pins, book/section order, colors/icons, device labels) with merge rule | Merge tests |
| 1.12b | `SyncPort` interface with a no-op implementation, shaped by PSC task P.2 | Core works with the no-op; interface documented |
| 1.13 | UniFFI layer + generated Swift and Kotlin bindings build in CI; C# generation smoke test | Bindings generated in CI |

### Phase 2 — Editor (☁️ fully, tested with Playwright)

| # | Task | Acceptance |
|---|---|---|
| 2.0 | 👤 Research spike: own live-preview plugin vs. existing community packages; recommend | Owner approves choice |
| 2.1 | Package setup, bridge types and a mock native host page for testing | Bridge contract tests |
| 2.2 | Live preview: headings, emphasis, strikethrough, inline code, links, quotes, rules | Playwright visual + behavior tests |
| 2.3 | Lists, task checkboxes (click toggles text `[ ]`↔`[x]`), code blocks with highlighting | Tests; text changes are minimal |
| 2.4 | Inline images via `cp-asset://`; paste/drag sends `pasteImage` | Tests with mock host |
| 2.5 | Floating formatting toolbar + keyboard shortcuts; accessible (ARIA, keyboard reachable) | a11y checks pass (axe) |
| 2.6 | Tag autocomplete; find-in-note; spellcheck on; theme from native message | Tests |
| 2.6b | Wiki-links: render, autocomplete (`[[`), click to open, ambiguous state; reminder chips (`⏰`) with `editReminder` | Tests with mock host |
| 2.7 | 🔒 Round-trip guarantee: loading and editing never change untouched text; large-note performance | Property tests over fixtures; typing budget met |

### Phase 3 — macOS app (🍎, Sonnet in Claude Code on the owner's Mac)

| # | Task | Acceptance |
|---|---|---|
| 3.0 | 👤 Screen list + low-fidelity mockups (sidebar with books/sections/loose notes, list, editor, backlinks, Tasks & Reminders view, reminder picker, palette, settings, conflict banner, onboarding) | Owner approves |
| 3.1 | XcodeGen app shell, link Rust core (XCFramework build script), bundle editor | App launches; CI builds it |
| 3.2 | Onboarding: choose/create vault (security-scoped bookmark so access persists) | Reopens vault after restart |
| 3.3 | Sidebar (books, sections, loose notes, tags, pinned; reorder, colors/icons) + list view (sort, group, filter) | UI tests |
| 3.4 | Editor host: WKWebView, bridge, `cp-asset://` handler, save flow, theme sync | Edit → file on disk updated |
| 3.5 | Conflict banner + compare/keep both; version history window | Manual + UI tests |
| 3.6 | Page/book/section actions (new, rename with link-update confirm, move, archive, trash, pin) with menus and shortcuts; backlinks panel | UI tests |
| 3.6b | Reminders: notification permission flow, scheduling and rescheduling, native date/time picker, Tasks & Reminders view, mark done from the notification | Manual checklist + unit tests |
| 3.7 | Command palette + global search | Keyboard-only flow works |
| 3.8 | Settings window; device name; multiple windows | Manual checklist |
| 3.9 | Accessibility pass (VoiceOver, keyboard), dark mode, reduced motion | Checklist complete |

### Phase 4 — Mac MVP hardening

| # | Task | Where | Acceptance |
|---|---|---|---|
| 4.1 | Owner test round with `docs/testing/MVP_MAC_CHECKLIST.md`; log issues | 👤🍎 | Issues filed |
| 4.2 | Fix issues found (one session per issue group) | 🍎/☁️ | Checklist passes |
| 4.3 | Cloud-folder test: vault in iCloud Drive edited from two places | 👤🍎 | No lost text; conflicts shown |

### Phase 5 — Windows port

| # | Task | Where | Acceptance |
|---|---|---|---|
| 5.0 | Windows-specific screen adjustments (Fluent conventions) for owner approval | 🪟👤 | Approved |
| 5.1 | C# bindings via `uniffi-bindgen-cs` (fallback per §2.2-1) + WinUI shell + bundled editor | 🪟 | App launches; CI builds |
| 5.2 | Vault picker, sidebar, list, editor host (WebView2 virtual host), save/conflict flow | 🪟 | Same tests as Mac |
| 5.3 | Actions, links/backlinks, palette, search, settings, reminders (scheduled app notifications), accessibility (Narrator), dark mode | 🪟 | Checklist complete |
| 5.4 | Cross-platform test: same vault in OneDrive/iCloud edited on Mac and Windows | 👤 | No lost text; conflicts shown |

### Phase P — PSC foundation (parallel track, in the PSC repository; does not block v1)

| # | Task | Where | Acceptance |
|---|---|---|---|
| P.1 | 👤 PSC decisions (Opus planning session): language (Rust, to match the Commonplace core), scope for Commonplace-first, folder layout `Commonplace/` on the provider, auth model, conflict and tombstone rules | ☁️ | PSC decision register updated and approved |
| P.2 | PSC↔Commonplace contract: what `SyncPort` exchanges (files and attachments, workspace metadata), versioning | ☁️ | Contract doc in both repos |
| P.3 | Google Drive proof of concept: OAuth sign-in (desktop, PKCE), `drive.file` scope, create and use the `Commonplace` folder, upload/download, change feed, interrupted-upload and concurrent-edit tests | ☁️ + 🍎 | PoC passes the PSC test matrix |
| P.4 | Write the v2 sync plan from the PoC results | ☁️ (Opus) | Approved; feeds the v2 plan |

### Phase 6 — v1 release 0.1.0

| # | Task | Where | Acceptance |
|---|---|---|---|
| 6.1 | User docs: getting started, file format, where data lives, privacy | ☁️ | Docs written |
| 6.2 | Release builds for personal/tester use. Mac: locally signed; notarization needs an Apple Developer account (👤 decision). Windows: unsigned or self-signed MSIX. | 🍎🪟 | Installable builds |
| 6.3 | 🔒 Independent pre-release review (Opus): data safety, security, licenses | ☁️ | No critical findings open |
| 6.4 | Tag `v0.1.0`; write the v2 plan section (Opus planning session) | ☁️ | v2 plan approved |

## 11. Open items (not blocking coding; decide when the plan says so)

| Item | Needed by | Notes |
|---|---|---|
| Repository visibility | — | Decided: public. CI is free. |
| Apple Developer account (US$99/yr) | Task 6.2 | Needed only to share Mac builds with other people without security warnings. |
| Live-preview implementation choice | Task 2.0 | Research spike decides it. |
| Business model, pricing, code license, auto-updates | Before any public release | Research brief ready: [OPUS_RESEARCH_BRIEF.md](OPUS_RESEARCH_BRIEF.md) (an Opus task). Does not affect MVP code. |
| PSC repository access for coding sessions | Task P.1 | PSC sessions need write access to that repository. |
| Book colors/icons set | Task 3.0 | Use system symbols; your own art optional. |
