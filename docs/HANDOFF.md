# Handoff

Updated 2026-12-12. Plan: parallel reliability (AL-1–AL-5) and product delivery in [development plan](DEVELOPMENT_PLAN.md) (D-014, D-036), not the old Mac-first sequence. Confirmed design directions and unresolved proposals are in [desktop](DESKTOP_DESIGN_RESEARCH.md) and [writing](WRITING_EXPERIENCE_RESEARCH.md) research (PR #9 merged); they do not authorize implementation. The active plan and D-031–D-033 reconcile those documents.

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
3. Codex: W1 product work; retain the [proposal and acceptance criteria](https://github.com/INFORMATION89/Commonplace/blob/codex/writing-editor-proposal/docs/WRITING_EXPERIENCE_RESEARCH.md#w1-screen-proposal-for-owner-approval). The owner approved the Mac preview's resizing behavior on 2026-12-12, as reported by Codex. Android integration is the next checkpoint; use the existing editor and two editable views. Do not modify PSC or overlap AL-5. Later slices follow the active roadmap.

### W1 — Android trial (2026-12-12)

- Use the approved responsive Mac preview as the layout baseline, not a finalized visual identity. Reuse the editor bundle inside the existing Android native shell; no separate editor or new platform application.
- Verify touch selection, formatting-control placement, software keyboard and IME behavior, scrolling, viewport resizing, accessibility and writing comfort. Keep the selection and controls usable above the keyboard; preserve source text, undo history and existing save/conflict safeguards.
- Use synthetic notes, focused behavior checks and existing Android infrastructure. Prepare an installable APK for owner feedback on Pixel; report the build revision and remaining limitations. The owner will evaluate typography, document spacing, colors and formatting controls in the working editor. Keep these adjustable; no new presentation format, dependency, infrastructure expansion or PSC work is authorized.
- Status: responsive resizing approval is recorded from the owner's relayed Codex report. The local preview and its evidence have not been independently inspected here; Android device acceptance remains pending. Do not treat this as approval of W1 completion, AL-4/AL-5 acceptance, a merge or release.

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
