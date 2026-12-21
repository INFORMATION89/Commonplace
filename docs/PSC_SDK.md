# PSC packages

Commonplace syncs through PSC (Personal Systems Coordinator), the owner's own
project. Both apps use packages built from one pinned commit. No package is
committed here, and nothing is downloaded from a package registry.

**Pinned PSC commit:** `1107ca2fa17bf3e9d57a6f9c6a2564a5dd33ff2c` (merge of PSC
PR #93; the same source tree as its reviewed head, whose checks were green). To move the pin, change it here, in
`.github/workflows/ci.yml` (`PSC_REVISION`) and in the Windows package version in
`apps/windows/Commonplace.Notes/Commonplace.Notes.csproj`.

CI builds both packages itself from that commit.

## Windows

| Item | Value |
|---|---|
| Package | `PersonalSystemsCoordinator` `0.1.0-alpha.g1107ca2f`, unsigned |
| Local build used for testing | 4,958,219 bytes, SHA-256 `960ad67b4286db97fe1ae919fe16c99b3cc499137184f457b0924e974fee3c68`, x64 only |
| Built with | `bindings\windows\build-package.ps1 -Architectures x64`, from a clean clone |
| C# bindings | `uniffi-bindgen-cs` revision `e4f18be96ca812571fd85fc39555646158b06b9c` |
| Native library | `psc_ffi.dll`, C runtime linked statically |

A rebuild gives a different SHA-256. CI builds `x64,arm64`; arm64 is compiled
only and has not been run.

## Android

| Item | Value |
|---|---|
| Package version | `0.1.0`, `library-release.aar`, release build |
| Local copy used for testing | 7,975,729 bytes, SHA-256 `5373640985ce504aa5990eb8ea9bc585207b09f0cb1de43a09903689f5362e02` |
| Where it came from | PSC CI run `48149391446` ("B20 Android package", passed) on `b360f18`, whose source tree is identical to the pinned commit |
| Built with | AGP 9.2.1, Gradle 9.4.1, NDK 28.2.13676358, cargo-ndk 4.1.2, android-37.0, build-tools 36.0.0 |
| ABIs | `arm64-v8a`, `x86_64`; minimum API 26 |
| Needs | JNA 5.18.1, kotlinx-coroutines-android 1.11.0, androidx.browser 1.9.0 |
| Permissions | `INTERNET`, `ACCESS_NETWORK_STATE` |

## macOS

Not integrated yet. The Mac app has no sync code and opens only its evaluation
library. PSC's plan for Mac sync, with the ordered tasks and the owner's
decisions, is in PSC's
[`docs/MAC_SYNC_HANDOFF.md`](https://github.com/INFORMATION89/Personal-Systems-Coordinator/blob/main/docs/MAC_SYNC_HANDOFF.md)
(proposed in [PSC #96](https://github.com/INFORMATION89/Personal-Systems-Coordinator/pull/96)).
It starts with PSC #94 and the pin bump that the AL-5 handoff describes on
branch `claude/al-5-beta-prep`.

## How the apps use it

- One `ManagedFileCoordinator` per process, registered with exactly the Library
  and `State/psc`. Every change to the Library holds its lease.
- Sign-in uses GitHub's device flow. The credential goes only to
  `CredentialManagerServices` (Windows) or `KeyStoreServices` (Android).
- Never log `GitHubCredential`: its text form includes the token.
- The behaviour the apps rely on is in [the sync
  contract](specs/SYNC_CONTRACT.md).

## Setting up the GitHub repository

At the pinned revision, the first device can set up only a **new, empty,
private** repository (no README, `.gitignore` or licence), chosen in the GitHub
App installation. Tick "This repository is new and empty" on that device only.
Every other device joins the same repository and branch with the box unticked.
Disconnecting forgets what was last synced, so a delete that was never synced
comes back after reconnecting. The apps offer to sync first (D-025).

PSC follow-up: keeping tombstones (or the last-synced record) across a
disconnect would let such a delete be published after reconnecting.

The same applies after reconnecting: until the first sync finishes there is no
`common_base`, so a note deleted or renamed in between is downloaded again. Seen
with a temporary test against a simulated GitHub at PSC `1107ca2`: connect, delete
the local file, sync; the file returns. The apps hold both actions until then
(D-030). PSC follow-up: add that case as a known-behaviour test, or keep the record
across a reconnect.

## Other PSC follow-ups

- PSC never clears a conflict record and has no "resolved" call, so every
  conflict a device has ever had is reported again, and a record has no id or
  time. The apps work out for themselves which ones still wait (D-026). A resolve
  call, or an id per conflict, would replace that.
- A conflict copy is not added to PSC's local index until a later sync scans
  it, so deleting it before then is never published. The apps hold the copy until
  then (D-027). PSC follow-up: index the copy when it is written. Downloaded,
  renamed and restored files are indexed at once.
- Stop and the time budget are not checked while a batch of uploads is being
  published, so a large send can run past both. PSC follow-up: check them there.
- A request that fails after connecting (`HttpError::Failed`) is reported as a
  storage error (`psc-github` `adapter_error`). PSC follow-up: report it as a
  network error (D-029).
- Every successful sync commits the device's status record, even when no note
  changed, so repository history grows with each sync.

## Second delete after a restore (fixed in PSC 1107ca2)

At `429f89f`, a note that was deleted, put back unchanged and deleted again
stayed on any device that had received the first deletion, and that sync
reported nothing. No note was lost. PSC pull request 93 fixes it: the newest
deletion record is used and every removal gets its own safety copy.
`ASecondDeleteAfterARestoreTravels` covers it on the folder route.

A device already affected needs no cleanup:

- If it last synced no more than a day after the second deletion, its next sync
  removes the note.
- Later than that, it keeps the note and says "Shared copy disappeared; your
  copy was kept." Deleting it on that device settles it.

PSC follow-up: an old deletion record outlives a restore. If the restored note
is then removed from GitHub by hand within about a day of the first deletion,
every device moves its copy to PSC's recovery folder.

## Known PSC problem on Android

At `429f89f`, PSC trusts no certificate authority on Android, so every GitHub
request fails and is reported as `Offline`. The app works around it in
`TrustedRoots.kt` (D-024). PSC follow-up: use Android's own certificate check
(for example `rustls-platform-verifier`) and test one real connection from
Android.
