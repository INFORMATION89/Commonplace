# Handoff

Updated 2026-12-12. Plan: parallel reliability (AL-1–AL-5) and product delivery in [development plan](DEVELOPMENT_PLAN.md) (D-014, D-036), not the old Mac-first sequence. Confirmed design directions and unresolved proposals are in [desktop](DESKTOP_DESIGN_RESEARCH.md) and [writing](WRITING_EXPERIENCE_RESEARCH.md) research (PR #9 merged); they do not authorize implementation. The active plan and D-031–D-033 reconcile those documents.

## Agent rules tightened · 2026-12-19 · Model: SubQ Savant 1.4 Free

Rewrote `AGENTS.md` for shorter, higher-signal AI coding: read-first list with document precedence, workflow rules (real product, no vibe coding, bounded research, no hard-coding, risk-proportional verification, approved batches, ask-before rules), non-negotiables, design rules and definition of done. No policy change; same constraints, less prose.

## Design consolidation · 2026-12-19 · Model: SubQ Savant 1.4 Free

Consolidated the UI/UX research into [design direction](DESIGN_DIRECTION.md) (principles, typography, motion, research index), [desktop](DESIGN_DESKTOP.md) and [mobile](DESIGN_MOBILE.md) design docs. Catalogued the owner's 39-pin Notes App Design Pinterest board in `docs/design/inspiration/` as compressed reference copies; full-size originals can stay in Drive. Added a Design rules section to `AGENTS.md` and an Android design pointer in `apps/android/AGENTS.md`. Archived `PREPLAN.md` as not in active use. Documentation only: no product, format, dependency or code change.

## Platform branch audit · 2026-12-18 · Model: SubQ Savant 1.4 Free

Audit of local branches and `origin` refs. `origin/main` is `badcaf2` (2026-12-12); a fetch on 2026-12-18 confirmed it and added `docs/android-product-plan`. Keep the workstreams below. The local, fully merged `claude/al-1-al-2-windows-local-notes` was deleted earlier; nine merged or patch-equivalent `origin` branches were purged after owner approval, and remote-tracking refs were pruned. 20 `origin` branches remain including `main`.

- **Android:** `codex/android-a2` is active with 22 uncommitted status entries (26 files) at `3a2eae0`; commit them in that session before any cleanup. `codex/android-list-l1` (`68e11bd`) awaits review. Keep `codex/android-a1` as the base and `codex/android-research` for planning, plus remote `docs/w1-android-trial`.
- **macOS:** keep `claude/m1-macos-foundation`, the M2 branches `claude/m2-mac-writing-app`, `claude/m2-mac-shell-339c6e`, `claude/m2-editor-batch4`, and integration `opus/m2-merge`. The local duplicate `claude/m2-editor-4e1a06` (same tip as `m2-mac-writing-app`) was deleted.
- **Windows:** AL-1/AL-2 are merged in `main`; `codex/cross-platform-line-endings` is the only unmerged Windows-specific branch.
- **Shared/reliability:** keep AL-4 (`claude/al-4-psc-sync`, `codex/al-4-acceptance-audit`, `claude/vigilant-ritchie-63vhxg`), AL-5 (`claude/al-5-beta-prep`), W1 (`codex/w1-writing`, `codex/w1-recovery`, `codex/writing-editor-proposal`), E1 (`claude/e1-everyday-notes`) and the planning branches.
- **Purged on 2026-12-18 with owner approval:** `ccr-46acdf69-sgozb9`, `chatgpt/windows-android-sync-alpha`, `claude/al-1-al-2-windows-local-notes`, `claude/al-3-1-android-storage`, `design/desktop-direction-research`, `docs/reconcile-product-plan-2026-12-08` and `planning/licensing-editor-updates` (already merged into `origin/main`), plus `docs/human-first-ai-product-philosophy` and `research/preliminary` (patch-equivalent content already in `main`, checked before deletion).

## Shared editor data-loss warning · 2026-12-18 · Model: GPT-6

A2 reported corruption after first-save ID insertion. Reserve the separator fix in
`editor/src/markdown.mjs` and its regression in `editor/test/library.cjs` for
`codex/android-a2`. Coordinate with the editor owner before parallel edits.
The affected sources match across `3a2eae0`, `aff46b4` and `49063bb`.

Independent synthetic Node check on `3a2eae0` using the installed CodeMirror
packages and unmodified editor modules. Type one character at the end, prepend
three LF-terminated ID lines using a non-history transaction and `endingsAt`,
then serialize immediately after each command. Single-line, mixed-ending and
LF bodies each matched exactly on insertion. Undo produced three literal
`undefined` strings in each case. Redo matched in this sequence. A save between
Undo and Redo could persist corrupted text. This check did not write a note.

History restores the pre-insertion array of separators after the document has
gained lines. Existing tests check an ID prefix after Undo and CRLF before Undo.
Require complete byte comparisons after each history step, including a mixed
body, delayed save and another edit. Recheck the fix independently before merge.
Never mask the mismatch by defaulting all missing separators to LF.

## List and Canvas · 2026-12-18 · Model: GPT-6

The owner confirmed both experiences on Android and desktop. The [L1 brief](ANDROID_LIST_L1.md) reserves the list screen and a dedicated test for a separate Android session based on A1. A2 retains the navigation shell, session and store. The
[comparison and list brief](LIST_AND_CANVAS.md) identifies a list-only improvement
for separate ownership while A2 proceeds. Pin actions touch the active A2 session
and store files. Coordinate before editing them. No Home rollout or new coding
session started.

## Android Home · 2026-12-18 · Model: GPT-6

[Mobile Home comparison](ANDROID_HOME.md) proposes a readable view into a shared
arrangement, named jumps and explicit placement. No implementation approval.
Next design questions are direct opening versus selection and where quick capture lands.
Keep this work separate from A2.

## Android writing research · 2026-12-18 · Model: GPT-6

[A2 brief](ANDROID_A2.md) compares the A1 checkpoint `3a2eae0` with M2 `49063bb`.
A1 reports local verification and awaits independent review. This branch contains
research only. The owner approved A2 and AndroidX WebKit for the existing A1 session. A2 has started from `3a2eae0`.
For `codex/android-a2`, reserve `editor/src/main.mjs`, `editor/src/host.mjs` and
`editor/build.mjs` for the minimal Android transport and packaging changes.
All three match `aff46b4` and `49063bb` at coordination time. No pending changes
in the editor or integration worktrees at this check. Keep the existing behavior,
avoid importing unrelated batches and seek approval for any new bridge calls. Test late saves, renderer loss, keyboard insets
and native slash dismissal. The [modern Android follow-up](ANDROID_A2_MODERN.md)
prioritizes Android 15–18 without changing the minimum SDK or CI. An isolated
editor check found Enter can invoke a command after a native-only dismissal.
Verify title focus and dismissal on device. No API, app, editor or PSC changes here.

## Android research · 2026-12-18 · Model: GPT-6

[Mobile comparisons and Android proposals](ANDROID_RESEARCH.md) reconcile M2 through
`042dc66` with the older main checkout. The [A1 coding brief](ANDROID_A1.md) uses that M2 base for a separate
Android worktree. The owner approved A1 including dependency upgrades. The A1 session records build verification in its own branch.
The phone swipe interaction and blur over the editor remain unverified.
The [workflow proposals](ANDROID_RESEARCH.md#where-commonplace-can-improve-the-mobile-workflow)
start with distinguishing duplicate titles and keeping search context as results change.
This branch contains documentation only. Existing safety and review gates remain in force.

## Done

**AL-3.1, Android storage foundation and minimal app** (PR #11 merged with owner approval, commit `135e8e4`; [PR CI](https://github.com/INFORMATION89/Commonplace/actions/runs/48011223786) and [merge CI](https://github.com/INFORMATION89/Commonplace/actions/runs/48012960304) passed):

- Core: Recently Deleted and never-replace rename on Android (D-019, D-020).
- Android app: notes list, plain editor with autosave, Recently Deleted
  ([build and install](../apps/android/README.md), D-021).
- Passed on a Pixel 7 (Android 17 **beta**): the core's own tests and the app's 17
  instrumented tests. API 26 and API 37 emulator tests and the backup check run in
  CI; see the pull request's checks for their result.
- [Owner checklist](testing/AL-3_OWNER_CHECKLIST.md): owner physical-device
  acceptance done on the Pixel 7, 2026-12-08, with no feedback.
- PSC Android package loads ([PSC_SDK.md](PSC_SDK.md)), which completes AL-1.

**AL-2** (Windows app and shared core) was merged into `main` with owner approval
(PR #10, merge commit `0db127b`). The owner tested its
[checklist](testing/AL-2_OWNER_CHECKLIST.md) on Windows. Decisions D-015 to D-018.

## Next

1. AL-4 (PSC sync) is in [PR #13](https://github.com/INFORMATION89/Commonplace/pull/13). Follow its sync contract, acceptance evidence and outstanding review gates on that branch; do not infer acceptance from this document.
2. Sonnet/Opus: authorized independent AL-5 stabilization and targeted PSC work on separate reviewed branches. AL-4 draft #13 has green code CI (49042166147); Pixel and Windows physical acceptance and merge remain pending. Returning-note cause remains unverified; reproduce before changing logic.
3. Codex: W1 product work on the existing [proposal branch](https://github.com/INFORMATION89/Commonplace/tree/codex/writing-editor-proposal). Screen mockup is not a working editor. Preserve two editable views; after screen approval build the synthetic-note offline Mac harness, then Android feasibility. Do not modify PSC or overlap AL-5. Later slices follow the active roadmap.

## What AL-4 must settle about deleting

- Recently Deleted is local. Decide what deleting on one device does on the
  other, and make sure a remote deletion is recoverable.
- A restore can meet a note that sync brought back to the same name. Today that
  reports a conflict and keeps both.
- Delete, restore and purge are writes: they must be coordinated like saves.
- A permanent delete only removes the local copy; the provider may keep history.

## Carried to AL-5

Review nits:

- Keystrokes may be ignored while the session is busy. No saved text is lost.
- A crash during permanent delete can leave the bytes in State/recovered. This errs toward keeping data.
- The backup check has no positive control and only simulates device transfer. NOTE: AL-4 will fix this one.
- Accessibility checks are outstanding: TalkBack, large fonts, dark theme and rotation.
- Platform checks are outstanding: only beta hardware tested so far, and CRLF line breaks typed in become LF.
- Autosave has no maximum wait.
- A new note is not focused and shows its id block.
- Recovery copies are not visible in the UI.

## Future considerations (not current requirements)

Owner ideas from 2026-12-07, to research later. Not scheduled; do not build
without a decision.

- **In-app Trash with recovery.** Android now has Recently Deleted (D-019);
  Windows still uses the Recycle Bin. Research how other apps handle expiry and
  whether a visible trash folder is wanted.
- **User-selectable note storage location.** Today the location is fixed
  ([D-016](DECISIONS.md)). A chosen folder, including a cloud-drive one (D-005),
  needs safe handling of outside writers first.

## Known limits and risks

- No sync, search, images, formatting preview or folders in the UI. Notes in
  subfolders are listed by name only.
- The editor shows the `id:` block at the top of a note.
- A small window remains against outside writers: a change made between the
  core's last check and the file replace is overwritten. Accepted for the alpha
  because the library is app-private, the app is single-instance, and AL-4 wraps
  `NoteStore.Write` in `ManagedFileCoordinator.WithAccess`.
- A note without an `id:` that is renamed outside the app gets a new identity for
  the session.
- If Windows shuts down within a second of typing, that last bit may not be
  saved.
- A failed save is retried when you type, press Ctrl+S, switch notes or return
  to the window, not on a timer.
- Files that are not UTF-8 text are listed but cannot be opened or deleted in
  the app.
- Undo history resets when the `id:` block is first added to an existing note.
- Conflict copies are named with UTC time.
- Android: uninstalling the app deletes every note. No export yet.
- Android: line breaks typed into a file that uses Windows line breaks are the
  short kind; existing ones are never changed.
- Android: autosave waits for a pause in typing. Leaving the app saves at once.
- Android: recovery copies made when a save fails are not shown in the app.
- Android: a very large note may be slow in the plain text field.
- A crash at the last step of a delete or restore can leave a note in both places;
  nothing is overwritten.

## Not verified

- Android: TalkBack, large fonts, dark theme, rotation, a real phone-to-phone
  transfer, a stable (non-beta) Android on real hardware.
- The "recovery copy failed" message when closing after a failed save. An
  automated test covers it; it still has no manual owner test (carried over from
  AL-2).

- Light theme and high-contrast mode.
- Screen reader (Narrator).
- Keyboard-only use (not recorded).
- arm64: CI compiles it, but it was not built locally or run on arm64 hardware.
- A second PC, and any device sync or provider.

## Standing notes

- Documentation review: PR #12 reserves D-031–D-034 for writing, desktop, workflow and attribution; AL-4 PR #13 uses D-022–D-030. Reconcile overlapping implementation status/contract notes on whichever branch lands second; do not overwrite AL-4 evidence. See [historical plan](HISTORICAL_PLAN.md) for the archived backlog.

- Use synthetic notes and the existing PSC test resources. No merge, paid service
  or publication without owner approval.
- PR #5 (separate licensing/update research) remains open; relevant hypotheses are already documented. Review/resolve it separately without replacing D-014 or approving pricing. This documentation reconciliation does not merge it.
