# AL-4 evidence

Synthetic notes only. No account names, repository names, tokens or codes.

Each result carries one label, and one label never stands in for another:

- **Simulated:** an error or condition made up inside a test.
- **Folder route:** the app's code and the real PSC library, with two "devices"
  sharing a folder. No network. Says nothing about GitHub.
- **Emulator:** Android on a CI emulator.
- **Real:** GitHub, on the owner's PC and Pixel 7 (Android 17 beta).

All dates are 2026-12-08. Times are UTC.

## Automated results

| What | Label | Result |
| --- | --- | --- |
| Windows tests, 75 (build `3996d51`) | Folder route and simulated, on the PC | Passed |
| Android tests, 68: sync 42, saving 10, screens 8, certificate 8 | Folder route and simulated, on the Pixel (separate test app), build `3996d51` | 67 passed; the opt-in live network probe was skipped |
| Windows tests, 81 (build `22fadc3`, after merging main) | Folder route and simulated, on the PC | Passed |
| Android device tests, 73 (code of `6eeba29`; later changes are comments and docs) | Folder route and simulated, on the Pixel (separate test app) | 72 passed; the opt-in live network probe was skipped |
| CI (five checks) incl. the backup check, run 49042166147 at `cd10eb5` | Emulator (API 26 and 37) | **Passed**: 74/74 Android tests on both; the backup check's positive control caught a file on both |

## Found on the real phone

- **Real (probe).** Before the fix, a sign-in request from the Pixel failed at
  once as "offline" although Wi-Fi was validated. Cause and fix: D-024. After the
  fix the same request, with a made-up client ID, reached GitHub and was rejected
  by it. No account was used.
- **Real.** A conflict that had already been decided was still reported, and
  would have blocked "Sync, then disconnect" for good. PSC never clears its
  conflict records. Both apps now count only conflicts still waiting. Confirmed
  on the Pixel after updating the app in place, which kept the connection. That
  first rule could also hide a conflict nobody had decided; D-026 replaces it.

## Gate B: real round trip

**Passed.** The Pixel synced first, before the PC had synced at all.

**Before the first connect.** That the repository was empty is inferred from
PSC's bootstrap-only rule (setting up a new repository requires GitHub to answer
409, "empty"). It was not listed directly, and the apps keep no log that would
show it.

**First commit** (Pixel, 08:57:19, `f826c8840f8a93966ef16423ba0f349424c3c0b4`):
`Hello.md`, `Untitled.md`, `Untitled 2.md`.

**How the repository was compared.** The "repository id" is the git blob id PSC
recorded for the last synced version. A git blob id is computed from a file's
bytes, so an equal id means the repository holds the same bytes. The repository
was not listed or downloaded separately.

| Step | Commit | Result |
| --- | --- | --- |
| Pixel sends 3 | `f826c8840f8a93966ef16423ba0f349424c3c0b4` | Sent 3 |
| PC first sync, 09:04:51 | `76cc8ffac7fe34faa3f7b5eb869f854103e4a05e` | Sent 3, received 3, 1 conflict, both versions kept |
| Pixel receives, 09:05:34 | `f89b436efa18a5f825485a3fe9c5129ab074545c` | Received 3 |
| PC and Pixel again, 09:06 | `0196d41e6eab70bf85c808c65300f22b675caf4f`, `acdf7c8fe4f448343162438672d82d78ca78284a` | 0 sent, 0 received |
| Pixel edits and sends, 09:10:06 | `921805567345552804c00d690f830c6af4047ac6` | Sent 1 |
| PC receives, 09:10:31 | `0a7b52c63f802989c2d3b878e8cab2f4b6e341da` | Received 1 |

The six files after the third step, identical on both devices:

