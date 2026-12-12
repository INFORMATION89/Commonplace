# Handoff

Updated 2026-12-12. Plan: AL-1–AL-5 in [development plan](DEVELOPMENT_PLAN.md)
(D-014), not the old Mac-first sequence. Confirmed design directions and unresolved proposals are in [desktop](DESKTOP_DESIGN_RESEARCH.md) and [writing](WRITING_EXPERIENCE_RESEARCH.md) research (PR #9 merged); they do not authorize implementation. The active plan and D-031–D-033 reconcile those documents.

## Done

**AL-1 and AL-3 are closed, with their acceptance met.**

**AL-3.1, Android storage foundation and minimal app**, merged into `main` on
2026-12-08 (PR #11, merge commit `135e8e4`). Final CI run `48011223786`: all 5
checks green.

- Core: Recently Deleted and never-replace rename on Android (D-019, D-020).
- Android app: notes list, plain editor with autosave, Recently Deleted
  ([build and install](../apps/android/README.md), D-021).
- Passed on a Pixel 7 (Android 17 **beta**): the core's own tests and the app's 17
  instrumented tests. In CI the 17 tests and the backup check passed on API 26 and
  API 37 emulators.
- CI problems found and fixed on the way:
  - The runner's command-line tools (12.x) created the API 37 emulator with
    `target=android-0`, which crashed Android's own graphics process. CI now
    downloads a pinned newer version and checks the target.
  - API 26 names its local backup transport differently.
  - The backup check counted a lone `0` from a one-file search as a leak.
- [Owner checklist](testing/AL-3_OWNER_CHECKLIST.md): owner physical-device
  acceptance done on the Pixel 7, 2026-12-08, with no feedback.
- PSC Android package loads ([PSC_SDK.md](PSC_SDK.md)), which completes AL-1.

**AL-2** (Windows app and shared core) was merged into `main` with owner approval
(PR #10, merge commit `0db127b`). The owner tested its
[checklist](testing/AL-2_OWNER_CHECKLIST.md) on Windows. Decisions D-015 to D-018.

## Next

AL-4 (PSC sync), on branch `claude/al-4-psc-sync`, following [the sync
contract](specs/SYNC_CONTRACT.md). Not merged.

- Done: sync in both apps, folder-route tests, D-022 to D-030, [parity table](specs/SYNC_CONTRACT.md),
  [owner checklist](testing/AL-4_OWNER_CHECKLIST.md) (A: Pixel now, B: Windows later),
  [evidence](testing/AL-4_EVIDENCE.md). Docs from PR #12 are merged in (D-031 to D-034).
- Notes sync between the owner's PC and Pixel through real GitHub. Gate B passed.
- Deleted note that came back (build 3996d51): **cause not established**. A
  simulated PSC run could not reproduce it. The only reproduced case (delete
  before the first sync after reconnecting) is held by D-030, not yet checked live.
- CI, two runs in the last batch. Run 49032449492 (head ab23764) failed before any test:
  Maven Central answered "429 Too Many Requests" while building the PSC package (outside
  our control). Run 49034058429 (same head): Windows, both core jobs and licences green;
  Android 74/74 tests passed on API 26 and 37, with no ScreenTest failure and the lock screen
  reported gone ("Lock screen reports left: 0"). Only the API 26 backup check fails: the
  "file nothing holds back" control sees 0 stored files. On API 26 neither
  /data/data/com.android.localtransport (does not exist) nor /cache/backup (empty) holds
  anything, although bmgr reported Success. API 37 passes fully. Cause NOT established.
  Next (Opus approved two more CI runs, only for this check): run 1 collects the new failure
  output (dumpsys backup, and a search of /data and /cache for the marker). Diagnose from that
  log before changing anything. Hypotheses: the transport stores under /data/cache/backup;
  it needs `bmgr init <transport>` first; the full backup is skipped on API 26 (look for
  "skipped" or "Ever backed up" in dumpsys backup). Run 2 verifies the fix. Keep the check
  strict on both APIs; do not skip or weaken it.
- Owner decision pending: whether to do the optional revocation test (part A step 8 of
  docs/testing/AL-4_OWNER_CHECKLIST.md); B1 and B5 depend on it.
- PR #13 stays a draft; not merged. PSC pin 1107ca2 unchanged. The C# and Kotlin tests
  compile only in CI.
- D-024 is accepted for the private alpha only; replacing it is an AL-5 release blocker
  and needs the owner's approval of a new PSC dependency.
- Risks: no Windows hardware checks since D-030; revoked credential, D-030 live and
  Stop wording unchecked on devices.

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
- The backup check only simulates device transfer. (AL-4 added the positive
  control; its first CI run is still to come.)
- Accessibility checks are outstanding: TalkBack, large fonts, dark theme and rotation.
- Platform checks are outstanding: only beta hardware tested so far, and CRLF line breaks typed in become LF.
- Autosave has no maximum wait.
- A new note is not focused and shows its id block.
- Recovery copies are not visible in the UI.

From AL-4:

- PSC: check certificates the Android way (`rustls-platform-verifier`), then
  remove `TrustedRoots` (D-024, [PSC_SDK.md](PSC_SDK.md)).
- PSC: `disconnect_route` drops `common_base` and `local_index`, so an unsent
  delete comes back after reconnecting (D-025 works around it).
- A network lost mid-sync shows the storage message (D-029). Improve our wording,
  and fix the cause in PSC (report `HttpError::Failed` as a network error).
- A double press on "Sync now" can stop the sync, because the same button
  becomes Stop. Stopping is safe, so it is not urgent.
- The Windows app builds with .NET 8, which Microsoft stopped supporting on
  2026-11-10. Moving to a supported .NET needs its own change.
- Joining an empty repository shows a general storage error, not "set up your
  first device first".
- PSC: every sync commits a device status record even when nothing changed, so
  the repository history grows with each press of "Sync now".
- PSC: conflict records are never cleared (no "resolved" call), so the apps work
  out for themselves which conflicts are still waiting.
- A note removed by sync is kept only in PSC's private recovery folder, which the
  apps do not show.

AL-4 risks:

- Which conflicts still wait is worked out by the apps, because PSC never clears
  its records ([PSC_SDK.md](PSC_SDK.md)). Any doubt lists the conflict again
  (D-026), so a decided one can reappear after its copy is edited or removed.
- Phone-to-phone transfer: **unverified** unless the CI backup check shows its
  positive control catching a file. A "NOT PROVEN" warning (it names the API
  level) is not a pass. API 26 does not run that part.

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

- Deleting or renaming a note in File Explorer after connecting, before the first
  sync, can bring it back: the apps cannot hold that (D-030).
- A note deleted while disconnected comes back after reconnecting.
- In the owner's run a deleted test note was back on the Pixel twice. The second
  time fits D-030. How it came back the first time (between 16:01 and 16:06) is
  not established (`docs/testing/AL-4_EVIDENCE.md`).
- A PC sync has said it was stopped when nothing asked it to (three times, old
  build, nothing changed, the next try worked). Cause unknown
  (`docs/testing/AL-4_EVIDENCE.md`).
- If a restored note is then removed from GitHub by hand within
  about a day of its first deletion, every device moves its copy to PSC's
  recovery folder. Nothing is lost. Recorded as a PSC follow-up.
- If the network drops during a sync, the app may say it could not read or write
  on this device. Notes are safe; sync again (D-029).
- Deleting or renaming a new conflict copy outside the app, before the second
  sync, leaves it on the other device (D-027).
- Stop and the time limit do not interrupt the final upload; both apps say it
  will finish first (D-028).
- PSC's Android GitHub route had never made a real TLS connection before AL-4.
  Treat other untried PSC paths with the same care.
- No search, images, formatting preview or folders in the UI. Notes in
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

- See [historical plan](HISTORICAL_PLAN.md) for the archived backlog. D-022–D-030 are AL-4; D-031–D-034 come from the docs reconciliation (PR #12).
- Use synthetic notes and the existing PSC test resources. No merge, paid service
  or publication without owner approval.
- PR #5 (separate licensing/update research) remains open; relevant hypotheses are already documented. Review/resolve it separately without replacing D-014 or approving pricing. This documentation reconciliation does not merge it.
