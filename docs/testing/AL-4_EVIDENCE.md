# AL-4 evidence

Synthetic notes only. No account names, repository names, tokens or codes.

Each result carries one label, and one label never stands in for another:

- **Simulated:** an error or condition made up inside a test.
- **Folder route:** the app's code and the real PSC library, with two "devices"
  sharing a folder. No network. Says nothing about GitHub.
- **Emulator:** Android on a CI emulator.
- **Real:** GitHub, on the owner's PC and Pixel 7.

## Automated results

| What | Label | Result |
| --- | --- | --- |
| Windows tests, 54 | Folder route and simulated | Passed, 2026-12-08, on the PC |
| Android sync and editing tests, 37, and certificate tests, 7 | Folder route and simulated, on the Pixel | Passed, 2026-12-08 (the live network probe is opt-in and was skipped in this run) |
| Android screen tests since the last full run | Folder route | **Not yet rerun** |
| CI (five checks), with the new backup check | Emulator | **Not yet run** |

## Found on the real phone

- **Real device, real GitHub (probe).** Before the fix, a sign-in request from
  the Pixel failed at once as "offline" although Wi-Fi was validated. Cause and
  fix: D-024. After the fix the same request, with a made-up client ID, reached
  GitHub and was rejected by it. No account was used.
- **Real device, folder route.** 35 sync and editing tests passed on the Pixel
  (Android 17), after correcting one test's expected file order.

## Gate B: real round trip

**Not yet run.**

- Repository empty before first connect: pending
- First commit, paths only: pending

| Step | Commit | SHA-256 on PC | SHA-256 on Pixel | SHA-256 in repository | Requests |
| --- | --- | --- | --- | --- | --- |
| PC sends a note | | | | | |
| Pixel receives it | | | | | |
| Pixel edits and sends | | | | | |
| PC receives it | | | | | |

## Gate C: live checks

| Case | Result |
| --- | --- |
| Delete from the PC, then from the Pixel | Pending |
| Restore and resync, not removed again | Pending |
| Edit against edit, Pixel offline (airplane mode) | Pending, needs the owner |
| Edit against delete | Pending |
| Rename | Pending |
| CRLF, byte-order mark and LF bytes unchanged | Pending |
| Disconnect and reconnect | Pending |
| Interrupted by Stop, and by ending the app | Pending |
| Network lost mid-sync | Pending |
| Second sync transfers nothing | Pending |
| Repository holds only Library notes | Pending |
| Expired sign-in | Simulated only; live revocation not agreed |

## Differences from the sync contract

- §4 case 7 (amended, D-025): PSC forgets what was last synced when
  disconnecting, so a delete that was never synced comes back after
  reconnecting. No note is lost. Both apps now offer "Sync, then disconnect".
  Folder route, both platforms: the delete comes back without syncing; it stays
  deleted with syncing; a declined or failed sync keeps the connection (in the
  test runs listed above).
- §3: see D-022.

## Limits

- "Disconnect without syncing" brings back notes deleted since the last sync
  when reconnecting.
- The two new disconnect dialogs have not been looked at on screen.
- Folder-route ending of the app mid-sync is tested on Windows only.
- A PSC conflict copy keeps the same `id:` line as the original.
- The time limit on a sync is checked between steps, not inside a request.
- Whether the emulator's phone-to-phone transfer exercises our rules is not
  known until the backup check has run.