| File | SHA-256 (PC and Pixel) | Repository id |
| --- | --- | --- |
| `Hello.md` | `5365aed5769e0db9ad6160b90e3ecfe0787a1d1d5893cdc0d1d2221a0bd411f1` | `463433e9e86650d2ffa06da83c7d1fe565fa5e36` |
| `Untitled.md` | `bdb49a9bc00b9d1e6754d0b3ad67240f5b449aa5350597b688b9723ec407cb20` | `480473c7dc6fe830e0915682e2a4825c8ec04347` |
| `Untitled 2.md` | `3e0ac798a0c7543856a4573df4b53526723b2540963fcecd519cdda58e88517c` | `eba4c1b77f2b909b5df2f33edee4b9a47241f230` |
| `Another name.md` | `73c35d32840c4181d84fbf3c2cf1054ed3070aeed7bf80533ae0be0017d5d685` | `502b7d8ce335aa9b025aee3510562c82492f8a25` |
| `Another note.md` | `fd21fcb16dd71f952497f7b9d51c2f6bab7831548fcc43d369b84d7ddf74b91c` | `78dc5ecc44c94624f864094223bf44b9f47e7012` |
| The PC's conflict copy of `Untitled.md` | `6a5bf4b995cd12a2a5e0d3b0096d9aed703fe08166d0b8431e89dc09070e5ec9` | `e58f1b5bcfb6af2d93d7e5dc664e0d638d7ea8b5` |

The Pixel's edit added one line to `Hello.md` (146 to 165 bytes, nothing else
changed). Both devices then had
`2c57548ab629d55c3325ac5eab0001d8fe2e9b0aa0291bc30cb71516d8de8e4e`, repository
id `4828cdc100ee6fe18e1add4938e659dfc0b47346`.

**Request counts: not recorded.** PSC does not report them and the apps log no
requests.

## Gate B again, on an earlier build

**Passed.** Real. Build commit `7a99062` on both devices, installed over the
earlier build; both stayed connected without signing in again.

| Step | SHA-256 (PC and Pixel) | Repository id |
| --- | --- | --- |
| PC adds a line to an LF note, sends 1; Pixel receives 1 | `3d8ab183def1232f1bd7c4dfad8bd46b93a78624cc4f77011b43cb5c40cf3136` | `b05c61541236d22dd0450e8fbfd82e2075e070b6` |
| Pixel adds a line to a CRLF note, sends 1; PC receives 1 | `3026d640311f6b75d449c871ba4f69fb53984594379c6d955e51b3949b7eff6f` | `6b0a2aad5d3e9df047a6cd55ac347fe337440b7d` |

All 14 notes then matched on both devices. The line break typed on the Pixel was
LF inside the CRLF note, a known editor limit from AL-3; existing lines kept
their CRLF.

## Final build: round trip and conflicts

**Passed.** Real. Code build `c622b8a` on both devices (Pixel APK SHA-256
`d9a9e1f6e2d2d7ece7e9a6e8e1633d9c042d53888ad3bf9854fcac012e7647b6`), installed
over the earlier build; both stayed connected.

| Step | SHA-256 (PC and Pixel) | Repository id |
| --- | --- | --- |
| PC adds a line to an LF note, sends 1; Pixel receives 1 | `baaf046513045098a87440f89b07c028b984f7eaabfc2cf118639f43f9a469ae` | `f6f0aeb67fcd6c85a23dc7cbdfa73f87584b17cc` |
| Pixel adds a line to a CRLF note, sends 1; PC receives 1 | `7fffbf6b81c0adde9186e9e5f57d15e789819b13f7bf7244f83462eb2f9158a5` | `c11cf2fea05496d686b3a1b4e834873664c08427` |

All 23 notes then matched on both devices, with equal repository ids.

| Case (Real, `c622b8a`) | Result |
| --- | --- |
| "Sync, then disconnect" with a conflict waiting (PC) | Passed: stayed connected and said why |
| "Keep both" (PC) | Passed: no file changed, nothing left to review |
| Edit against edit, both online, Pixel syncs second | Passed: both versions kept |
| "Keep this device's version" on the Pixel straight after that sync | Passed: the copy left both devices; all files identical (`af35a7c9590a38d8895307de683dd94d58d30d1f8e96fc996abbc45a6e9d8fb5`) |
| "Dismiss" on a conflict whose copy was deleted on the PC (Pixel) | Passed: asked first, no file changed, entry gone, next sync moved nothing |

In the "Keep this device's version" run here, the PC had already received the
copy. The same case where it had not passed on the previous build, `b640785`.

## Gate C: live checks

Rows below ran on `7a99062` unless they say otherwise. The code changed after
that only for conflict copies (D-027) and the Stop message (D-028).

