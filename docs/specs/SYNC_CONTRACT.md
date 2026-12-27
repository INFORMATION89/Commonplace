# Sync contract (AL-4, private alpha)

**Status:** set by Opus 5.5 on 2026-12-08 for AL-4. Based on PSC `429f89fd7a04ff78d994207c207cf1015c13c795`, which is still PSC `main`; no upgrade needed.
Changing this contract needs owner approval (AGENTS.md).

Commonplace does not have its own sync engine. PSC does all syncing. This contract says which files PSC may touch, how Commonplace's own writes share the folder with PSC, and what the user sees.

## 1. Who owns what

| Commonplace | PSC |
|---|---|
| Markdown notes, autosave, note ids, local history, Recently Deleted (Android), the Recycle Bin copy (Windows), recovery copies, all UI | GitHub sign-in, remote revisions, sync planning and execution, conflict detection, conflict-copy naming, deletion records (tombstones), the mass-deletion guard, provider errors, sync recovery after interruption |

The Rust core stays free of networking and of PSC. Only the app layer (`NoteStore`/`NotesSession` and a new sync controller per platform) talks to PSC.

## 2. Folders and scope

| Folder | Synced? | Holds |
|---|---|---|
| `Library` | **Yes**, the only folder given to PSC as `localFolder` | Notes (`.md`) |
| `State` (Commonplace) | No | history, deleted, recently-deleted, recovered |
| `State/psc` | No, given to PSC as `dataDir` | PSC's database, journal, private staging |
| Credentials | No | Windows Credential Manager (local machine); Android Keystore files under `noBackupFilesDir` |
| App settings (repository, client id, last sync shown) | No | Local settings outside `Library` |

- `State/psc` stays on the same volume as `Library`, as PSC requires.
- `ConfigOverrides`:
  - `allowed_extensions = [".md"]` (AL-4 syncs notes only).
  - `ignored_names` = PSC's six defaults plus `.cp-tmp-*`. The supplied list replaces PSC's defaults, so the defaults must be listed again.
- Commonplace's own temporary files (`.cp-tmp-*`) can never be uploaded:
  - they are ignored by name and by extension;
  - every Commonplace write holds the coordinator lease (section 3), so a sync scan never sees a half-written file.
- `appId = "commonplace"`, `appFolderName = "commonplace"`, `appFormat = 1`.
- `deviceLabel` is chosen by the user, with a default such as "Windows PC" or "Pixel 7". It appears in conflict file names.

## 3. Coordinated file access

- **One coordinator per process.** Each platform creates one `ManagedFileCoordinator`, registered with exactly the directories PSC requests (`Library` and `State/psc`; a test asserts the set). The apps already run as a single instance.
- **Every Library change goes through one writer and holds the lease.**
  - Covered: create, autosave, rename, delete, restore, Windows Recycle Bin delete, conflict resolution, `Vault.open` (startup recovery and temp-file cleanup), and the optional "remove local files" cleanup on disconnect.
  - PSC takes the same lease itself during `syncNow`.
  - Audit every call site and list the mutation paths in the PR.
> **Amendment (2026-12-08, D-022).** Both apps run `syncNow` on a background
> thread while the writer holds every write, instead of queueing it on the writer
> itself. The rules below still apply: no write overlaps a sync, text typed during
> a sync is saved right after it, the hold ends within PSC's time budget (plus one
> request already on its way), and going to the background cancels the sync, then
> saves.

> **Amendment (2026-12-08, D-028).** Stop and the time limit can't interrupt the
> final batch upload to GitHub, which finishes or fails as one step. The hold on
> writes can therefore last as long as that upload. After Stop, both apps say that
> an upload already started will finish first. If the app is closed or put away
> during it, the note cannot be written yet: unsaved text is kept in the private
> recovery folder, and is saved to the note when the sync ends if the app is still
> running.

- **Serialize, never race.**
  - Run `syncNow` on the same writer queue as note writes, so writes and syncs never overlap inside the app. The coordinator lease is a second, independent guard.
  - `ManagedFileCoordinator.acquire` does not wait; it refuses. Treat a refused lease as "busy, retry later". Never treat it as a failure that drops data.
- **Never discard input.**
  - While a sync runs, the editor stays editable and the text stays in memory, marked unsaved. The UI says "Will save after sync".
  - Autosave runs as soon as the sync ends.
  - This also fixes the AL-3 "keystrokes ignored while busy" nit for sync. Fix it everywhere the same mechanism applies.
