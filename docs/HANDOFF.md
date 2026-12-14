# Handoff

**M1, 2026-12-14 · `claude/m1-macos-foundation` · Model: GPT-6.**
The native [Mac app](../apps/macos/README.md) is ready for [owner checks](testing/MAC_M1_CHECKLIST.md)
with synthetic notes. Local Apple Silicon build using Swift 6.4.2, SDK 26.5 and the
universal Rust core. Core fmt, Clippy and 60 tests passed on macOS. Strict Swift
formatting and direct Swift compilation passed. Isolated native probes exercised
editing, undo/redo, switching, recovery, conflicts, delete/restore, large notes and
mixed breaks. [PR #16 CI on 1fc25ae](https://github.com/INFORMATION89/Commonplace/actions/runs/49352903663)
passed the five non-Mac jobs and Mac core tests. Xcode could not link the
test bundle. Added the missing library search path to project.yml. Verified
Debug and Release paths in the generated project and reproduced the failure
then linked both architectures locally. Full Xcode and XCTest on the corrected
head still need CI. Check the PR before merge. Independent safety
review and owner acceptance remain required. The preview is ad-hoc signed and
unsandboxed. Very large edits still run on the main thread.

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
2. [PSC #94](https://github.com/INFORMATION89/Personal-Systems-Coordinator/pull/94)
   preserves the last shared state across reconnect. It awaits review and merge.
   Commonplace still uses 1107ca2 on AL-4. Follow the pin and Pixel checklist on
   `claude/al-5-beta-prep` after approval. Windows device acceptance is deferred.
3. Follow D-051 on `claude/dazzling-galileo-7fiamy` for the temporary Mac priority.
   [W1 #15](https://github.com/INFORMATION89/Commonplace/pull/15) builds on
   [#14](https://github.com/INFORMATION89/Commonplace/pull/14). Keep practice
   notes isolated until Batch 1 and the minimal host contract are approved for M2.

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