| Case (Real) | Result |
| --- | --- |
| CRLF, byte-order mark and LF bytes | Passed: same SHA-256 on both devices |
| Delete from the PC, then from the Pixel | Passed. The receiving device keeps the removed note in PSC's private recovery folder, not in the Recycle Bin or Recently Deleted |
| Restore and resync (Recycle Bin on the PC, Recently Deleted on the Pixel) | Passed: back on both with the same bytes, not removed again after two syncs |
| Rename | Passed |
| Edit against delete | Passed: the edited note came back on both |
| Edit against edit, both online | Passed: both versions kept |
| Deciding a conflict ("Keep this device's version", Pixel) straight after the sync that made it | **Failed** here; fixed by D-027 and passed on `c622b8a` (above). See below |
| Deciding a conflict ("Keep both", PC) | Passed: no file changed, nothing left to review |
| "Dismiss" on a conflict whose copy is gone (Pixel) | Passed: no file changed, entry no longer listed |
| Second sync transfers nothing | Passed |
| App ended while sending 60 notes (PC) | Passed: nothing recorded as synced; the next sync sent all 60 |
| Stop while sending (PC) | **Did not stop**: pressed during the final upload, the sync ran to the end and reported "Sent 60". Now stated in the app (D-028); that message has not been tried live |
| Stop while receiving (Pixel) | Passed: "The sync was stopped before it finished"; no note changed |
| App ended while receiving (Pixel) | Passed: all 60 notes were whole but not yet recorded; the next sync recorded them, with no duplicates |
| Removing many notes (60 of 83) | Passed on both devices: asked first; "Cancel" removed nothing; "Remove" removed them |
| "Sync, then disconnect" with a conflict waiting (PC) | Passed: stayed connected and said why |
| Repository holds only Library notes | The 23 paths PSC recorded on the PC are its 23 notes, and all 23 repository ids match the local bytes. The repository itself was not listed, and PSC's own records in it are not in this check |
| Edit against edit, Pixel offline (airplane mode), `c622b8a` | Passed: the app said it was offline and changed nothing but the typed note; after reconnecting, both versions were kept; "Keep both" left the devices identical (27 notes) |
| Network lost while the Pixel was receiving 40 notes, `c622b8a` | Notes safe, **wrong message**: it blamed the device's storage, not the network. Nothing had changed; the next sync received all 40 and the devices matched (67 notes). See below |
| Removing many notes again (40 of 67), `c622b8a` | Passed: both devices asked, then removed them (27 notes, identical) |
| Disconnect and reconnect | Pending, needs the owner |
| Expired sign-in | Simulated only; live revocation not agreed |

The interrupted-sync and removal checks used 60 throwaway notes of about 20 KB.

### Deciding a conflict too early

PSC writes a conflict copy during a sync but does not add it to its list of
local files until the next scan. A copy deleted before then is never seen as
deleted: it stays in the repository and on the other device, and it is not
downloaded again. Reproduced on the folder route with a temporary Windows test:
it fails without a sync between the conflict and the choice, and passes with
one. The permanent choice tests did not sync after choosing, so they did not
catch it.

Fixed by D-027. Folder route, both platforms: the choice tests now sync both
devices afterwards and compare every file; new tests cover deciding straight
after the sync, a second pass that is offline or stopped (choices, delete and
rename held), and an unreadable list.

### Network lost mid-sync shows a storage message

Seen once, on the Pixel. Reading PSC at the pinned commit suggests why: a
request that fails after the connection was made is a transport "failed"
error (`psc-transport`), and the GitHub adapter reports any transport error
other than offline, connection or timeout as a storage error
(`psc-github/src/adapter.rs`, `adapter_error`). The app then shows its storage
message. The contract (section 7) expects the offline message when the network
is gone. The exact internal error was not logged. Not changed.

## Second delete after a restore (PSC fix)

**Real, old build (`c622b8a`, PSC `429f89f`).** One new synthetic note: made on
the PC, deleted on the Pixel (PC removed it), restored on the Pixel (PC received
it), deleted again. The PC's sync then said "Sent 0, received 0, removed 0,
renamed 0." and kept the note. The bug, reproduced on purpose.