- **Before a sync:** flush the pending autosave first.
- **After a sync:**
  - If the open note has no unsaved edits and its file changed, reload it.
  - If it has unsaved edits, the next save runs against the old `base_hash`. The core then keeps both versions (core conflict copy). Nothing is overwritten.
- **No deadlocks or endless waits.**
  - No nested leases.
  - The sync uses PSC's time budget and a fresh `SyncCancellation` each time.
  - When the app goes to the background (Android `onStop`, Windows close), cancel any running sync, wait for its safe stop, then save. Keep the existing bounded wait.
  - A test proves an interrupted sync followed by a save loses nothing.

## 4. Deletion and restore

Built on PSC's rules: deletions travel only as explicit tombstones, an edit always beats a delete, there is a mass-deletion guard, and removed local files are moved to PSC's private staging instead of being erased.

| # | Case | Behaviour |
|---|---|---|
| 1 | Deleted on Windows, then synced to Android | Windows: Recycle Bin plus a private copy, as today. The missing file becomes a PSC tombstone on GitHub. On Android the unchanged note is removed by PSC, which moves it into its own private staging under `State/psc`. It does not appear in Android's Recently Deleted. |
| 2 | Deleted on Android, then synced to Windows | Android: Recently Deleted, as today. Windows: PSC removes the unchanged note into its private staging. It does not appear in the Recycle Bin. |
| 3 | Restore | Restore happens on the device where the note was deleted (Recycle Bin or Recently Deleted). The note comes back as an ordinary new local file with the same bytes and id, and the next sync uploads it to every device. **Mandatory test:** delete, sync, restore, sync on both platforms within minutes of each other. The note must end up on both devices and must not be removed again by the earlier tombstone. If PSC removes it again, stop and report. Do not work around it. |
| 4 | Restore while the path is occupied | The core returns `Conflict` and the entry stays. The UI explains it: "A note named X already exists. Rename it, then restore." Nothing is overwritten. No new core API. |
| 5 | One device deletes, the other edits offline | PSC: the edit wins. The edited note is re-uploaded and comes back on the deleting device. The deleting device still has its Recently Deleted or Recycle Bin copy, which is harmless; restoring it gives a `Conflict` under case 4. |
| 6 | Sync interrupted during delete or restore | PSC journals the deletion and replays it. Commonplace's delete and restore are already crash-safe on their own. Test: kill the sync mid-cycle (cancellation and process kill), then sync again. No note is lost and nothing is duplicated except as a conflict copy. |
| 7 | Device disconnects after deleting locally, before syncing | **Amendment (D-025).** Disconnect keeps local files. PSC forgets what was last synced, so the deletion is never published and the note comes back on reconnect. The app therefore offers "Sync, then disconnect" first (see below). |
| 8 | Permanent delete from Recently Deleted (or emptying the Recycle Bin) | Local only. The UI says plainly that earlier versions remain in the GitHub repository's history. Commonplace never rewrites Git history. |

> **Amendment (2026-12-08, D-025).** At PSC `429f89f`, `disconnect_route` drops
> `common_base` and `local_index`, so case 7 cannot publish the deletion after
> reconnecting. Disconnecting on both apps offers: **Sync, then disconnect**
> (default), **Disconnect without syncing** (says that notes deleted since the
> last sync come back on reconnect, and unsynced edits stay on this device only)
> and **Cancel**. Both choices always show. The app stays connected if the sync
> fails, is stopped, is incomplete, finds a conflict, or a deletion is declined.

> **Amendment (2026-12-08, D-030).** PSC has no record of what both sides held
> until a sync after connecting finishes, so a note deleted or renamed before
> that comes back. Until then both apps refuse those two actions, change nothing
> and offer **Sync now**. A failed, stopped or incomplete sync does not release
> them. Deletes made outside the app or while disconnected are not covered.

- **Bulk deletions.** `confirmation_required` always shows the count and total from the report and asks the user. Only an explicit approval calls `confirmPendingDeletions(batchId)`. For `stale_deletion_batch`, sync again and ask again. Nothing approves a batch on its own.
- **Remote deletions on the receiving device.** In AL-4 a note deleted on the other device is recovered by restoring it on the device that deleted it. As a fallback, the bytes stay in PSC's private staging and in GitHub's history. A UI for PSC's staging is not in AL-4. This is recorded as a known limitation, with an AL-5 candidate: a "Removed by sync" list.
- **Recently Deleted and private history are never synced.**

