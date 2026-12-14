# Handoff

Updated 2026-12-13. Plan: parallel reliability (AL-1–AL-5) and product delivery in [development plan](DEVELOPMENT_PLAN.md) (D-014, D-036), not the old Mac-first sequence. Confirmed design directions and unresolved proposals are in [desktop](DESKTOP_DESIGN_RESEARCH.md) and [writing](WRITING_EXPERIENCE_RESEARCH.md) research (PR #9 merged); they do not authorize implementation. The active plan and D-031–D-033 reconcile those documents.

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
3. Codex: W1 feasibility preview is reported built for Mac and Android; continue the bounded owner-authorized W1 Batch 1. See D-037–D-044 and [writing research](WRITING_EXPERIENCE_RESEARCH.md). Do not modify PSC or overlap AL-5.

### W1 Batch 1 reconstructed preview (2026-12-14)

Model: GPT-6

The owner authorized reconstruction of the unavailable 7bd021e baseline, then approved the five CodeMirror 6 packages and build-only esbuild subject to review. D-037–D-044 otherwise remain in force. The Mac and emulator evidence below applies only to the former prototype.

- Recover [implementation 43307c8](https://github.com/INFORMATION89/Commonplace/commit/43307c8f6fc6fa0ae0f56e7c8363bc98e27009ff) on codex/w1-writing, based on PR #14 at 89c5544. cab77d4 remains on codex/w1-recovery. See the [build instructions and owner checklist](../editor/README.md), [isolated Android host](../apps/android/w1/README.md) and [license inventory](LICENSES.md).
- One synthetic CodeMirror document supports visual Markdown, secondary source, shared undo, list editing, selection and manual controls, slash search, responsive columns and light/dark tokens. The desktop caret uses CodeMirror drawing and browser animation. Touch and reduced motion use native behavior. There is no persistence, real-note access or PSC integration.
- A clean GitHub clone passed npm ci --ignore-scripts, npm audit (zero known vulnerabilities), syntax lint, 16 Node tests and both scripted Chromium checks. Coverage includes mixed line endings and metadata, deletion, formatting, source and undo, simulated Japanese composition, touch and resizing. SDK 37.0 with build-tools 36.0.0 verified APK v2/v3 signing, no declared permissions and identical embedded HTML. Java reported obsolete source/target and deprecated API warnings. Clean rebuilds matched both outputs on this host with the same local debug key.
- Browser HTML SHA-256 `e4dad57853024045f5d8fbbd446706b87cbd0a3ee008ade3806a30e633e94161`. Debug APK SHA-256 `50027e58186f06daa2673fe2a1eff22e1221d17926111d2a43f122c107eb83b3`. A different signing key changes the APK hash.
- Next evaluate the preview with synthetic content. No Mac, Android emulator or physical device run here. Native IME, selection handles, keyboard insets, TalkBack, complex nested marker boundaries and exact resize parity remain unverified. Chromium checks loaded the built HTML in memory because local file navigation was blocked by browser policy. Full CI and owner acceptance remain outstanding. No release, merge or Batch 2 authorization.

### W1 — design and Android checkpoint (2026-12-13)

- Owner approved responsive Mac resizing on 2026-12-12. Codex reports an installable isolated Android sample APK at revision `7bd021e` with edits reset on close. Reported emulator checks: Gboard typing, long-press selection, toolbar above keyboard, source switching, scrolling and rotation; lint and seven editor tests passed. Local build and evidence not independently inspected; physical acceptance, TalkBack and non-Latin input not verified.
- Owner feedback: avoid paragraph-wide Markdown revelation and prominent Live Preview/Source switching. Session 01 approves continuous visual Markdown, secondary source action and exploration of a smooth animated caret. Preserve responsive layout approval.
- Session 02: owner approved contextual Markdown transformation and style continuation, smart structural editing, and smooth nearby caret movement with immediate distant repositioning (D-038).
- Session 03: owner approved desktop contextual controls with manual access, adaptive but predictable actions, both configurable mobile placements, contextual slash activation and subtle coordinated control motion (D-039).
- Session 04: owner approved editable/reusable presets, full collection/page inheritance, both section and paragraph overrides, curated/installed/imported font sources, quick plus advanced controls, and synchronization of all Commonplace appearance preferences (D-040). Font binaries, format, anchors and synchronization implementation remain undecided.
- Session 05: owner approved adaptive centered width, collapsing document title, editable density presets, automatic margins, contextual wide content and optional metadata. Explore collapsing metadata with title, breadcrumbs, last saved time and possible sync status (D-041); details remain open. Quiet added as research reference.
- Session 06: owner approved Wada plus custom palettes, all three color treatments, independent application/document colors with inheritance, derived dark appearance with manual refinement, optional decoration and composable focus. Explore automatic diverse document palette assignment based on title or another attribute (D-042); algorithm and rename behavior remain open.
- Session 07: owner approved stable document-based palette assignment with regenerate/manual override and requested inferred-title-driven color selection; exact reconciliation/algorithm remains open. Adaptive navigation and input, native appearance panels, and adaptive compact metadata approved (D-043).
- Sessions 01–07 are consolidated in [writing design](WRITING_EXPERIENCE_RESEARCH.md#consolidated-writing-design). Owner approved W1 Batch 1 on 2026-12-13 (D-044): implement the bounded editor redesign and deliver a working Mac harness and isolated Android APK with synthetic notes. Batch 2 and later work remain unauthorized. Device builds validate approved designs rather than substitute for design decisions. Keep AL-4/AL-5 and all safety/release gates unchanged.

Model: GPT-6.2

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