State on the PC before updating (last sync 20:35:20): note, local index and
last-synced record all `sha256:50c289e54fe176c1c0e070235c722a5b4927abc5d84faed7ba61c889946157ed`;
no pending journal entry; one safety copy with those bytes, from the first
removal (name starts `3662414eb0a5`). Installing the new build and opening it
left this unchanged.

**New build (`3996d51`, PSC `1107ca2`).** Windows 75 tests and Android 68 on the
Pixel passed as listed above. The PC upgrade sync passed in the owner's run (build 3996d51): the earlier test note
was removed and a recovery copy of it was kept.

### "Stopped" without anyone asking

On the old build, three of the PC's syncs during that setup said "The sync was
stopped before it finished. Your notes are safe." One was timed at about 3
seconds, far inside the 120 second limit. The automation never pressed Stop.
Nothing changed on the PC, and the next try worked. Cause unknown.

Checked and ruled out: a second press by the automation or by the button's
wiring (one press per run, one click handler); closing a message; cleanup of old
stop tokens (tests for both on the folder route); window focus; the write hold;
disconnect. In the code, only a Stop request or the time limit gives that
message. Whether "Stopping…" appeared in the 3 second run was not captured.
The same button turns into Stop while syncing, so a person's double click would
stop a sync; nothing shows that happened here.

Since then, a "cancelled" that the app did not ask for says "The sync stopped on its
own after N seconds", so a repeat can be told from a pressed Stop.

## A deleted note came back (owner's run, build 3996d51)

The owner passed every step but one: a note deleted on the Pixel came back around
"Sync, then disconnect". **Open: the cause is not confirmed.**

- The 16:01:09 removal on the Pixel is **explained**, and was not a returning
  delete. The repository's commits (owner's screenshots) show the PC renaming the
  first test name to the second at 16:00:38; the Pixel's sync removed the old name
  and received the new one.
- The earlier delete, restore, delete steps **passed**: the Pixel's delete at
  15:57:33 removed that note from the PC at 15:57:52.
- The renamed note was deleted on the Pixel at 16:01:24 and existed there again by
  16:06:30. Neither this delete nor the next reached the PC. **How it came back
  the first time is not established.**
- Deleted again at 16:06:30, it was downloaded at 16:06:49. This is what a phone
  reconnected but not yet synced would do (D-025). Whether that was the order of
  steps is not known.
- Nothing was lost.

Repeat with a new synthetic note, driven by script on both devices, same build:
create on the PC, sync both, delete on the Pixel, **plain** sync, sync the PC, sync
the Pixel. The note stayed deleted on both, and the fingerprints of all 28 other
notes were unchanged. "Sync, then disconnect" was **not** repeated: reconnecting
needs the owner's sign-in.

Follow-up with a temporary test (simulated GitHub, PSC 1107ca2, not committed):

| Case | Result |
|---|---|
| Delete, sync | Stays deleted on both devices |
| Delete, sync, disconnect, reconnect | Stays deleted |
| GitHub changes mid-sync | Sync fails, the retry removes the note |
| Reconnect, delete **before the first sync**, sync | **The note comes back** |
| Rename on the other device | The receiver keeps a removal copy of the old name |

The fourth case matches the owner's description and the phone's final state, but the
order of the owner's steps is not confirmed. The last case is what happened at
16:01. The live "Sync, then disconnect" run was not repeated.

### Second look (Sonnet, 2026-12-12): cause still not established

- A temporary test in a read-only copy of PSC at 1107ca2 (not committed, PSC not
  changed) ran the owner's earlier steps on two simulated devices sharing a folder:
  delete, restore with the same text, rename on the other device, delete the new
  name, sync both. **The note stayed deleted on both.** So PSC matching the new
  name to the old deletion record is not the cause.
- The same sequence is now a permanent test on both apps
  (`ADeletedRestoredAndRenamedNoteStaysDeletedWhenDeletedAgain`). It passed in CI
  (run 49042166147), Windows and both emulators.
- The reconnect-and-delete-before-syncing case is the only one that reproduced the
  symptom. It is now held by D-030 and covered on both apps
  (`AfterReconnectingRemovalsWaitForASyncAndThenTravel`). Whether the owner did
  that at 16:01:24 is not known, so **this is a likely explanation, not a
  confirmed one.**
