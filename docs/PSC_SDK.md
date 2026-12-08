# PSC packages

Commonplace syncs through PSC (Personal Systems Coordinator), the owner's own
project. Both apps use packages built from one pinned commit. No package is
committed here, and nothing is downloaded from a package registry.

**Pinned PSC commit:** `429f89fd7a04ff78d994207c207cf1015c13c795` (merge of PSC
PR #91; its checks were green). To move the pin, change it here, in
`.github/workflows/ci.yml` (`PSC_REVISION`) and in the Windows package version in
`apps/windows/Commonplace.Notes/Commonplace.Notes.csproj`.

CI builds both packages itself from that commit.

## Windows

| Item | Value |
|---|---|
| Package | `PersonalSystemsCoordinator` `0.1.0-alpha.g429f89fd`, unsigned |
| Local build used for testing | 4,954,837 bytes, SHA-256 `e4d68935595fda8394a59cfe94f8600c174dfca45368f47c2bb431134b05c0c7`, x64 only |
| Built with | `bindings\windows\build-package.ps1 -Architectures x64`, from a clean clone |
| C# bindings | `uniffi-bindgen-cs` revision `e4f18be96ca812571fd85fc39555646158b06b9c` |
| Native library | `psc_ffi.dll`, C runtime linked statically |

A rebuild gives a different SHA-256. CI builds `x64,arm64`; arm64 is compiled
only and has not been run.

## Android

| Item | Value |
|---|---|
| Package version | `0.1.0`, `library-release.aar`, release build |
| Local copy used for testing | 7,972,101 bytes, SHA-256 `0f3ae3a12c43c2147d9ef52837e6c727174e554b7c74f173533c530ccca02324` |
| Where it came from | PSC CI run `47962153901` ("B20 Android package", passed) on `fd745ae`, whose source tree is identical to the pinned commit |
| Built with | AGP 9.2.1, Gradle 9.4.1, NDK 28.2.13676358, cargo-ndk 4.1.2, android-37.0, build-tools 36.0.0 |
| ABIs | `arm64-v8a`, `x86_64`; minimum API 26 |
| Needs | JNA 5.18.1, kotlinx-coroutines-android 1.11.0, androidx.browser 1.9.0 |
| Permissions | `INTERNET`, `ACCESS_NETWORK_STATE` |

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

## Second delete after a restore (open, PSC 429f89fd)

A note is deleted, put back unchanged, then deleted again. A device that
received the first deletion keeps the note, and its sync reports nothing.
Reproduced on the folder route (`ASecondDeleteAfterARestoreTravels`, skipped
until PSC is fixed) and seen once through GitHub. No note is lost.

It needs the first deletion's record to still be in use: the affected device
last synced no more than a day after that first deletion.

Cause, from reading `psc-core/src/sync/deletion.rs`:

- `DeletionHistory::matching` returns the first record with the same path and
  content, which is the older one.
- `remove_incoming` names the safety copy from that record, so the name equals
  the first removal's. `finish_local` finds both the note and a safety copy,
  takes the note for a new one and keeps it.

Proposed fix (not applied; changing PSC needs the owner's approval):

1. `matching` returns the newest matching record by `deleted_at`.
2. `remove_incoming` adds the cycle's time to the safety copy's name, so each
   removal has its own, as PSC `docs/ARCHITECTURE.md` already asks ("a unique
   staging destination"). The journal stores the name, so recovery after an
   interruption is unchanged. This is the change that fixes the bug.
3. PSC tests: delete, restore, delete between two devices ends with the note
   gone from both (memory, folder and GitHub adapters); the same with an
   interruption after the safety copy is made; `matching` picks the newest of
   two records.

No change to the deletion record, journal, host interface or report formats.

To decide in PSC: an old record also outlives the restore. If the restored note
is later removed outside PSC (by hand on GitHub) within the same day, the old
record would remove it from every device, recoverably. Today some devices do
that and others keep it. Forgetting matching records when a note is published
again would close this.

Devices already affected need no cleanup (from reading the code, not tested):

- If the affected device last synced no more than a day after the second
  deletion, the fixed PSC removes the note on its next sync.
- Later than that, PSC keeps the note and says "Shared copy disappeared; your
  copy was kept." on each sync. Deleting it on that device settles it.
- Old safety copies can stay; with the new names they are never matched.

## Known PSC problem on Android

At `429f89f`, PSC trusts no certificate authority on Android, so every GitHub
request fails and is reported as `Offline`. The app works around it in
`TrustedRoots.kt` (D-024). PSC follow-up: use Android's own certificate check
(for example `rustls-platform-verifier`) and test one real connection from
Android.