## 5. Conflicts

| Case | Expected result |
|---|---|
| Edit vs edit | PSC keeps the workspace version at the original name and saves this device's version as `<name> (conflict <device> <YYYY-MM-DD HHmm>).md`. Both devices get both files. |
| Edit vs delete | The edit wins (section 4, case 5). |
| Rename vs edit | Rename is a delete plus an add. The edited note is re-uploaded under the old name, and the renamed copy also exists, so the user has two notes and nothing is lost. Document this. |
| Rename vs rename | Two names with the same content: both exist after sync. Nothing is lost. |
| Same new name created on both devices | Edit-vs-edit on a new path: one gets the conflict-copy name. |
| Case-only names | Follow PSC's Windows limitations. A case-only rename that collides with an edit stays unsynced on that device, because PSC has no "resolved" call yet. Document it and test that nothing is lost. |
| Restore into an occupied path | Section 4, case 4. |
| Notes without stable ids | Synced as plain files. The core gives a session id as it does today. |

- **Conflict screen (minimal, native).**
  - It lists `listConflicts()` and shows both texts read-only, side by side or one after the other.
  - The user can choose:
    - **Keep both.** Both files stay as separate notes. The user may rename the copy.
    - **Keep this device's version.** Save it to the original under the lease, then delete the copy.
    - **Keep the other version.** The same, with the other text.
    - **Decide later.**
  - Before applying a choice, re-read both files. If either changed since it was shown, show the current versions again.
  - Always save the chosen content first; remove the copy only after that.
  - Removing the copy uses the normal delete path: Recently Deleted on Android, Recycle Bin on Windows. It is recoverable.
- **Out of scope:** merging, diffs and AI.
- **Duplicate ids.** A PSC conflict copy carries the same `id:` as the original. The core already gives the second file its own in-memory id.
  - Check what the core writes on that copy's first save. If it keeps the duplicate id, record it as a known limitation for AL-5.
  - Do not add a core API for this without asking.
- **Bytes.** BOM, line endings, frontmatter and unknown keys are preserved, byte for byte, by every path above. Test it with CRLF, BOM and LF fixtures, across a real round trip.

## 6. Sign-in, credentials and privacy

- **Sign-in flow.** PSC's GitHub device flow: `beginConnect`, then `DeviceCode` (show the code; open the page in the system browser or Custom Tab), then `completeConnect`.
  - The repository owner and name and the GitHub App client id are user settings on the connect screen.
  - They may be prefilled from an uncommitted local developer file that is gitignored.
  - They are never committed, never in CI and never built into the APK from the repo.
- **Credential stores.**
  - Windows uses `CredentialManagerServices` (local-machine persistence).
  - Android uses `KeyStoreServices` (files under `noBackupFilesDir`).
  - No other credential storage.