- The temporary GitHub-route cases 3 and 5 (GitHub changing mid-sync; a removal
  copy of the old name on a rename receiver) need PSC's simulated GitHub, which the
  apps do not have. They stay in PSC's court (AL-5 follow-up), not copied here.
- What would settle it, from the owner, on a new synthetic note: write down for each
  step on the Pixel the time, whether the app said **Connected**, whether **Sync
  now** or **Sync, then disconnect** was used, and whether the note was deleted from
  the list or from Recently Deleted. Screenshots of the repository commits for the
  window would show whether the delete ever reached GitHub.

### Change made (D-030)

The owner chose to hold deletes and renames until the first sync after connecting.
The failed checklist step stays failed for build 3996d51, the one the owner tested. The fix is **not yet checked on real GitHub or by the owner**.

| Check (folder route, two simulated devices) | Windows | Pixel 7 (separate test app) |
|---|---|---|
| Reconnected, not synced: delete and rename refused, file unchanged | Passed | Passed |
| After one sync, the delete reaches the other device and stays | Passed | Passed |
| A failed or stopped first sync keeps the hold | Passed | Passed |
| An unreadable saved connection keeps the hold | Passed | Passed |

Run before main was merged: 81 Windows tests, 73 Android device tests (1 skipped:
the real secure connection check) and Android lint.

## Differences from the sync contract

- §4 case 7 (amended, D-025): PSC forgets what was last synced when
  disconnecting, so a delete that was never synced comes back after
  reconnecting. No note is lost. Both apps now offer "Sync, then disconnect".
  Folder route, both platforms: the delete comes back without syncing; it stays
  deleted with syncing; a declined, failed, stopped or incomplete sync, or a new
  conflict, keeps the connection and says why. "Incomplete" is simulated.
- §3: see D-022.
- §3 (amended, D-028): PSC checks Stop and the time limit between steps, but not
  while it publishes its final batch. A large send goes on past Stop until it is
  published, and is then reported as sent. Both apps now say a started upload
  will finish. Simulated, both platforms (a test hook stands in for the batch):
  text typed meanwhile is kept in the private recovery folder and saved to the
  note when the sync ends.
