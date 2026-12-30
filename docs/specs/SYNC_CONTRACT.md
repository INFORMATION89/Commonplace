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
- `appId = "commonplace"`, `appFolderName = "Commonplace"`, `appFormat = 1`.
  A repository set up as `commonplace`, before [D-147](../DECISIONS.md#d-147--the-synced-folder-is-called-commonplace-2026-12-29-owner-decision), is refused until it is [renamed](#renaming-the-folder-in-an-existing-repository).
- `deviceLabel` is chosen by the user, with a default such as "Windows PC" or "Pixel 7". It appears in conflict file names.

The whole folder layout, with what joins in 1.1, is in [D-148](../DECISIONS.md#d-148--what-the-synced-commonplace-folder-holds-2026-12-29-owner-decision).

### Renaming the folder in an existing repository

Do this once for a repository set up before D-147. Devices stay connected.

1. With the old app, sync every device until nothing is waiting, then turn automatic sync off. An interrupted sync can't finish while the names differ.
2. Install the update on every device. Syncing is refused until step 3 is done.
3. In **one commit**, rename `commonplace/` to `Commonplace/` and change `"folder"` in `PSC/apps/commonplace.json` to `"Commonplace"`. If the record changes first, a sync in between can put files in the new folder before the old ones move. In a clone on a Mac, rename through a temporary name (`git mv commonplace moving`, then `git mv moving Commonplace`) before committing.
4. Sync each device. It should report nothing removed. Then turn automatic sync back on.

PSC keeps note paths relative to this folder, so the notes match what each device last synced. `theOldFolderNameIsRefusedUntilTheSharedFolderIsRenamed` covers this on the folder route. It has not been tried with real GitHub.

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

> **Amendment (2026-12-26, D-140). Mac only.** At the Mac's PSC pin (`52264d4`)
> disconnecting keeps the record of what was shared. A delete that was not synced
> is sent after reconnecting to the same shared copy, and the note does not come
> back. Another device's edit made meanwhile wins, and many deletions still wait
> for approval. A moved copy of the shared folder starts without the record, so
> no deletion is sent there. PSC refuses a different shared copy. "Disconnect
> without syncing" says that changes and deletions not synced yet stay on this
> Mac, and are sent if it reconnects to the same repository. The other two
> choices are unchanged. Windows and Android keep D-025 until their pin moves.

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

> **Note (2026-12-26, D-138, D-139).** Automatic sync is in the 1.0 scope and
> designed in [section 9](#9-automatic-sync-mac-and-android-10).
> It is built on the Mac. On Android, sections 1 to 8 apply as written, including
> no automatic sync. If you are building manual sync, skip section 9.

- Automatic or background sync.
- Recovery of a remotely-deleted note on the receiving device through the UI.
- Removal of content from GitHub history.
- Protection from other programs writing into `Library`. It is app-private on both platforms.
- Sync of attachments.

## 9. Automatic sync (Mac and Android 1.0)

**Built on the Mac, not on Android.** It applies to an app once that app has built it and every item in 9.10 is done. On the Mac, real GitHub (item 1) and the owner's checklist (item 4) are still open. Otherwise sections 1 to 8 are the whole contract. Windows stays manual. Where this section differs from 1 to 8, it wins for automatic syncs only; **Sync now** keeps its rules.

The owner chose these rules on 2026-12-26 ([D-139](../DECISIONS.md#d-139--how-automatic-sync-behaves-2026-12-26-owner-decision)). A rule marked **◇** was added while writing the design, and the owner approved it with the merge.

### 9.1 When it syncs

| When | What happens |
|---|---|
| The app opens, comes back to the front, or the connection returns | Check at once. |
| 30 seconds after the last change (typing, a ticked task, a move, a delete) | Sync. |
| Every minute while the app is open | Check. Typing or using the app never resets this timer. |
| The person leaves the app with something unsent | One last sync (9.5). |

- **Check** means one small request that asks whether the shared copy changed since this device last synced. It holds nothing and writes nothing. If something changed there, a sync follows. ◇ So does one when something here has been unsent for 2 minutes, which covers an offline spell and someone who types without pausing. Otherwise nothing happens.
- While a check or sync from the first row runs, the app shows "Checking for newer notes". The person can type.
- ◇ A sync that a check asks for waits for a 5-second pause in typing, and for a half-typed title, an open dialog or an unfinished folder move (D-118) to be done.
- The app keeps a private "something is unsent" mark, set before the first change after a sync and cleared by a complete sync. If it can't be read, assume unsent.
- With both apps open, an edit should reach the other device within about 90 seconds: 30 for the pause and up to 60 for the next check.
- If PSC's check (9.8, item 1) is late, run a full sync every 2 minutes instead. That fits GitHub's limits, but it holds saving every time.

### 9.2 Limits

- At most one automatic sync starts per minute on each device. A second pass (D-027) or a retry after "busy" belongs to the same sync. **Sync now** is exempt. ◇ So is the last sync on leaving, or the last words typed would stay behind.
- If the provider names a wait, nothing is sent until it ends. If it doesn't, wait 1 minute, then 2, 4 and so on, up to 30. ◇ **Sync now** respects a wait the provider asked for and says when it ends, because GitHub can block an app that keeps asking.
- Expected use on GitHub with two devices, from a simulated run: a sync with an edit makes about 20 requests, 3 of them writes. Two devices syncing nonstop make about 2,500 requests and 360 writes an hour. GitHub allows 5,000 and 500. Three devices doing that would pass the write limit, and then the waits above apply.

### 9.3 Turning it on

- It starts after the first **Sync now** since connecting finishes completely, the same moment that releases D-030. Before that there is no check and no sync, so "no network before the user asks" (section 6) holds.
- ◇ A device that already synced by hand before the update also waits for its next **Sync now**.
- Each device has a **Sync automatically** switch, on by default and never synced. Off stops the checks too. Disconnecting turns everything off.

### 9.4 Saving, typing and the open note

A sync still holds every write (D-022), and the final upload still can't be stopped (D-028).

- **Typing** goes on. The text waits in memory and is saved when the sync ends. ◇ If the hold lasts more than 10 seconds, the app also keeps the unsaved text in the private recovery folder, and removes that copy once the note is saved.
- ◇ **Anything else the person does goes first.** For a new note, delete, rename, move or ticked task, the app stops the automatic sync, does what was asked and syncs later. If the final upload has started, the action waits for it and then runs. It is never refused as "busy".
- **Delete and rename right after connecting** stay held by D-030 until the first **Sync now**. After that, D-030 never applies to an automatic sync.
- **A new conflict copy** stays held until the second pass (D-027), which runs straight after as part of the same sync. If leaving cuts it off, the copy stays held until the next sync.

| The open note, when a newer version arrives | What the person sees |
|---|---|
| Nothing changed here | The new text loads in place, with the cursor and scroll position kept. |
| Typed during the sync | The text on screen stays. The next save keeps both versions, as today. |
| Changed here and there before the sync | ◇ The person's own text stays on screen. It is now the conflict copy, and typing continues there. A message says "This note also changed on another device. Both versions were kept" and offers **Review**. Reloading, as manual sync does, would replace the text they are writing. |
| Deleted there, unchanged here | The note closes with a message and **Restore**. |
| Deleted there, changed here | The edit wins and the note stays. |

There is no automatic merging of notes. Both versions stay.

### 9.5 Leaving the app

The owner widened "while open" (D-138) to include one last sync. The order is: stop a running automatic sync as today, save, then sync if something is unsent.

- **Android.** Leaving means `onStop`, except for rotation and a waiting sign-in.
  - ◇ Use the system's `JobScheduler` with one expedited job that needs a network. It exists since Android 12, our minimum, so no dependency is added. WorkManager would be a new one.
  - One try with a 1-minute budget. No repeat and no job after a restart. A job that starts more than 10 minutes after leaving does nothing, so this never becomes background sync. Offline, no job is made; the next opening sends the edit.
  - If the person comes back meanwhile, the sync carries on as an ordinary automatic one.
- **Mac.** Leaving means quitting. Closing the window or switching apps is not leaving, because the app keeps running. Quitting saves first, then waits at most 10 seconds under "Sending your last changes", with **Quit Now**. An interrupted sync finishes at the next opening. When the Mac goes to sleep the app tries the same, with no promise that macOS allows the time.
- **With nobody there,** a conflict keeps both versions and is shown at the next opening. A large deletion or a sign-in waits for the person.

### 9.6 Deletions

- **Large deletions** still need approval: more than 25% of the notes, or more than 50. Automatic sync pauses on that device and a line stays visible: "Sync is waiting for you: 60 notes would be deleted". After **Not now** it stays paused, and **Sync now** asks again. PSC checks this before it changes anything, so new edits don't travel from that device either until the person answers.
- **The limit counts one sync at a time.** Someone who deletes 60 notes over an hour sends them in small groups and is never asked. ◇ This is accepted, because each note stays in Recently Deleted on one device and in the list below on the others.
- **Removed by sync** is a group inside Recently Deleted. It lists notes removed here because they were deleted elsewhere, with **Restore** and **Delete Forever**. Restore follows section 4, cases 3 and 4. Nothing expires, and the list stays on the device. ◇ A renamed or moved note is not listed.

### 9.7 Sections and notebooks

The folder roles in `.commonplace/roles.json` (D-110) sync together with the notes. Without them the phone can't tell a section from a notebook and never sees an empty one.

| Way | Both devices change roles | Older apps | Verdict |
|---|---|---|---|
| ◇ Sync `roles.json` itself | One conflict copy, which the app settles | Ignore the file and leave it on GitHub (tried) | **Recommended.** One file, already the record on the Mac. |
| A small file in every folder | Clash only on the same folder | Ignore it | Rejected in D-110: hidden files all over the library. |
| A line inside a note | Hard to settle | Show it as a note | It mixes app data with writing. |
| Guess from folder depth | Nothing to settle | Nothing to do | Rejected in D-110: moving a folder would change what it is. |

- PSC gets this one extra file by its exact path (9.8, item 4). Allowing every `.json` would also send `looks.json`, `library.json` and attached files, which wait for 1.1.
- **Both changed it.** PSC keeps the shared version and saves this device's as a copy. The app compares both with the version it last synced and puts this device's own changes on top of the shared one. If both changed the same folder, the shared version stays. The app then removes the copy after the second pass and never shows it as a conflict. Only the device that made the copy does this. No note text is touched.
- A file the app can't read whole is left alone, and so is its copy, as in D-110.
- A sync never starts between moving a folder and writing its role.

### 9.8 What PSC needs

For a later PSC task. Items 1 to 4 are needed before automatic sync is switched on.

1. **A check for changes.** One conditional request for the branch tip, compared with the last synced one. It takes no file lease and reports a wait like a sync does. GitHub doesn't count a "nothing changed" answer (304) against the hourly limit. Not tried live yet.
2. **Moves are not deletions.** If a note disappears under one path and the same bytes arrive under another in the same sync, don't count it toward the approval limit. In a simulated run, renaming a notebook with 4 of 10 notes on one device made the other ask to approve 4 deletions and stopped its sync.
3. **A list of removed notes:** original path, time and device, with calls to read one and to forget one. PSC keeps the bytes today but forgets which note they were, and apps must not read its private folder.
4. **One extra file by exact path,** together with its conflict copies.
5. *Helpful:* don't write a device record after a sync that only received. Today every received edit adds a commit and makes the sender sync again for nothing.
6. *Helpful:* hold the files only while reading and writing them, not while waiting for the network. Stop during the upload (D-028) and index a conflict copy when it is written (D-027).

### 9.9 Problems

| Problem | What happens |
|---|---|
| Offline, a GitHub error, the time limit, busy | Quiet. Try again at a later check with the waits in 9.2. The sync screen shows the last successful time. |
| Sign-in expired | One message with **Sign in again**. Automatic sync stops until then. |
| New conflict | One message with **Review**. Syncing goes on. |
| Large deletion | The line in 9.6. |
| ◇ Anything else that can't fix itself (access refused, app update needed, a note too large) | One message, like sign-in. |

A message appears once per problem, never once a minute, and never takes the cursor.

### 9.10 Before it is switched on

1. **Manual sync works on that platform** and has had its review.
2. **PSC items 1 to 4 are in both apps' pinned version.** Android's pin (`1107ca2`) also lacks PSC #94. There every sync writes a commit even when nothing changed (tried), so two open devices would keep waking each other.
3. **Android can sync with a note open.** Today the new editor makes a sync refuse to start until the note is closed.
4. **The deleted note that came back is explained or guarded.** Two ways to cause it are known: deleting without syncing and then disconnecting, and deleting right after reconnecting. In a simulated run both bring the note back on `1107ca2` and neither does on `52264d4`, which has PSC #94. The first return, on the Pixel on the AL-4 run, can't be tied to either ([evidence](../testing/AL-4_EVIDENCE.md#a-deleted-note-came-back-owners-run-build-3996d51)). So:
   - PSC gets a test on the simulated GitHub: delete, another device commits during the sync, disconnect, reconnect, sync.
   - ◇ Each app keeps a private record of its last 500 sync events: time, what started it, the result, counts, and deletes, restores and disconnects. No names and no text.
   - ◇ If a note deleted here is back, unchanged, after the sync that should have sent the deletion, the app keeps it, turns automatic sync off on that device and says so.
   - The owner repeats the delete, restore and disconnect steps of the AL-4 checklist on the Mac and the Pixel with practice notes, and uses both for a day.

### 9.11 Cases to try

The timing, the last sync, deletions and roles are testing level 3: one test for each exact risk and one independent review. Messages and the switch are level 1. "Test" is automatic, with the same name on both apps; "By hand" is the Mac and the Pixel.

| Do this | Expect | How |
|---|---|---|
| Edit on the phone, leave it, open the Mac | The edit is there | By hand |
| Edit the same note on both while offline, then reconnect | Both versions on both devices; your own text stays on screen | Test, by hand |
| Delete on one while editing on the other | The edited note stays on both | Test |
| Delete on the phone, open the Mac, restore from Removed by sync | It goes, then comes back on both and stays | Test, by hand |
| Keep typing while a sync starts by itself | Every character is saved | Test |
| Delete or rename a note while a sync runs | It works, and the sync follows later | Test |
| Leave the phone during an upload and kill the app | The next opening finishes it; nothing is lost or doubled | Test on Android |
| Rename a notebook that holds half the notes | The other device follows without asking | Test in PSC, by hand |
| Delete 60 notes at once | The other device asks and waits; edits travel after the answer | Test |
| Make a section on one device and a notebook on the other, both offline | Both devices show both | Test |
| Connect and wait without pressing **Sync now** | No request is sent | Test |
| GitHub asks for a wait | Nothing is sent until it ends; notes keep saving | Test |
| Leave both apps open and untouched for an hour | No new commits | By hand |

### 9.12 Last edited dates

**Built on the Mac, not on Android** ([D-145](../DECISIONS.md#d-145--keep-each-notes-last-edited-date-through-sync-2026-12-28-owner-decision)). A note's last edited date is its file's date, and PSC sends only the bytes. A note that arrives therefore gets the time it arrived. On the Mac's first real sync, 28 received notes all showed that time.

Each device writes one small file, `.commonplace/dates/<device>.json`, and reads everyone's. No note is changed.

```json
{ "format": 1, "edited": { "<SHA-256 of the note's bytes>": "2026-12-28T21:04:05Z" } }
```

- **`<device>`** is a random ID made on the device's first sync after it connects and kept in its private state. It is not the device's name. Disconnecting drops it.
- **The date belongs to exact bytes,** not to a path. A rename or move keeps it, and an edit in another app, which changes the bytes, makes the old date stop matching by itself.
- **Before a sync,** inside its hold: a note whose bytes have no date in any file is added to this device's own file with the file's date. A device never writes another device's file.
- **After a sync,** still inside the hold: a note file whose bytes have a date gets that date. Only the file's date is set, through the app's one writer and only if the bytes are still the ones read. Conflict copies follow the same rule.
- **Two dates for the same bytes:** the earlier one. An arrival time is always later than the edit. So undoing back to a text that already has a date also brings back its date.
- **A date in the future** is ignored.
- **Dates never start a sync** and never count as something unsent. They travel with the next one.
- **Clean-up** happens only when the device adds a date to its own file: entries that match no note here are dropped then.
- **A missing, damaged or newer-format file** is ignored and the file's own date is shown. A device rebuilds only its own file, and only if it is damaged or missing. It never rewrites a newer format.
- **A conflict copy of a dates file** can only come from a copied Mac or a restored backup. The app joins both, keeps the earlier dates, removes the copy and never shows it as a conflict.
- **Edits from an app without this rule** show the time they arrived. Android and Windows need the same rule and a PSC version that has the addition below.

**PSC needs one addition:** beside the one extra file (9.7), one extra folder by exact path. Only `.json` files directly inside it sync, with their conflict copies. They do not count toward the deletion limit and are not listed as removed notes.

Known limits: the file grows by about 100 bytes a note, which may need splitting for a very large library. Two different files with identical bytes share the earlier date. Dates already lost cannot be brought back.

Testing level 3, with one test for each: a received note keeps its date; a renamed one does too; a note edited on the other side gets the new date; notes from before this rule are covered on the first sync; a damaged file changes nothing; text and bytes are never touched; a sync that only sets dates sends nothing on the next one; two open devices with nothing to send make no commits.
