# Continue: AL-4 correction batch (Model: Claude Sonnet 5.5, 2026-12-12)

PR #13 (`claude/al-4-psc-sync`) is a draft. Not merged. PSC pin 1107ca2 unchanged. Head: see `git log` (last: "Show where API 26's backup transport keeps files").
Report comment: https://github.com/INFORMATION89/Commonplace/pull/13#issuecomment-7661303275

## Open items
1. **API 26 backup positive control still fails** (CI runs 49018624747 and 49034058429). `/data/data/com.android.localtransport` is absent and `/cache/backup` is empty, yet `bmgr backupnow` says Success. API 37 passes. Cause unknown.
   - The failure output in `apps/android/ci/check-backup.sh` now also prints `dumpsys backup` transport lines and a path-only search of /data and /cache for the marker. This has not been run.
   - Next step: ONE CI run on the branch, read that output, point the scan at the real location. Do not skip or weaken the control.
2. **Owner decision:** do the optional revocation step (part A step 8 in `docs/testing/AL-4_OWNER_CHECKLIST.md`)? B1/B5 depend on it.
3. ScreenTest "Failed to inject touch input" did not recur after the screen/keyguard setup (one green run only).

## CI budget
This batch's two runs are used (49032449492 failed on a Maven Central 429; 49034058429 as above). Any new run needs your approval.

## Where things are
`docs/HANDOFF.md` (current state), `docs/testing/AL-4_EVIDENCE.md` (run log), `docs/testing/AL-4_OWNER_CHECKLIST.md`, PR description.
Not verified: C# and Kotlin tests compile only in CI.