- Not differences, but worth knowing about PSC: every successful sync makes one
  commit (it updates the device's status record) even when no note changed, so
  the two devices never show the same latest commit; and conflict records are
  never cleared.

## Limits

- A network that drops during a sync can be reported as a storage problem.
- "Disconnect without syncing" brings back notes deleted since the last sync
  when reconnecting.
- "Disconnect without syncing" has not been tried on a real device.
- Folder-route ending of the app mid-sync is tested on Windows only; on the
  Pixel it was tried live.
- A PSC conflict copy keeps the same `id:` line as the original.
- Folder-route tests run both "devices" in one process, each with its own
  coordinator, so the cross-process lease is only exercised by the manual
  PC/Pixel runs.
- The backup check runs on API 37 only. The API 31 image stores backup data in a
  form its marker search cannot read (101 files taken, no marker found, as root),
  so the check's positive control cannot pass there; the app's "Backup is not
  allowed" result is still asserted on API 31.
- The time limit on a sync is checked between steps, not inside a request.
- The emulator's phone-to-phone transfer: the backup check passed on API 37,
  where it runs, with its positive control catching a file in both modes. A real
  phone-to-phone transfer is still unverified, and API 26 does not run that part.

## CI (run 48178876733 and after)

- **API 26 job failure:** the log ends with exit status 255 right after "Boot
  completed", 2 seconds after the emulator was ready, with no message. That is adb
  losing its connection to the emulator, not an app test (the same job on API 37
  passed all tests). `apps/android/ci/test-on-emulator.sh` now waits for the device
  and retries only that adb error (up to 4 times) for the setup commands. App tests
  are never rerun. **Not yet checked by a CI run.**
- **Debug APK:** the CI run now keeps `app-debug.apk` as artifact
  `commonplace-debug-apk` for 14 days (`upload-artifact` v7.0.2, pinned commit,
  Node.js 24).
- **Backup positive control, API 37 (that run's log):** in the cloud-backup mode the
  control app `backupopen` was taken ("Files taken: yes"); the real app and
  `backuprules` were not. The transfer simulation gave the same result. The final
  line was "No app files left the device through backup." So the control caught a
  file in both modes and the check can fail. API 26 never reached this check.

## CI actions (Node.js 20 warnings)

Checked 2026-12-08. **Not yet verified by a CI run**; the AL-4 run will do that.
The last finished run before this (48156455152, old pins) showed the warning for
`checkout@v4`, `setup-java@v4` and `setup-dotnet@v4`, plus a notice that
`setup-java@v4` gets no more updates.

| Action | Release | Commit | Runtime |
| --- | --- | --- | --- |
| `actions/checkout` | v7.0.1 | `3d3c42e5aac5ba805825da76410c181273ba90b1` | Node.js 24 |
| `actions/setup-dotnet` | v6.1.0 | `0f4a354dd5547a28c70b7853dbd95d5b67886e73` | Node.js 24 |
| `actions/setup-java` | v6.3.0 | `d1374f8ac74474200d16ef8ecee22c7ae7a51880` | Node.js 24 |
| `EmbarkStudios/cargo-deny-action` | v2.1.5 | `bb119f768ea239e765aeaef5769558d4f21213aa` | Docker, no Node.js |

- Each commit matched its release tag, and each release was the latest one. The
  workflow uses no other actions.
- Runners: Node.js 24 actions need runner 2.327.1 or later; the hosted Windows
  and Linux runners reported 2.338.2.
- Advisories: GitHub listed none for these four actions.
- Signatures: the three `actions/*` commits are signed; the cargo-deny commit is
  not. It is the same commit the old `@v2` tag points to.
- `checkout` v6 keeps its token in a separate file, and v7 refuses fork code
  under `pull_request_target` and `workflow_run`. We use neither trigger.
- `setup-dotnet` v5 and v6 and `setup-java` v5 and v6 change no input we use.
- `setup-java` v6.3.0 no longer turns Java compiler messages into notes on the
  pull request diff. Builds and tests fail as before, so it is left off.
- Permissions, toolchain pins, jobs, emulators and checks are unchanged. No
  warning is hidden by a setting.

### CI runs of the correction batch (Sonnet 5.5, 2026-12-12)
- Run 49018624747 (head bcfe575): all green except the API 26 backup check; 74/74 tests passed
  on both APIs. The adb 255 retry was seen working ("try 1 of 4", then the tests ran).
- Run 49032449492 (head ab23764): Android failed at "Build the PSC Android package" with
  Maven Central HTTP 429. Infrastructure; no test ran.
- Run 49034058429 (head ab23764): Windows and core green; Android 74/74 on API 26 and 37.
  The screen/lock-screen setup reported 0 lock-screen markers on both. The earlier
  "Failed to inject touch input" (run 49016796280, API 26, first test) did not recur; one
  green run is evidence, not proof.
- API 26 backup positive control: the file that nothing holds back is not found. Listing on
  failure: `/data/data/com.android.localtransport` does not exist, `/cache/backup` is empty,
  backup manager is enabled with `android/com.android.internal.backup.LocalTransport`, and
  `bmgr backupnow` said Success with progress lines. So the transport wrote its data
  somewhere the scan does not look (or did not keep it). Not yet known where. The check was
  not weakened or skipped. The failure output now also prints `dumpsys backup` transport
  lines and a path-only search of /data and /cache for the marker; this is unverified until
  the next CI run.

### API 26 backup check: cause found (run 49040465203, head dcb2034)
- Failure output of the diagnostics: the marker was stored at
  `/data/cache/backup/1/_full/org.commonplace.android.backupopen`. On the API 26 image the
  local transport (`android/com.android.internal.backup.LocalTransport`, "Backing up to
  debug-only private cache") keeps its data in `/data/cache/backup`, not `/cache/backup`
  and not `/data/data/com.android.localtransport`. The backup itself worked; the check
  looked in the wrong place. The earlier hypotheses (b) needs `bmgr init` and (c) full
  backup skipped were not the cause.
- Fix: `check-backup.sh` scans `/data/data/com.android.localtransport`, `/cache/backup` and
  `/data/cache/backup` (one list, `transport_dirs`). The check is as strict as before on
  both APIs: the positive control must still see the file, and the real app and the
  rules-only build must still not be taken. Verified by the next run (see HANDOFF).
- Run 49042166147 (head cd10eb5): every job green. Android 74/74 on API 26 and 37. API 26
  backup check: "Scanned 56 stored files", positive control "Files taken: yes", rules-only
  build "Files taken: no", "No app files left the device through backup." API 37 unchanged.

## AL-4 acceptance review (Sonnet 5.5, 2026-12-13)

Revision tested: `cd10eb5` (run 49042166147). The head `82222b2` differs only in
HANDOFF.md and this file (checked with `git diff cd10eb5 82222b2`).

Plan criterion: "PC note appears on phone, phone edit appears on PC; both offline edits
preserved; safe deletion, recovery after interruption, no redundant content transfers
after convergence, disconnect leaves local notes intact".

| Criterion | Evidence | Status |
|---|---|---|
| PC note appears on phone; phone edit appears on PC | Gate B, real GitHub, owner's PC and Pixel | Met (earlier build; not repeated on the final build) |
| Both offline edits preserved | Real conflict test with both versions kept; folder-route tests, both apps | Met |
| Safe deletion | D-025, D-027, D-030; folder-route tests; real delete reached the other device | Met in tests. **Live check of D-030 on a device is pending** (owner checklist A4) |
| Recovery after interruption | Stop and time-limit tests both apps; a live interrupted sync on the Pixel | Met. Android has no killed-process test (limit; AL-5 regression item) |
| No redundant transfers after convergence | Real run: "Sent 0, received 0" after convergence | Met for content. PSC still commits a status record per sync (PSC follow-up) |
| Disconnect leaves local notes intact | Tests both apps; real "Sync, then disconnect" kept all notes | Met. Disconnect without syncing on a real device not tried |
| Returning-note incident | See below | **Unresolved observation** |
| Credential handling | Keystore files in no-backup storage; sentinel test; backup check | Met in tests. D-024 is private-alpha only |
| Windows hardware since D-030 | Not run | **Pending** (needs the PC) |
| Revoked sign-in | Message tested only | **Limit; live test optional, owner's choice** |

### The returning-note incident, classified

- **Confirmed and explained:** the 16:01:09 removal on the Pixel (the PC renamed the
  note at 16:00:38; the Pixel removed the old name and received the new one).
- **Reproduced scenario (held by D-030):** reconnecting, then deleting before the first
  sync, brings the note back. Folder-route tests on both apps now hold the delete.
- **Known limit that could also explain it:** choosing **Disconnect without syncing**
  after a delete, then reconnecting, brings the delete back by design (SYNC_CONTRACT §4
  case 7, D-025). The owner's account says the note came back "around Sync, then
  disconnect", but which button was used was not recorded, so this cannot be excluded.
- **Ruled out in simulation:** delete, restore unchanged, rename on the other device,
  delete the new name stays deleted (PSC 1107ca2 run on two simulated devices, and now a
  permanent test on both apps).
- **Unresolved:** how the note came back at 16:01–16:06. No confirmed application defect
  was found. This is **not marked resolved**. The owner's step-by-step record on the new
  build (checklist "What to report") is what can settle it. Opus's PSC review should
  decide whether a PSC-side cause (the GitHub-route cases in the table above, which the
  apps cannot simulate) needs a test in PSC.

### PSC findings for Opus (not changed by us)

- `disconnect_route` drops `common_base` and `local_index`, so an unsent delete comes back
  after reconnecting (worked around by D-025 and D-030).
- `HttpError::Failed` is reported as a storage error, not a network error (D-029).
- A status record is committed on every sync, even with no changes.
- Conflict records are never cleared (no "resolved" call), so the apps infer waiting ones (D-026).
- Android certificate checking: D-024 sets `SSL_CERT_FILE` from `AndroidCAStore`;
  `rustls-platform-verifier` (or reqwest 0.13) would replace it and needs owner approval.
- The cases that need PSC's simulated GitHub (GitHub changing mid-sync; a removal copy of
  the old name on a rename receiver) belong in PSC's own tests.
- Possible but unproven: a "stopped" sync with no Stop pressed (seen three times on an
  old build; the app now says "stopped on its own after N seconds").
