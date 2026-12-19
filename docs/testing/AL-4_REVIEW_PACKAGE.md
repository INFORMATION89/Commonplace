# AL-4 review package for Opus

Author: Claude Sonnet 5.5, 2026-12-13. This is a request for independent review. The author
does not approve their own safety review.

## 1. Revision

- PR #13 (ready for review), branch `claude/al-4-psc-sync`, PSC pinned at `1107ca2`.
- Device evidence: `cd10eb5`, CI run 49042166147, all checks green. The head has since
  gained Android sync wiring and the starter seed, so the device rows below are still
  for `cd10eb5`.
- Head `282af98` merges current `main`; CI run 50480407219 is green on it.
- Independent safety review at `282af98`, 2026-12-19, Model: SubQ Savant 1.4 Free
  (a fresh session, not the implementer): **CHANGES REQUIRED**. Its hold-release
  finding is fixed by `SawEverything`/`sawEverything`, which now decides the D-030
  hold, the D-027 hold and the disconnect reason together.
- PR #12 (docs reconciliation) head `15a4b76` is an ancestor of PR #13. Nothing is lost.

## 2. What changed (AL-4)

PSC sync on Windows and Android, folder route and GitHub route; D-022 to D-030 safeguards; Android
Keystore credential store (`noBackupFilesDir`, excluded from backup); D-024 system-CA bridge;
sync UI with Stop, disconnect offer (D-025), deletion hold (D-030); CI emulator and backup checks.

## 3. Test evidence

| Check | Result |
|---|---|
| Core fmt/clippy/test (2 platforms), licences | Passed |
| Windows app tests | Passed |
| Android 74/74 on API 26 and 37 | Passed |
| Backup check, both APIs (positive control catches a file) | Passed |

Details: [AL-4_EVIDENCE.md](AL-4_EVIDENCE.md). Nothing here was run on a physical device by CI.

## 4. Outstanding data-safety concerns (not resolved)

1. **Returning deleted note, first occurrence: cause not established.** The 16:01:09 removal is
   explained. The return is a known limit of "Disconnect without syncing" (PSC drops its
   bookkeeping on disconnect) and cannot be ruled out. A second occurrence is covered by D-030.
2. D-030 has not been tried on a real device. Windows hardware has not been used since D-030.
3. Three syncs said "stopped" with no Stop press on an old build; cause unknown.
4. No killed-process test on Android.

## 5. Android credential and certificate handling (please review)

- Token in Android Keystore-wrapped storage under `noBackupFilesDir`; never logged; backup and
  transfer rules exclude it. CI backup check proves a canary file is excluded and that the check
  can see a file at all.
- D-024: `SSL_CERT_FILE` set from system CAs (`TrustedRoots.kt`). Bypasses the platform
  TrustManager and Network Security Config; read once per process; process-wide.
  **Private alpha only. AL-5 blocker**; replacement (`rustls-platform-verifier` or reqwest 0.13)
  needs the owner's dependency approval.

## 6. Deletion, restoration and conflict recovery

D-025 (offer to sync before disconnect), D-026 (conflicts inferred, never cleared in PSC), D-028
(Stop does not interrupt the final upload), D-030 (hold delete/rename until the first sync after
connecting). Regression test on both apps: delete, restore, rename elsewhere, delete again stays
deleted. Remaining weakness is PSC's `disconnect_route` dropping `common_base` and `local_index`.

## 7. PSC findings (for Opus, not changed)

`disconnect_route` drops state; `HttpError::Failed` reported as a storage error; status commit on
every sync; conflict records never cleared; Stop cannot interrupt the final upload; GitHub-route
cases (remote changes mid-sync, removal copy on rename receiver) need PSC's simulated GitHub.

## 8. Unverified on physical devices

D-030 hold messages; disconnect/reconnect; Stop wording; Windows part B entirely; revoked or
expired sign-in (optional, owner must approve); real phone-to-phone transfer; Narrator, keyboard,
high contrast on Windows.

## 9. Recommendation

PR #13 is **ready for your independent safety review, not ready for integration.** Integration
needs: owner's Pixel checklist A passed, Windows checklist B passed (pending, PC not available),
your review on record, and the owner's explicit merge approval. D-024 remains the AL-5 blocker.
Please state clearly whether you accept concern 1 as a known limit or want it closed first.

Model: Claude Sonnet 5.5
