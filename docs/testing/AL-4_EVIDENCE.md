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
| Windows tests, 51 | Folder route and simulated | Passed, 2026-12-08, on the PC |
| Android tests added after the last device run | Folder route and simulated | Compiled and linted; **not yet run** |
| CI (five checks), with the new backup check | Emulator | **Not yet run** |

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

- §4 case 7: PSC forgets what was last synced when disconnecting, so a delete
  that was never synced comes back after reconnecting. No note is lost. Folder
  route, both platforms (Android not yet run). Awaiting a ruling.
- §3: see D-022.

## Limits

- Folder-route ending of the app mid-sync is tested on Windows only.
- A PSC conflict copy keeps the same `id:` line as the original.
- The time limit on a sync is checked between steps, not inside a request.
- Whether the emulator's phone-to-phone transfer exercises our rules is not
  known until the backup check has run.
