# Historical plan and feature backlog

**Archive — not an implementation plan.** Extracted on 2026-12-09 from the reconciled [previous plan](https://github.com/INFORMATION89/Commonplace/blob/cc25f3e571f3c4c4aa0245f46663704e026a739f/docs/DEVELOPMENT_PLAN.md). This preserves the original feature inventory, proposed formats and contracts, candidate libraries, old task IDs and acceptance ideas. The old Mac-first sequence, no-op SyncPort, provider order and version assignments are superseded. The [active plan](DEVELOPMENT_PLAN.md), [decision log](DECISIONS.md), current specs and approved briefs take precedence. Do not use this archive to authorize a dependency, storage change, migration or development batch.

The section numbers retain their earlier meanings for reference; sections 6, 7 and 9 remain in the active plan.

## 1. Broader feature backlog (historical MVP scope, not scheduled)

The feature inventory below preserves earlier scope; §0 and AL-1–AL-5 supersede old platform, storage, provider and design assumptions. No public version assignment or implementation authorization follows from these entries.

### 1.1 Broader notes experience

| Area | Included |
|---|---|
| Library | Future user-selectable vault and external-edit support, subject to a safe outside-writer contract. Alpha uses private Library and State directories (D-016/D-021). |
| Organization | **Books** (top-level folders) → **Sections** (folders inside a book, may be nested) → **Pages** (Markdown notes). **Loose notes**: pages that belong to no book, for quick capture. Book and section order, plus optional book color/icon, are kept in workspace metadata. See §3.1. |
| Pages | Create, rename, move between books and sections, archive (hidden from normal views, kept in place), delete with recoverable storage (Windows Recycle Bin; Android Recently Deleted in alpha). Autosave. |
| Links | `[[Page]]`, `[[Book/Section]]` and `[[Book]]` links with autocomplete while typing; click to open. A **backlinks** panel shows what links to the current page. Renaming a page or section updates links pointing to it, with a confirmation showing how many pages change. |
| Tasks & reminders | Tasks are Markdown checkboxes in any page or loose note. Any task, or a whole page, can have a **timed reminder** (date and time, optional simple repeat: daily, weekly, monthly, yearly), delivered as a native notification. A **Tasks & Reminders** view gathers open tasks and upcoming reminders from every page. Location reminders come in v2. |
| Editor | Live preview: headings, bold, italic, strikethrough, inline code, code blocks, links, wiki-links, bullet/numbered lists, task checkboxes (clickable), reminder chips (click to edit with a native date/time picker), quotes, horizontal rules, inline images. Two editable views: Live Preview (minimal visible syntax) and Markdown source. Contextual floating formatting toolbar and slash commands. Standard shortcuts, undo/redo, spellcheck; adjustable typography and optional focus mode per §0.1. Exact syntax-reveal behavior remains to be tested. GFM tables are kept exactly and shown as styled source; full table rendering comes after the MVP. |
| Images | Paste, drag in, or insert an image. It's copied into the vault's `attachments/` folder and inserted as a standard Markdown image link, shown inline. |
| Tags | `#tag` in text and `tags:` in frontmatter, both recognized. Nested tags (`#travel/japan`). Tag autocomplete. Tag list in the sidebar. |
| List view | All pages, or pages in a book, section, tag or Loose notes. Sort by modified, created or title. Group by date (Today, This week, …). Filter by tag. |
| Search | Full-text search over titles, content and tags, offline. Command palette (⌘K / Ctrl+K) for search and commands. Find in note (⌘F / Ctrl+F). |
| Pinned notes | Pin notes to the top of the sidebar. |
| Origin | Records which device created a note (user-editable device name). |
| Safety | Atomic saves; conflict detection; conflict copies, never silent overwrite; local version history (recent versions kept outside the vault); deletions are recoverable under D-019; future unified trash UX remains open. |
| Settings | Future vault location, device name, attachment settings and editor typography (role defaults and section override exploration). Light/dark follow the system; optional appearance overrides subject to design. |
| Platform basics | Native menus and shortcuts, multiple windows, VoiceOver/Narrator basics, reduced motion, dark mode. |

### 1.2 Deferred from the private sync alpha

Rich editor, images UI, organization/search/tags, canvas, reminders, link capture, additional providers, AI, shopping lists, collaboration, iOS/Linux, payments, automatic updates and public distribution. The existing Windows and Android local note apps and AL-4 GitHub sync are active scope, not deferred.

### 1.3 Later product backlog (release boundaries open)

- Writing, organization, spatial workspaces, moodboards, location reminders, link capture and visual exports, informed by §0 and the research documents.
- Other providers through PSC only when accepted and tested; Google Drive and macOS are later than the Windows/Android GitHub alpha.
- Later optional AI and shopping lists; iOS and Linux require separate platform decisions. Distributing the app to friends does not authorize shared-content collaboration; any future collaboration requires a separate decision.
- Secure updates, licensing and distribution research remain open ([research brief](OPUS_RESEARCH_BRIEF.md)). No billing implementation or public release approval.
- The PSC track runs in its own repository. Do not replay its historical §10 phase P tasks.
- Approve concrete vertical slices and acceptance criteria after design research, then test working builds regularly.

## 2. Architecture

The architecture below describes the intended broader application, not a claim that every component is implemented. Alpha-specific behavior is governed by D-014–D-021 and the current core/PSC contracts.

```
┌──────────────── Native app (per platform) ────────────────┐
│  WinUI 3 (Windows) · Compose (Android) · SwiftUI (later)   │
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
| `core/` | Rust (stable), UniFFI bindings | Vault scanning, reading and writing notes and attachments, books and sections, frontmatter, IDs, tag/link/task/reminder extraction, link updates on rename, search index, conflict detection, version history, file watching, workspace metadata, local note semantics; PSC integration belongs at the native host boundary | Know about any UI; make network calls; schedule notifications (the native app does that) |
| `editor/` | TypeScript + CodeMirror 6, bundled with Vite | Text editing, live preview, formatting toolbar, tag autocomplete UI, bridge messages | Touch the file system; make network calls; load remote resources |
| `apps/macos/` | Swift + SwiftUI (AppKit only where SwiftUI lacks a capability), WKWebView for the editor | App shell, navigation, list, sidebar, palette, settings, menus, accessibility, bridging core ↔ editor, scheduling reminder notifications (UserNotifications) | Contain business logic that belongs in core |
| `apps/windows/` | C# + WinUI 3 (Windows App SDK), WebView2 for the editor | Same as macOS, for Windows; reminders use Windows scheduled app notifications (exact API checked in task 5.3) | Same |
| `apps/android/` | Kotlin + Jetpack Compose + Material 3 | Native shell, local notes, PSC host integration; richer editor host to validate | Duplicate core or sync logic |

### 2.2 Key technical decisions

Each entry is recorded in [DECISIONS.md](DECISIONS.md) with its reasoning.

1. **Shared Rust core with UniFFI.** UniFFI generates the Swift and Kotlin bindings; C# uses the community generator `uniffi-bindgen-cs`. Fallback if the C# generator proves unreliable: a thin hand-written C API in `core/ffi-c` called through C# P/Invoke. Decide only if task 5.1 fails.
2. **Editor = CodeMirror 6 in a WebView, editing area only.** This is a documented, narrow exception to the "no web views" rule. CodeMirror edits the raw Markdown text and draws formatting on top of it, so the file is never rewritten behind the user's back. This also satisfies the round-trip rule.
3. **Plain files are the truth; the index is disposable.** The SQLite index lives in the app's local data folder, not in the vault, so cloud folders never sync or conflict on it. Deleting the index loses nothing; it is rebuilt.
4. **Private library in alpha.** D-016/D-021 govern current storage. The older external/cloud-folder workflow is deferred until arbitrary outside-writer safety is validated.
5. **Filename is the note title** (Obsidian convention, fully portable). Renaming a note renames its file.
6. **Stable IDs in frontmatter** (`id:` using UUIDv7) for notes created by Commonplace. Existing notes get an ID only when the user edits them in Commonplace. The app never rewrites files just because it opened them.
7. **No mandatory server, telemetry or Commonplace account.** Core and editor never access the network. Native PSC host uses explicit provider authorization for AL-4; no transmission before opt-in. The WebView has a strict content security policy and a local-only content source.
8. **Text-based project files so AI can edit them safely.** The Mac project is generated from `project.yml` with XcodeGen, because AI must never hand-edit `.pbxproj`. The Windows project uses SDK-style `.csproj` files.
9. **Monorepo.** All components live in this repository and are versioned together. PSC is the exception: it's a separate repository and is consumed as a pinned dependency for AL-4.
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

## 3. File format specification (historical broader design)

The active alpha format is [CORE_API.md](specs/CORE_API.md). The examples below are retained for future specification review; they do not authorize new metadata, migrations, sync categories or external vault access.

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

## 4. Core API (historical proposed extensions)

The actual approved alpha API is [CORE_API.md](specs/CORE_API.md). These illustrative future functions are not the current interface and must be revalidated before implementation.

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

## 5. Editor bridge contract (historical proposal; revalidate before richer editor work)

All messages are JSON with `type` and a schema version. The bridge is defined once in `editor/src/bridge/types.ts`; the Swift and C# mirror types are checked by contract tests.

| Direction | Messages |
|---|---|
| Native → editor | `load {text, noteId, readOnly}`, `theme {colors, font, size}`, `focus`, `command {name}` (bold, heading, …), `tagSuggestions {items}`, `linkSuggestions {items}`, `linkResolved {target, state}`, `attachmentInserted {path}`, `reminderSet {line, datetime, repeat}` |
| Editor → native | `ready`, `changed {text, version}`, `requestTagSuggestions {prefix}`, `requestLinkSuggestions {prefix}`, `pasteImage {base64, mime}`, `openLink {href}` (web links open in the browser; wiki-links open in the app), `editReminder {line}` (native shows the date/time picker), `selectionFormatState {…}` |

The editor never receives file paths outside the vault and never makes network requests.

---

## 8. Dependency reference (historical candidates; verify current approved pins)

For the actual alpha stack, use D-015–D-021, [LICENSES.md](LICENSES.md), [PSC_SDK.md](PSC_SDK.md), manifests and lockfiles. The earlier candidates below are not authorization to add unused dependencies. Do not repeat completed AL-1 work.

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
- **Editor:** `codemirror` 6 packages (`@codemirror/*`, `@lezer/markdown`), TypeScript, Vite, Vitest, Playwright, ESLint, Prettier. Evaluate maintained live-preview implementations and CodeMirror primitives before choosing; no custom plugin or third-party package is selected yet.
- **macOS:** SwiftUI, WebKit (WKWebView), XcodeGen, swift-format. No third-party UI libraries.
- **Windows:** WinUI 3 / Windows App SDK, current .NET LTS, WebView2, CommunityToolkit.Mvvm, `uniffi-bindgen-cs`.

## 10. Step-by-step task list (post-alpha historical baseline)

These task IDs remain historical references, including their original Mac-first, v1/v2, no-op SyncPort and Google Drive assumptions. They are not active assignments, API specifications or release gates. Reuse still-relevant acceptance ideas only in newly approved batches; AL-1–AL-5 and §0 supersede any conflicts. "Done" means acceptance evidence, green CI and merged PR.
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

## 11. Historical open items (revalidate before scheduling)

Current design questions are in the two research documents. The old task references below are not active deadlines.

| Item | Needed by | Notes |
|---|---|---|
| Repository visibility | — | Decided: public. CI is free. |
| Apple Developer account (US$99/yr) | Task 6.2 | Needed only to share Mac builds with other people without security warnings. |
| Live-preview implementation choice | Task 2.0 | Research spike decides it. |
| Business model, pricing, code license, auto-updates | Before any public release | Research brief ready: [OPUS_RESEARCH_BRIEF.md](OPUS_RESEARCH_BRIEF.md) (an Opus task). Does not affect MVP code. |
| PSC repository access for coding sessions | Task P.1 | PSC sessions need write access to that repository. |
| Book colors/icons set | Task 3.0 | Use system symbols; your own art optional. |


Archive extraction: Model: GPT-6.2