- **Never log** tokens, codes, `GitHubCredential` (its `ToString` includes the token), file names or note text. Errors shown to the user use PSC's typed variants only. Add a test that sends a sentinel token through the UI-facing error and status paths and finds it nowhere.
- **Android permissions.**
  - Restore only `INTERNET` and `ACCESS_NETWORK_STATE`, and add `androidx.browser` 1.9.0 (PSC's pinned companion).
  - No WorkManager: background sync is out of scope.
  - Backup and device-transfer exclusions stay.
- **No network before the user asks.**
  - No PSC network call happens before the user taps Connect.
  - No note content leaves the device before the user taps Sync now.
  - No automatic sync on launch or on connect in AL-4.
  - The app works fully offline without an account.
- **Disconnect** calls `disconnect(keepLocalFiles = true)`, clears the saved repository settings, and leaves every note in place. It is tested.
- **Backup check.** Add a positive control: run the same backup and transfer procedure on a control app or file that should be backed up, and assert that the check finds it. A check that cannot fail does not count.

## 7. Errors shown to the user (short, actionable)

| Error | What the user sees |
|---|---|
| `offline` | "You're offline. Your notes are safe; sync when you're back online." |
| `auth_expired` | "Sign in again" |
| `credential_storage` | Explain Credential Manager or Keystore access |
| `guard_unavailable` / `sync_in_progress` | "Busy, try again" (automatic retry once the writer is free) |
| `confirmation_required` | The bulk-delete dialog (section 4) |
| `update_required`, `route_mismatch`, `wrong_scope` | The messages from PSC's integration guide |
| `unavailable_files` | "Shared copy disappeared; your copy was kept" |
| `unsupported_files` | Count only |

> **Amendment (2026-12-08, D-029).** At PSC `429f89f`, a network that drops
> during a request can be reported as `storage`, not `offline`, so the apps show
> "Sync could not read or write on this device. Your notes are safe." Starting a
> sync with no network still shows the `offline` text. Seen once on a real Pixel:
> nothing changed, and the next sync finished the job.

> **Amendment (2026-12-08).** PSC reports its time limit as `cancelled`, like a
> Stop. When the app did not ask to stop, it says "The sync stopped on its own
> after N seconds. Your notes are safe. Try again."

Status shows: connected or not, repository, syncing, last successful sync time, and the last result (counts and conflicts).

## 7a. Windows and Android parity (AL-4, checked on the folder route)

Each row has a test of the same name on both apps (`apps/windows/Commonplace.Tests/SyncTests.cs`, `apps/android/app/src/androidTest/kotlin/org/commonplace/android/SyncTest.kt`). "Live" means tried on a real device with real GitHub; see `docs/testing/AL-4_EVIDENCE.md`.

| Behavior | Windows | Android | Tests (both apps) | Live |
|---|---|---|---|---|
| Delete reaches the other device and stays | Same | Same | `DeleteTravelsAndARestoreIsNotRemovedAgain`, `ASecondDeleteAfterARestoreTravels` (Windows) | Pixel and PC |
| Restore after a delete stays restored | Same | Same | `DeleteTravelsAndARestoreIsNotRemovedAgain` | Pixel and PC |
| Delete, restore, rename, delete again | Same | Same | `ADeletedRestoredAndRenamedNoteStaysDeletedWhenDeletedAgain` | Not reproduced |
| Rename, and rename against an edit | Same | Same | `RenamesLoseNothing`, `TheSameNewNameOnBothDevicesKeepsBoth`, `ACaseOnlyRenameAgainstAnEditLosesNothing` | PC to Pixel |
| Purge (empty Recycle Bin / Recently Deleted) | Local only: the removal was already synced as a delete | Same | Not a sync action; no separate test | No |
| Removal received from the other device | Same | Same | `DeleteTravelsAndARestoreIsNotRemovedAgain`, `ManyDeletionsWaitForApproval` | Pixel and PC |
| Conflict, review and the three choices | Same | Same | `AConflictKeepsBothUntilTheUserDecides` and the conflict tests after it | Pixel and PC |
| Delete or rename right after connecting | Held, message and **Sync now** offered | Held, same wording and **Sync now** | `AfterReconnectingRemovalsWaitForASyncAndThenTravel`, `AFirstSyncThatFailsOrStopsKeepsRemovalsWaiting`, `AnUnreadableConnectionKeepsRemovalsWaiting` (D-030) | Not yet (owner list) |
| Disconnect keeps every local note | Same | Same | `ANewProcessSyncsAndDisconnectKeepsEveryNote` | Both |
| Sync, then disconnect | Same | Same | `SyncThenDisconnect...` tests (D-025) | Pixel |
| Reconnect after a disconnect | Same; an unsynced delete comes back | Same | `ADeleteNotSyncedBeforeDisconnectingIsUndoneByReconnecting` | Pixel |
| Revoked or expired sign-in | "Sign in again", no note touched | Same | `AnExpiredSignInAsksToSignInAgain` (the message only, simulated) | Not yet (owner list) |
| Typing during a sync, interrupted sync | Same | Same | `TypingDuringALastStepThatCannotStopIsKept`, `AStoppedSyncThenASaveLosesNothing`, `AKilledSyncIsFinishedByTheNextOne` (Windows); Android has the first two and a Pixel live run for the third | Pixel |

Known differences: Android does not have a killed-process test for an interrupted sync (a live check only); a revoked credential has no test that also checks that the notes stay unchanged, because PSC owns the credential and no note write follows the failure. Both are listed as limits in the evidence file.

## 8. What AL-4 does not promise

> **Note (2026-12-26, D-138).** Sync by itself while the app is open is now in
> the 1.0 scope. It needs its own design and an owner-approved change to this
> contract. Until then every rule here applies, including no automatic sync.

- Automatic or background sync.
- Recovery of a remotely-deleted note on the receiving device through the UI.
- Removal of content from GitHub history.
- Protection from other programs writing into `Library`. It is app-private on both platforms.
- Sync of attachments.
