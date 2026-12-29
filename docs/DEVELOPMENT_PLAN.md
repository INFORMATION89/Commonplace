# Commonplace — Development Plan

**Status:** Owner-approved delivery methodology, 2026-12-12. AL-1–AL-5 remain the reliability/private-beta track. Independent product slices proceed in parallel. W1's specific screen approval remains a separate gate. Historical specifications and tasks are reference material, not execution authorization.
**Date:** Initial plan 2026-11-28; reconciled 2026-12-08.
**Decision log:** [DECISIONS.md](DECISIONS.md) · **Agent rules:** [AGENTS.md](../AGENTS.md) · **Current state:** [STATUS.md](STATUS.md)

This is the active delivery plan. Follow the parallel reliability and product tracks and approved feature briefs; §10 links the archived backlog; it is not an execution sequence. The decision log records accepted decisions; [desktop](DESKTOP_DESIGN_RESEARCH.md) and [writing](WRITING_EXPERIENCE_RESEARCH.md) research record confirmed directions and distinguish open proposals. Current implementation contracts (including [CORE_API](specs/CORE_API.md)) govern the alpha. Material changes require owner approval and updated decisions.

---

## 1.0 scope

Locked by the owner on 2026-12-26 ([D-136](DECISIONS.md#d-136--10-scope-for-mac-and-android-2026-12-26-owner-decision)). This list wins over every other list in this file, and only the owner adds to it. The Mac ships first and is then frozen for a week. Android follows, then Windows.

### Mac 1.0

Already in the evaluation build, with some parts still to be checked in the running app:

- **Writing:** Markdown with Live Preview or source, tables, images, links, the `/` command list, focus mode, fonts and colors.
- **Organizing:** sections, notebooks, pins, search, sorting, the ⌘K command palette and Recently Deleted.
- **Stickies:** colored stickies, and Quick Sticky from any app while Commonplace is running.
- **Tasks:** Today, Upcoming and All, with due dates, reminders and repeats.

Left to do, in this order:

1. The toolbar and inspector fix.
2. Show the words "sections" and "notebooks" instead of binders and books.
3. Sync note text through PSC with **Sync now**, Markdown notes only.
4. `@` note mentions. The owner sees the safety plan before anything is built.
5. Sync by itself while the app is open ([D-138](DECISIONS.md#d-138--sync-by-itself-while-the-app-is-open-2026-12-26-owner-decision)).
6. Keep each note's last edited date through sync, added by the owner on 2026-12-28 ([D-145](DECISIONS.md#d-145--keep-each-notes-last-edited-date-through-sync-2026-12-28-owner-decision)).
7. Full checks, then merge.

### Android 1.0

`main` already has the note list, search, pins, Recently Deleted, the shared editor and manual GitHub sync. The Pixel check comes last; the rest has no set order.

- **Sections and notebooks:** browse them, start a note inside one, move notes between them.
- **Tasks:** Today, Upcoming, All and Completed, with due dates, repeats and timed reminders that alert on the phone. It uses the redesigned screens ([D-146](DECISIONS.md#d-146--tasks-redesign-for-11-2026-12-28-owner-decision)). Until 1.1, a new task without a note goes to the "Tasks" note.
- **Location reminders:** an alert on arriving at or leaving a saved place ([D-137](DECISIONS.md#d-137--location-reminders-in-android-10-places-stay-on-the-phone-2026-12-26-owner-decision)).
- **Share to Commonplace:** save text or a link from any app as a new note.
- **`@` mentions:** add one, or tap one to open its note.
- **Rescued text:** reopen text the app kept after a failed save.
- **Sync by itself while the app is open** (D-138), after manual sync works on the Mac.
- **A full check on the owner's Pixel.**

**Decided (D-139):** the Mac records which folder is a section and which is a notebook in `.commonplace/roles.json`, and sync carries only `.md` files today. That one file will sync too, so Android learns the labels and the empty folders ([sync contract 9.7](specs/SYNC_CONTRACT.md#97-sections-and-notebooks)). It needs a PSC change before sections and notebooks are finished on Android.

### Not in 1.0

| When | What |
|---|---|
| 1.1 | The [tasks redesign](DESIGN_DIRECTION.md#tasks-redesign-for-11) on the Mac, and the Tasks folder on the Mac and Android together (D-146). Sync while the app is closed. On Android: images, sticky and notebook colors, and widgets; until then stickies look like regular notes there. Syncing attachments, `library.json`, looks and pins. Task mentions, the heading crossfade and most of the app review findings. |
| After 1.0, no version set | Home, the desk. It stays the long-term main view of the library ([D-032](DECISIONS.md#d-032-addendum--the-desk-is-the-main-view)). |
| Undecided | Tags. They are on no list, so do not build them. The `#task` marker is separate and stays. |
| No list yet | Windows 1.0. The owner sets it before that work starts. |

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

**Progress (2026-12-08):** AL-1 package build/load checks met; AL-2 merged (PR #10); AL-3.1 owner Pixel 7 acceptance passed and [PR #11](https://github.com/INFORMATION89/Commonplace/pull/11) merged as `135e8e4`. [Final PR CI](https://github.com/INFORMATION89/Commonplace/actions/runs/48011223786) and [merge CI](https://github.com/INFORMATION89/Commonplace/actions/runs/48012960304) passed. AL-4 is implemented in draft [PR #13](https://github.com/INFORMATION89/Commonplace/pull/13); [CI run 49042166147](https://github.com/INFORMATION89/Commonplace/actions/runs/49042166147) passed all five jobs on the code revision. Pixel and Windows physical acceptance and owner merge approval remain pending. AL-5's approved independent work may proceed, including bounded PSC changes in a separate reviewed PR. See active PRs for current evidence. This documentation update does not accept or merge AL-4.

**CI rules (owner, from AL-4 on):**
- Keep actions on maintained versions, pinned to a full commit SHA with the version tag in a comment.
- Read the job logs and label a failure as infrastructure or application before any rerun. Never rerun just to get green, and never retry a real test failure.
- No extra CI runs just for maintenance.

PSC runs independently in its own repository. Commonplace owns Markdown and local saving; PSC owns sync, provider authentication and recovery. Use platform-secure credential storage, no credentials or note contents in logs. The pinned Windows and Android packages have passed build/load checks; real sign-in, coordinated writes and sync still need AL-4 acceptance. Reuse existing PSC evidence and APIs rather than building a second engine. No paid infrastructure or public distribution implied. Keep the old tasks as later feature references; do not execute the old Mac-first sequence or repeat research already completed. Track work in a focused PR and issue, with owner-approved merges and release gates.

## 0. Product direction after alpha

The product is a native, Markdown-first personal workspace. Mac 1.0 ships first, then Android, then Windows ([1.0 scope](#10-scope)). No public release date is set.

- Develop the writing experience and minimal visual system now, independently of AL-4/AL-5 acceptance. Later features remain in the ordered product backlog; detailed scope, contracts and release boundaries require approval.
- Use the shared Rust core and pinned PSC SDK. Markdown files remain authoritative; native shells use WinUI 3, Jetpack Compose/Material 3 and later SwiftUI. CodeMirror 6 remains the approved editing-area-only direction (D-003); verify Android interaction feasibility before selecting a concrete host implementation.
- Local-first private storage and opt-in GitHub synchronization remain the alpha contract. User-selectable vaults and other providers are later decisions; Google Drive is not an alpha dependency.
- The owner approves material design, contract changes and releases, and says when a batch should be delivered; routine steps, including the merge itself, need no further approval (D-111). Opus coordinates and independently reviews; Sonnet and Codex own non-overlapping implementation batches (§9).
- Prototype and implement approved product slices in parallel with reliability work using synthetic notes until data-safety clearance. Release gates are not blanket blockers for independent development.

### 0.1 Confirmed writing direction

See [writing research](WRITING_EXPERIENCE_RESEARCH.md) and D-031. Exactly two editable views: Live Preview (default, minimal visible syntax) and Markdown source. No separate reading mode. Contextual selection toolbar, slash commands and accessible keyboard/touch alternatives. Curated adjustable document typography, with a preference for both semantic-role fonts and section overrides (A + B); arbitrary inline font changes are not selected. Optional focus mode is a writing environment toggle, not another editor view. Maintain exact Markdown, selection and undo behavior, accessible editing and safe incoming-sync behavior. Font catalog, inheritance, section anchoring, persistence and appearance sync/export are open; no new format or dependency is approved.

### 0.2 Confirmed desktop direction

See [desktop research](DESKTOP_DESIGN_RESEARCH.md) and D-032.

- Home is the desk, the main view of the library, and always shows its sections, notebooks, loose notes and stickies. List is secondary and is built first because it is easier to start with. See [the decision](DECISIONS.md#d-032-addendum--the-desk-is-the-main-view).
- Binder opens as a structured notebook bookshelf; Notebook is a more contained canvas with pages as anchors. Sticky notes, tasks and reminders can appear in Home, Binder and Notebook contexts; page stickies may overlay or accompany pages without rewriting their Markdown. Exact placement, reference/move semantics and storage contracts remain open.
- Full global and scoped library lists, optional split editor, last-edited grouping, title/preview/path, collapsible sidebar and Show on canvas (focus an existing object or containing collection). Switching presentation never creates cards or moves content. Quick view switching and configurable defaults are design goals; shortcut mapping and persistence remain open.
- Keep D-010 Books/Sections/Pages disk mapping and D-011 task/reminder contract unchanged until separately approved. Binder/notebook are visual design concepts, not an approved migration.
- Craft-inspired personalization and actual Wada color combinations are desired; specific palettes, fonts, treatments and decoration remain research. Canvas/moodboard visual export is a future requirement; format and behavior remain open. Motion-UI is a design-language reference, not a required runtime.
- Native controls and motion first; Windows writing surfaces remain opaque and legible. Mica default, optional Acrylic/Solid are the documented desktop design direction subject to validation.

### List and Canvas on Android and desktop

Continue developing the original List while researching Canvas. Both remain available on Android and desktop. All Notes covers the full library. Home, the desk, is the main view of the library and fills itself; people arrange what is there. List work can proceed independently of layout storage and canvas implementation. See the [cross-platform comparison](LIST_AND_CANVAS.md) for proposed interactions and work boundaries.

### Current order: Mac 1.0 first (2026-12-25)

[D-133](DECISIONS.md#d-133--mac-10-scope-and-order-of-work-2026-12-25-owner-approval-relayed-by-the-coordinator) fixes the Mac 1.0 list, the one-week Mac freeze that follows, the Android then Windows order and what moves to 1.1. Its 2026-12-26 addendum adds manual note-text sync on the Mac through PSC. The order is now: toolbar work, the binder and book rename, Mac sync, note mentions (safety plan to the owner first), full checks. Attachment, `library.json`, look and pin sync wait for 1.1. It wins over the roadmap below where they differ.

## 1. Product delivery roadmap (active order)

Each slice delivers an observable end-to-end workflow; build only the core, UI and integration needed. Order is not blanket approval of feature designs or releases. An isolated prototype may validate a later risk early.

| Slice | User outcome | Scope and dependency |
| --- | --- | --- |
| W1 — Writing | Open, write, format and switch views in an offline editor | Existing W1 proposal; local Mac browser harness with synthetic notes, Android native-shell feasibility, Windows host afterward. Two editable views, minimal role typography, contextual controls; screen approval remains separate. |
| Everyday notes | Create, edit, save, find and reopen notes comfortably | Existing safe-save contract, small list/navigation improvements, quick capture and basic search as approved; verify restart and preservation. Do not wait for a complete editor or library. |
| Library | Browse and retrieve notes | Global/scoped list, title/preview/path, last-edited grouping, collapsible sidebar, optional split editor, search and native shortcuts. |
| Organization | File and connect notes | Binders/notebooks/pages, loose notes, tags, links/backlinks and attachments in small slices. Preserve D-010 disk mapping until separately approved. |
| Spatial workspace | See and arrange the library on a personal desk | Early isolated canvas prototype may validate interaction and identity; production Home, notebook canvases, stickies, stacks, moodboards and export follow stable note identity/navigation and an approved layout contract. |
| Extended workflows | Plan, personalize and extend | Timed reminders (D-011), further typography and focus controls, integrations and additional platforms/providers as independently scoped; retain earlier commitments. Location reminders are in [Android 1.0](#android-10). |

W1 is the current product slice. Preserve the existing [Codex screen proposal and acceptance criteria](https://github.com/INFORMATION89/Commonplace/blob/codex/writing-editor-proposal/docs/WRITING_EXPERIENCE_RESEARCH.md#w1-screen-proposal-for-owner-approval). A local browser prototype is not a shipped Mac app. Windows and Android remain the initial product pair. No real libraries, credentials, PSC changes or new storage format are authorized by W1. No physical sync acceptance is an entry gate for isolated W1 work.

**Design throughout:** establish the smallest reusable typography, color/surface, spacing, icon and native interaction conventions through actual screens. Expand tokens and components as needed; no speculative standalone design-system project. Refine motion alongside interactions with reduced-motion and accessibility support. Prefer working previews and early owner feedback.

**Reliability track (parallel):** finish AL-4 physical acceptance and AL-5 authorized regression fixes, .NET migration, accessibility, beta feedback and targeted PSC work. Keep separate PR ownership, reconcile dependencies at integration boundaries, and retain all release/merge gates.

Detailed scope and previous acceptance ideas: [historical feature inventory](HISTORICAL_PLAN.md#1-broader-feature-backlog-historical-mvp-scope-not-scheduled). Later slices are priorities, not approved implementation packages or release promises. No change to privacy, security, licenses, file formats, provider scope or private-alpha acceptance criteria.

### Mac review follow-up

Review of [#41](https://github.com/INFORMATION89/Commonplace/pull/41) and [#42](https://github.com/INFORMATION89/Commonplace/pull/42) through `e0d088a` · 2026-12-20 · Model: GPT-6

**Next Mac session.** Use the [F7 brief](F7.md) for the approved appearance and command palette changes and screenshot checks. Follow one desktop workflow from finding and editing notes to deleting a selection and undoing it.

#### List behavior and recovery

These findings come from reading the Mac sources and tests. Reproduce with made-up notes in the [evaluation app](../apps/macos/README.md) before changing code.

- [ ] **MR1 🔒 High — Show exactly what Delete will affect.** In `Menus.swift`, “Delete Note” depends only on an open editor. In `WindowController.commandNoteIDs`, several selected rows can be deleted and an empty list selection falls back to the open note. Open A, switch to a binder that excludes A and focus the empty list. Verify that ⌥⌘⌫ cannot delete A there. Select two rows and check that the Note menu names the count, matches the shortcut and deletes only those two. Check right-click inside and outside the selection and that editor focus still targets only the open note.
- [ ] **MR2 🔒 High — Keep the error and Undo together.** In `NotesModel.deleteNotes`, only failures for closed notes set the batch error. If `deleteOpen` returns nil and another note moves, a success message replaces the warning. Extend `ModelSelectionTests` with A explicitly open and edited. Force A’s save or deletion to fail while B moves. Verify A’s latest text survives, the message explains the failure and one Undo restores only B. Also check a failed restore leaves the item recoverable in Recently Deleted.
- [ ] **MR3 Medium — Keep the selected binder visible.** In `NotesModel.reloadList`, binder names come from remaining notes, while `Sidebar.swift` lists only those names. Delete the last note in a nested binder with search cleared. Its sidebar item disappears while the filter stays active. Keep the active location identifiable and All Notes reachable. Verify Undo brings the note back in scope without duplicating folders. Repeat with search active, then clear it. A failed scope change must never show the previous binder’s rows under the new name.

#### Desktop List interface

**Review context · Model: GPT-6.** The items below record the original screenshot and acceptance checks. Check [F7 follow-up](F7.md#post-merge-findings) before reopening an issue. PR #45 addressed the contradictory labels in UI1. For UI7 use the [approved toolbar arrangement](F7.md#word-count-and-style-picker). An approval alone does not complete the verification.

The owner’s screenshot shows All Notes with eight entries, “Untitled 4” open and the Info inspector visible. Recreate this with synthetic notes. Check the live build before treating a visual concern as a defect. Follow [desktop guidance](DESIGN_DESKTOP.md) and [accepted decisions](DECISIONS.md). Ask the owner before changing an established interaction or adopting a new design.

- [ ] **UI1 High — Explain what is saved.** The toolbar says “Saved” while the inspector says “Not saved” and warns that everything disappears on quit. Identify the active library and verify what survives editing, quitting and reopening. Check an actual save failure with a test fixture. Toolbar, inspector and evaluation notice must agree about local persistence and distinguish it from sync. Keep the evaluation warning accurate. Any change to saving or recovery needs independent review.
- [ ] **UI2 High — Make the list easier to scan.** Compare the space above All Notes and between Pinned, Today and Yesterday with the spacing between rows. Check whether headings compete with titles and repeated “No additional text” obscures meaningful previews. Keep groups distinct, titles easy to scan and the selection clear as headings scroll.
- [ ] **UI3 High — Make folder paths readable.** Check faint breadcrumbs such as Work › Trips, previews and long names on selected and unselected rows. Test increased contrast and similarly named nested binders. Verify that the current location remains identifiable visually and with VoiceOver.
- [ ] **UI4 Medium — Review duplicate sidebar actions.** Compare the Commands section with toolbar New Note and list search, including when columns are hidden. Recommend keeping or removing the duplicates and explain the trade-off. Get owner approval before removing commands. Preserve menu and keyboard access.
- [ ] **UI5 Medium — Check column widths and writing space.** Resize from narrow to wide, hide and restore both side panels and reopen the window. Check long titles, Recently Deleted, the search field, writing margins and title size with a populated note. Verify that controls remain reachable and selection, scroll position and caret survive resizing.
- [ ] **UI6 Medium — Review inspector layout.** Check the space around the four-part picker, the weight of the information groups and the room used by evaluation text. Try long values and larger text. Keep labels and values unambiguous, preserve Find in the fourth position and preserve the overall Text Size stepper per D-109.
- [ ] **UI7 Medium — Review toolbar grouping.** Check whether New Note beside Saved is easy to distinguish from note editing actions. Verify that the first line and caret remain visible at the top and after scrolling back. Present any proposed rearrangement for approval.
- [ ] **UI8 High — Verify the whole flow once.** Use mixed-length notes with headings, paragraphs, lists and images. Search inside a binder, select several rows, pin, delete and undo. Check keyboard and VoiceOver access, focus, selection and scrolling as rows move. Open and close inspector Find without losing the writing position. Check what ⌘N does from an empty binder and whether its hint explains the return to All Notes. Record unexpected behavior separately from design preferences.

**Finish the batch** at the [testing level](../AGENTS.md#testing) each item needs. MR1, MR2 and pins are level 3. Use UI8 for the shared live check. Record results, open choices and unverified items in the PR. Stay within the Mac app. New sorting controls and binder management are outside this batch.

### Pending editor and task work

Mac List assignments must check the [approved control placement map](LIST_AND_CANVAS.md#mac-control-placement) first. Include normal, narrow and hidden-list comparisons in acceptance. Model: GPT-6.

Model: GPT-6.3 Astra · Batch preparation only. Owner approved offline icon reuse, global and per-link display choices and the unified Tasks destination. The task ranges below expand existing work. Count each user outcome once.

| Work | Ready to specify or verify now | Resolve before dependent implementation |
|---|---|---|
| [E11–E19](WRITING_EXPERIENCE_RESEARCH.md#link-display-and-offline-icons) | Global default, individual label choices, compact offline fallback, destination fidelity, bundled symbols and integrated paste checks | Check terms for each asset. Defer remote titles and URL cleaning |
| [L11–L20](LIST_AND_CANVAS.md#daily-use-follow-through) | Wada previews, row density comparison, context menus, keyboard, empty states and return paths | Sticky and workspace persistence, populated container operations |
| [B1–B10](LIST_AND_CANVAS.md#notebooks-from-creation-to-return) · approved Mac book design | Book creation sheet, curated symbols, Wada pairs, direct and nested browsing, book-first search, return paths and Book Info | Verify direct creation and review populated moves separately |
| [L21–L27](LIST_AND_CANVAS.md#density-previews-and-sorting-on-mac) · approved design | Standard and Compact rows, excerpts, dates, ordering, pins and preference retention | Test both densities before settling row sizes |
| [L28–L36](LIST_AND_CANVAS.md#selection-and-keyboard-on-mac) · approved design | Context menus, selection feedback, mixed pins, keyboard and command targets | MR1–MR3 remain paused. Batch filing requires separate safeguards |
| [S1–S12](LIST_AND_CANVAS.md#sticky-acceptance-tasks) · L19 detail | Approved Wada sticky design, mixed rows, filters, body focus and two-way conversion | Type and color persistence, scoped creation and PSC behavior |
| [Q1–Q7](LIST_AND_CANVAS.md#quick-sticky-on-mac) · approved design | Separate Mac window and configurable global shortcut while running, resume, float, finish and return | Verify independent drafts and complete independent save and recovery review |
| [T2–T11](DESIGN_DIRECTION.md#task-and-reminder-trial) | Unified Tasks destination, independent due dates and reminders, four repeat frequencies, navigation and missed-alert scenarios | Storage, calendar and alert delivery rules and PSC |

Model: GPT-6.3 Astra · Await owner release alongside the List trial. [E1–E6](WRITING_EXPERIENCE_RESEARCH.md#inline-menus-and-editing-follow-up) cover shared menu placement, edge handling, slash dismissal and return, paste choices, checkbox motion and selected strikethrough color. [E7–E10](WRITING_EXPERIENCE_RESEARCH.md#link-actions-and-selection-priorities) cover link menus, click and hover, compact labels, site identity and contextual formatting. Remove Link already exists. L4 uses the existing Wada colors.

- [ ] **T1 · Tasks and reminders.** Continue [D-011](DECISIONS.md#d-011-addendum--optional-task-due-dates) and the [existing experience study](DESIGN_DIRECTION.md#tasks-and-reminders-in-context). From a checkbox set or clear a deadline with optional time and independently add or remove a timed alert. Find the task in List, return to its exact line, complete and reopen it. Cover permission refusal, rescheduling, relaunch, time-zone changes and duplicate alerts across devices. Settle representation and PSC behavior before implementing shared storage.

### First Mac trial batch

Model: GPT-6 · Owner approved Batch 1 for local work only. Opus coordinates and reviews. Sonnet implements both assignments. The coordinator first reconciles local research and integrated app changes on a shared starting revision. Verify the placement map and recent toolbar, inspector and link work are present in the Batch 1 worktree. Check active ownership before assigning files. Preserve the paused recovery worktree.

| Owner | Usable outcome | Acceptance before integration |
|---|---|---|
| Mac List | Browse, distinguish and return to notes. L1–L3, L5–L6 and L21–L27. Include L10 return checks using existing destinations. Own the list, sidebar, inspector spacing and Mac app checks. | Compare both densities with 8 and 80 notes, duplicate titles and empty previews. Switch order, search, clear, quit and reopen. Verify pin order, selection, scroll and writing position. Record slow and fast single-note drags before and after. Limit changes to feedback and layout. |
| Inline editor | Select, format and follow links without overlapping menus. E1–E8 and E10 using existing editor and host capabilities. Own editor behavior and inline menu presentation. | Try both viewport edges, small scrolls, dismissal and return, right-click, link paste over selected text, cancel and Undo. Check checkbox motion, strike color and Reduce Motion. Preserve existing Remove Link. No new remote requests. |

**Deferred acceptance after both batches and explicit owner request.** Use one integrated synthetic build. In a narrow window find one of two identically named notes, edit a link, return to the list and verify the other note stayed untouched. Repeat with keyboard and VoiceOver. Capture the normal and narrow layouts. Record failures and unverified cases before the daily-use trial.

**Keep out of this release.** No placeholder controls for future features. Hold new file operations, command targeting and recovery, unreliable Created dates, external metadata lookup and storage changes. Next resolve durable book and sticky identity and color, then direct creation and conflict handling. Quick Sticky needs concurrent draft protection. Tasks need reminder delivery and PSC rules.

#### Assignment briefs for the coordinator

Model: GPT-6 · Opus reviews and sends one consolidated assignment to Sonnet. Sonnet owns all code including Settings and host integration in the dedicated Batch 1 worktree. Use local commits, source review, lightweight checks and regression coverage only. No builds, launches, walkthroughs, long suites, pushes, PRs, CI or merges until the owner requests the combined verification pass. Keep recovery paused. No format, bridge or dependency changes without approval.

- **A · Browse and organize.** Deliver the Mac List row above. Apply the [control map](LIST_AND_CANVAS.md#mac-control-placement), [creation and return cases](LIST_AND_CANVAS.md#creation-and-return) for existing actions and [visual checks](DESIGN_DESKTOP.md#mac-list-feedback-and-visual-acceptance). Include empty and filtered states, transient Undo dismissal and accessible alternatives. Stop at existing single-note filing behavior. Leave new container writes and selection command routing untouched.
- **B · Write and link.** Deliver the Inline editor row above. Include E9 and E11–E18 including the bundled site collection and the E19 default through Sonnet’s Settings integration where supported locally. Check [link display](WRITING_EXPERIENCE_RESEARCH.md#link-display-and-offline-icons) with custom text, a bare URL, offline fallback and an existing icon. Stop before external requests or changes to the saved destination. Keep unapproved controls out of the app.
- **Coordinator · Integrate and review.** Review host integration, Settings and shared checks. Own the final handoff. Establish whether the current host can pass the default display preference before assigning E19. If unsupported, defer the entire preference until approved. Review the source against both assignments and record all deferred checks for the combined evaluation. Keep independent safety review before merge.
- **C · Books and stickies, next wave.** After A lands and identity and storage are approved, use B1–B10 and S1–S12 with the creation matrix. Deliver creation, book symbols, Wada colors, filtering, conversion, filing, return and relaunch together. Require independent safety review. Add Q1–Q7 only after concurrent draft protection. Keep populated container changes separate.
- **D · Tasks, next wave.** After portable task identity, reminder representation and delivery defaults are approved, use [T1–T11](DESIGN_DIRECTION.md#task-and-reminder-trial). Deliver the checkbox-to-Tasks round trip, scheduling, recurrence, cancellation and recovery together. Coordinate shared list and editor changes after A and B. Verify PSC and alert delivery separately before making cross-device claims.

#### Batch 2 storage and sequencing

Model: GPT-6 · [Hybrid storage approved](DECISIONS.md#d-010-addendum--hybrid-storage-for-list). Use the latest reviewed Batch 1 revision as the starting point. Carry forward local design updates without replacing the implementation handoff. Opus coordinates and reviews. Sonnet implements C then D in one dedicated worktree. Keep the combined build deferred.

First compare existing folder roles, note identity, Markdown and PSC support with the approved direction. Resolve the exact write contract and safeguards before dependent edits. Verify duplicate names, moves, offline conflicts, old clients, interrupted writes and concurrent drafts in the review plan. Keep unrelated work moving. Separate source review from deferred live verification and independent safety checks.

### Mac List trial proposal

Model: GPT-6.3 Astra · [Daily use tasks and acceptance run](LIST_AND_CANVAS.md#mac-list-daily-use-trial). Use the first Mac trial batch above for current scope. Resolve book colors, creation, browsing and identity together in L4 and L7–L9. Verify capture and return in L10 throughout. Confirm sticky persistence and any storage changes separately. Independent safety review covers filing, recovery and container changes. The earlier brief below records the starting point.

### Next Mac evaluation build — List presentation and writing character

Model: GPT-6.2 Sol · Development brief for the owner’s evening target. Aim for one integrated synthetic evaluation build. Confirm the starting F7 revision with the owner sessions and use separate worktrees from that base. At review time `289e16c` contained the combined local list and palette changes. Preserve the separate Saved inset work and keep MR1–MR3 paused.

**Integration review.** The completed Saved inset is `26fa903`. A read-only merge preview against `289e16c` combines the Swift edits cleanly and flags competing insertions at the top of the handoff. Preserve both branch entries and the current research. Verify the integrated toolbar once with a narrow window, including count visibility and list collapse. The existing title check compares the entire Saved and Edited label frame, an assumption from the former fixed-width label. If it fails on the natural-width label, check the stable leading position and status readability. The list session owns changes to that check.

| Batch | Build and verify tonight | Separate work after this build |
|---|---|---|
| **Mac list presentation** | Use the [approved placements](LIST_AND_CANVAS.md#where-the-list-controls-go). Add View Options beside New Note. Use real available data for Date, Binder and ungrouped views, Title and Last Edited sorting, the location line and Last Edited in Note Info. Add **Show in Binder** and **Note Info** for a single note where the target is known. Check that changing presentation keeps search, the open note and selection. | Review Book rows and grouping on explicitly typed synthetic fixtures if production roles are unavailable. Persistent roles, empty books, filing with Move To, durable creation dates, standalone stickies and sync need their own contracts. |
| **Writing presets and link icons** | Compare the existing families in the [typography brief](WRITING_EXPERIENCE_RESEARCH.md#stronger-default-typography). Preview all four proposed looks with the same synthetic notes. Use the chosen comparison in the evaluation build if approved. In Live Preview, show a monochrome site favicon when supplied by existing local data or an evaluation fixture, with a globe fallback. Keep link labels, destinations and source text intact. | Superseded by D-039 for production icons. Use bundled local symbols. |

**Shared walkthrough.** In a wide and narrow Mac window, find two same-named notes in different binders, switch views and open Note Info. Verify the path and date are legible in light and dark. Use keyboard navigation and check accessibility labels. Open a long note title in each preset, inspect its text in source and Live Preview, and test an explicit typography override that matches the old default. Edit a hyperlink and copy its Markdown. Check both the favicon and fallback cases with synthetic data. Record which parts use real library data and which are previews. Use focused checks for each batch and one integrated pass.

**Ownership.** The list session owns the Mac list UI and shared Mac check changes. The writing session owns editor typography and link rendering. Coordinate any toolbar or editor-host changes with their owners before editing shared files. Use isolated builds and synthetic libraries. Keep required safety review and CI before merge.

## 2. Architecture

- Native WinUI 3 and Jetpack Compose/Material 3 shells; SwiftUI later. CodeMirror 6 is allowed only in the editor area (D-003), with Android host feasibility to validate. No Electron or custom motion runtime requirement.
- Shared Rust core owns note content and durable local writes. PSC owns provider transport, synchronization and generic coordination; integration belongs at the native host boundary. Use the actual pinned SDK and existing interfaces, never a competing sync engine.
- No mandatory server, Commonplace account or telemetry. No network in core/editor; provider communication is explicit and opt-in in the host. Local Markdown is authoritative. Use secure credential storage and keep private recovery/state outside the synced library.
- Current alpha storage, file and deletion contracts: [CORE_API.md](specs/CORE_API.md), D-006, D-014–D-021 and [PSC SDK](PSC_SDK.md). The active sync contract and acceptance evidence are reviewed with AL-4. No new schema or sync category implied.

## 3. File format

Follow the current core contract and decision log. Historical [vault layout, Markdown dialect, frontmatter and workspace metadata proposals](HISTORICAL_PLAN.md#3-file-format-specification-historical-broader-design) are retained for later review, not active implementation requirements.

## 4. Core API

[Current contract](specs/CORE_API.md). [Historical proposed extensions](HISTORICAL_PLAN.md#4-core-api-historical-proposed-extensions) require revalidation.

## 5. Editor bridge

The editor boundary stays local, vault-bounded and strictly secured. [Historical bridge proposal](HISTORICAL_PLAN.md#5-editor-bridge-contract-historical-proposal-revalidate-before-richer-editor-work) is not a current API. Validate against the approved writing design before implementation.

## 6. Design guidelines

Consolidated agent-facing summaries: [design direction](DESIGN_DIRECTION.md), [desktop](DESIGN_DESKTOP.md), [mobile](DESIGN_MOBILE.md). This section and [DECISIONS.md](DECISIONS.md) remain the authority; the summaries must not contradict them.

- **Follow each platform's design guidelines:** Apple Human Interface Guidelines on macOS; Fluent 2 and Windows design guidelines on Windows; Material 3 on Android.
- **Standard values only:**
  - Use native UI spacing, fonts (SF Pro / Segoe UI Variable / Android system), colors and control sizes. Document typography is separately customizable per §0.1; approved app-specific tokens remain centralized.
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
- **Motion:** prefer native system animations, keep interactions interruptible and respect reduced motion. Tactile design and Motion-UI behavior are references, not a requirement to import a custom runtime.
- **Accessibility:** every control has a label, full keyboard navigation, VoiceOver/Narrator tested on the main flows, minimum contrast from system colors.
- **Mockups:** before each UI phase, the agent produces a short screen list and low-fidelity mockups for owner approval (tasks 3.0 and 5.0).

---

## 7. Quality and guardrails

| Guardrail | How |
|---|---|
| Formatting and lint | Rust: `cargo fmt` + `clippy -D warnings`. Editor: Prettier + ESLint (strict TypeScript). Swift: `swift-format`. C#: `dotnet format` + analyzers as errors. |
| Tests | Rust: unit tests and property tests (round-trip, conflicts) on the fixture vaults. Editor: Vitest plus Playwright tests in a real browser. Apps: XCTest/XCUITest on Mac, MSTest + UI smoke test on Windows. How much to test: [AGENTS.md](../AGENTS.md#testing). |
| CI | One run per PR on the parts it touches, and a full run before a release ([AGENTS.md](../AGENTS.md#testing), D-135). Core on Windows and Linux, dependencies, editor, Windows, Mac, and Android on API 31 and 37 emulators. |
| Data-safety suite | Required tests: never lose or rewrite unknown content; conflict instead of overwrite; behavior when power is lost mid-save; mass-delete protection; behavior with cloud placeholder files. |
| Performance budgets | With a 10,000-note fixture vault: cold index under 10 s; search under 100 ms; opening a note under 100 ms; no dropped frames while typing. Budgets are defined in `docs/specs/PERFORMANCE.md` and checked by benchmark tests. |
| Dependencies | Only explicitly approved dependencies, with pinned versions and recorded license checks. §8 links historical candidates, not blanket approval; additions require owner approval. |
| Licenses | `docs/LICENSES.md` inventory. `cargo-deny` and npm license checks run in CI. |
| Security | No core/editor network access, a strict editor CSP, vault-bounded file serving, opt-in PSC provider transport in the host, secure credential storage and no secrets in the repository. |
| Review | The author checks the PR against the task. Level 3 changes also get one independent review ([AGENTS.md](../AGENTS.md#testing)). |
| Versioning | SemVer `0.x` before 1.0. Public version and release timing remain open. File-format changes need a migration plan. |

## 8. Dependencies

Current manifests, lockfiles, [license inventory](LICENSES.md), [PSC SDK](PSC_SDK.md) and accepted decisions govern actual pins. [Historical candidates](HISTORICAL_PLAN.md#8-dependency-reference-historical-candidates-verify-current-approved-pins) are not blanket approvals. Research maintained alternatives and review licenses before adding a dependency.

## 9. AI development workflow

How to work is in [AGENTS.md](../AGENTS.md). Who does what is in [AI_USAGE_POLICY.md](../AI_USAGE_POLICY.md). Codex owns W1 and design-heavy work, and Sonnet owns AL-5. Test early on real Windows and Android devices; Android Studio, local emulators and system virtualization changes are not required. A design review authorizes only the approved slice.

## 10. Historical backlog

[Original task list and acceptance ideas](HISTORICAL_PLAN.md#10-step-by-step-task-list-post-alpha-historical-baseline) — no active assignments. Reuse relevant work; do not restart the Mac-first plan.

## 11. Open decisions

See the open questions in [desktop design](DESKTOP_DESIGN_RESEARCH.md) and [writing experience](WRITING_EXPERIENCE_RESEARCH.md). Commercial model, release and automatic-update research remain separate ([research brief](OPUS_RESEARCH_BRIEF.md)).
