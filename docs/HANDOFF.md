# Handoff

Updated 2026-12-14. Plan: parallel reliability (AL-1–AL-5) and product delivery in [development plan](DEVELOPMENT_PLAN.md) (D-014, D-036), not the old Mac-first sequence. Confirmed design directions and unresolved proposals are in [desktop](DESKTOP_DESIGN_RESEARCH.md) and [writing](WRITING_EXPERIENCE_RESEARCH.md) research (PR #9 merged); they do not authorize implementation. The active plan and D-031–D-033 reconcile those documents.

## Current state (2026-12-14; read this first)

**AL-4 and AL-5 are NOT accepted.** Physical tests are pending (see [Pixel checks](testing/PIXEL_ACCEPTANCE.md); [Windows checks](testing/WINDOWS_DEFERRED.md) are all deferred, no Windows machine yet).

- **Open PRs.** Commonplace: [#13](https://github.com/INFORMATION89/Commonplace/pull/13) AL-4 sync (draft, owner merge needed); [#14](https://github.com/INFORMATION89/Commonplace/pull/14) W1 Android trial record (Codex); [#15](https://github.com/INFORMATION89/Commonplace/pull/15) W1 Batch 1 (Codex, based on #14). PSC: [#94](https://github.com/INFORMATION89/Personal-Systems-Coordinator/pull/94) AL-5 sync safety (draft, Opus review, owner merge), [#92](https://github.com/INFORMATION89/Personal-Systems-Coordinator/pull/92) CI robustness (draft). AL-5 work sits on branch `claude/al-5-beta-prep` with no PR yet. E1 (note list and search) is on `claude/e1-everyday-notes`, from `main`; its UI waits for the owner's mockup approval.
- **Latest CI for AL-5:** run [49052905090](https://github.com/INFORMATION89/Commonplace/actions/runs/49052905090) on `43f6c53`: licences, Core (Ubuntu and Windows), Windows app and Android API 26 and 37 all green. Later commits on the branch are documents only, unless the newest run says otherwise.
- **.NET 10 (D-045):** Opus reviewed the migration and found it sound. The runtime smoke test (install, launch, sync) needs a Windows machine and is PENDING.
- **PR #15's Android job fails** in Codex's W1 step ("w1=failed at visible emphasis (IllegalStateException)") after the Commonplace tests pass. That is Codex's to fix; nothing in AL-5 touches it.
- **Temporary platform priority (D-051, on branch `claude/dazzling-galileo-7fiamy`, not yet in this branch):** for about three weeks macOS is primary, Android secondary, Windows in maintenance. See D-051 and the plan's "Temporary platform priority" section; not copied here. D-051 and D-052 are reserved.
- **Decision numbers:** AL-5 uses D-045..D-049, Codex's W1 D-037..D-044, E1 search D-050. See the rule at the top of [DECISIONS.md](DECISIONS.md).
- **Returning note:** cause found and fixed in PSC #94; not yet confirmed on the Pixel because Commonplace is still pinned to `1107ca2`.

### When PSC #94 merges

Do not bump the pin before the owner merges #94. Then, in one batch:

1. Change `PSC_REVISION` in `.github/workflows/ci.yml` to the merge commit. Update `PersonalSystemsCoordinator` in `apps/windows/Commonplace.Notes/Commonplace.Notes.csproj` (currently `0.1.0-alpha.g1107ca2f`) and the Android package version to match.
2. **Error wording (checked 2026-12-14, gap noted):** both apps map `Offline` to "You're offline…" (`SyncMessages.kt`, `SyncMessages.cs`) and `ProviderException` to "GitHub returned an error. Try again later." #94 reports a dropped connection (`HttpError::Failed`) as a provider error with no HTTP status, so after the bump that case will show "GitHub returned an error", not the offline wording. Gap: decide whether a provider error with no status should say "Couldn't reach GitHub. Check your connection" (needs the status in the Kotlin/C# exception; confirm what the binding exposes). This replaces the D-029 workaround.
3. **Returning-note regression test.** It cannot be added now: the existing tests `ADeleteNotSyncedBeforeDisconnectingIsUndoneByReconnecting` (Windows, `SyncTests.cs`) and `aDeleteNotSyncedBeforeDisconnectingIsUndoneByReconnecting` (Android, `SyncTest.kt`) assert the OLD behaviour (the note comes back) and pass at the current pin, so a new test expecting the note to stay deleted would fail until the bump. At the bump, invert both: connect, delete a note, disconnect keeping the files, reconnect, sync; the note must stay deleted on both devices. Also update the comments and D-030 text that call the return a known limit.
4. Run one CI run, then repeat Pixel steps 8–10 of `PIXEL_ACCEPTANCE.md`.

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

## AL-4 state

1. AL-4 (PSC sync) is in [PR #13](https://github.com/INFORMATION89/Commonplace/pull/13). Follow its sync contract, acceptance evidence and outstanding review gates on that branch; do not infer acceptance from this document.
2. Sonnet/Opus: authorized independent AL-5 stabilization and targeted PSC work on separate reviewed branches. AL-4 draft #13 has green code CI (49042166147); Pixel and Windows physical acceptance and merge remain pending. Returning-note cause found and reproduced in the PSC test kit (disconnect erased the sync base); the fix is in PSC PR #94, still to be confirmed on the Pixel after the owner merges it and the pin is bumped.
3. Codex: W1 product work on the existing [proposal branch](https://github.com/INFORMATION89/Commonplace/tree/codex/writing-editor-proposal). Screen mockup is not a working editor. Preserve two editable views; after screen approval build the synthetic-note offline Mac harness, then Android feasibility. Do not modify PSC or overlap AL-5. Later slices follow the active roadmap.

### Revision and evidence

- Tested revision `cd10eb5`: CI run [49042166147](https://github.com/INFORMATION89/Commonplace/actions/runs/49042166147), all five checks green. Windows tests and Android 74/74 on API 26 and API 37 emulators; the backup check passed on both (its positive control catches a file). Later commits change only HANDOFF.md and the evidence file (`git diff cd10eb5 <head> --stat`). Check this again before relying on it.
- The debug APK is kept as artifact `commonplace-debug-apk` (14 days, to 2026-12-26).
- Full evidence and the criterion-by-criterion review: [AL-4_EVIDENCE.md](testing/AL-4_EVIDENCE.md). Review package for Opus: [AL-4_REVIEW_PACKAGE.md](testing/AL-4_REVIEW_PACKAGE.md).
- Decisions D-022 to D-030 are AL-4; D-031 to D-034 came from PR #12 (docs reconciliation, now merged into `main`; D-035 is reserved for Codex's W1 branch; D-036 is main's methodology decision). All decisions are in [DECISIONS.md](DECISIONS.md), each once.
- No PSC change was made. PSC pin: `1107ca2` (`PSC_REVISION` in `.github/workflows/ci.yml`).
- The C# and Kotlin tests compile only in CI (no .NET or Android SDK in the cloud session).

### Remaining gates before AL-4 is accepted

1. **Owner, on the Pixel (Mac and Pixel only):** run [PIXEL_ACCEPTANCE.md](testing/PIXEL_ACCEPTANCE.md) on the CI build. The revocation test uses a dedicated test account and test repository only.
2. **Owner, on a Windows PC (deferred, no PC yet):** [WINDOWS_DEFERRED.md](testing/WINDOWS_DEFERRED.md). A revoked or expired sign-in must be tested **before** signing in again.
3. **Opus independent review** of PR #13 from the review package. Sonnet does not approve its own safety review.
4. **Owner's approval to merge.** PR #12 is already merged into `main`; this branch has merged `main` (docs-only, no CI run needed).

### Open data-safety observations (not marked resolved)

- **Deleted note that came back (build 3996d51): cause found in PSC, fix pending merge.** PSC `disconnect_route` erased its record of what both sides held, so an unsent delete looked like a new remote file after reconnecting. Fixed and tested in [PSC PR #94](https://github.com/INFORMATION89/Personal-Systems-Coordinator/pull/94) (draft, awaits Opus review and owner merge); Commonplace stays pinned to 1107ca2, so **Pixel confirmation is PENDING**. Opus's conditions for accepting AL-4: Checklist A's D-030 and disconnect/reconnect steps must pass on the Pixel, and if the note returns during them the known limit is withdrawn and it blocks AL-4. Earlier notes follow: Reproduced and now held by D-030: delete before the first sync after reconnecting. Known limit that could also explain it: "Disconnect without syncing" after a delete. Ruled out in simulation: delete, restore, rename elsewhere, delete again. The owner's step record on the new build can settle it. See the classification in [AL-4_EVIDENCE.md](testing/AL-4_EVIDENCE.md).
- D-030 on real devices, disconnect without syncing, and a revoked sign-in have **not** been tried live. Windows hardware has not run any check since D-030.
- A sync said "stopped" without Stop being pressed, three times on an old build; cause unknown. The app now says "stopped on its own after N seconds".

### Confirmed PSC dependencies and limits (Opus's court; do not modify PSC from Commonplace)

- `disconnect_route` drops `common_base` and `local_index`, so an unsent delete returns after reconnecting (worked around by D-025 and D-030).
- `HttpError::Failed` shows as a storage error instead of a network error (D-029).
- Every sync commits a status record, even with no changes.
- Conflict records are never cleared, so the apps infer which are waiting (D-026).
- Stop and the time limit do not interrupt the final upload (D-028).
- Android certificates: D-024 hands PSC the system authorities through `SSL_CERT_FILE`. It is **private-alpha only** (see AL-5 blockers).
- PSC's Android GitHub route had never made a real TLS connection before AL-4. Treat other untried PSC paths with care.
- Tests that need PSC's simulated GitHub (GitHub changing mid-sync; a removal copy of the old name on a rename receiver) belong in PSC.

### AL-5 release blockers (the owner authorized AL-5 work on 2026-12-13; items stay open until their evidence exists)

- **D-024:** replace the certificate workaround with Android's own check (`rustls-platform-verifier` or reqwest 0.13). Needs a PSC change and **the owner's approval of a new dependency**.
- Android interrupted-sync test added (equivalent, not a real kill; D-047). Real kill on the Pixel is PENDING.
- Revoked or expired sign-in: add a test that also proves the notes stay unchanged (needs PSC's help; the apps only show the message).
- Independent data-safety review of deletion, restore and conflict recovery on real hardware, with the returning-note cause settled or consciously accepted by the owner.
- Phone-to-phone transfer verified on real hardware (CI only simulates it, API 37).
- The checks listed under "Carried to AL-5" below.

Do not recreate `continue.md`. This file is the single continuation point.

## How AL-4 treats deleting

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
- The backup check only simulates device transfer (API 37 only). AL-4 added the positive
  control, and it has passed in CI.
- Accessibility checks are outstanding: TalkBack, large fonts, dark theme and rotation.
- Platform checks are outstanding: only beta hardware tested so far, and CRLF line breaks typed in become LF.
- Autosave has no maximum wait.
- A new note is not focused and shows its id block.
- Recovery copies are not visible in the UI.

From AL-4:

- PSC: check certificates the Android way (`rustls-platform-verifier`), then
  remove `TrustedRoots` (D-024, [PSC_SDK.md](PSC_SDK.md)).
- PSC: `disconnect_route` kept-base fix is in PSC PR #94 (not merged; not pinned).
- A network lost mid-sync shows the storage message (D-029). Improve our wording,
  the cause is fixed in PSC PR #94 (network errors are `ProviderError`); not pinned yet.
- A double press on "Sync now" can stop the sync, because the same button
  becomes Stop. Stopping is safe, so it is not urgent.
- The Windows app is moved to .NET 10 (D-045) on branch `claude/al-5-beta-prep`; compiled only by CI. Windows .NET 10 smoke test is PENDING HARDWARE.
- Joining an empty repository now says "set up your first device first" on both apps (D-046). The exact error a live empty GitHub repo raises is unverified, so both `StorageException` and `CorruptMetadata` map to it.
- PSC PR #94: an idle sync no longer commits a device status record (not pinned yet).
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
  not established; "Disconnect without syncing" is a possible explanation
  (`docs/testing/AL-4_EVIDENCE.md`).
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

### AL-5 batch status (Model: Claude Sonnet 5.5, 2026-12-13; AL-4 and AL-5 are NOT accepted)

Branch `claude/al-5-beta-prep` (no Commonplace PR while #13 is unmerged). Done in code, verified only by one CI run: .NET 10 migration, empty-repo message, Android interrupted-sync test, accessibility outside the editor (D-048). PSC safety fixes: PSC PR #94 (🔒, draft). Pending device/owner: Pixel confirmation of the returning-note fix, Windows .NET 10 smoke test, TalkBack, Narrator, keyboard-only and high-contrast checks, live credential-revocation test (dedicated test accounts), real process kill on the Pixel. Android certificate validation: recommendation in PSC PR #94 (reqwest 0.13 after a spike); no dependency added, needs the owner's approval.

**R3 (pin-bump check).** When the PSC pin is bumped (only after the owner merges PSC #94), confirm that `ProviderError{http_status: None}` shows the network wording in both apps. That retires D-029. #94 also keeps the sync base tied to its place (owner/repo@branch or folder path) and discards it when files are removed at disconnect.

## History (superseded; kept for the record)

### 2026-12-13 statements, replaced on 2026-12-14

Updated 2026-12-13 by Claude Sonnet 5.5, who has finished its AL-4 work. Codex develops
Commonplace from here. Opus owns PSC architecture, security, sync safety and independent
reviews. The owner approves product decisions, merges and releases.

**AL-4 (PSC sync) is implemented but NOT accepted.** PR #13, branch
`claude/al-4-psc-sync`, is a draft. Do not merge it without the owner. Follow [the sync
contract](specs/SYNC_CONTRACT.md).

### Next authorized tasks for Codex

Nothing beyond the gates above is authorized yet. Until the owner accepts AL-4:

1. Keep PR #13 consistent: fix anything Opus or the owner finds in review, in one consolidated batch, and ask for CI approval before any new run (the owner's rule: no CI runs just for maintenance; label a failure infrastructure or application before any rerun).
2. Record the owner's device results in the evidence file and update this file.
3. After acceptance and merge: wait for the owner to authorize AL-5 (private beta feedback and regression fixes).

(At that time the AL-4 checklist was one file, `AL-4_OWNER_CHECKLIST.md`; it was split into the two files linked above, and the old file is now a pointer.)
