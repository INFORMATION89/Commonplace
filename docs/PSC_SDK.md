# PSC packages

Commonplace syncs through PSC (Personal Systems Coordinator), the owner's own
project. Both apps use packages built from one pinned commit. No package is
committed here, and nothing is downloaded from a package registry.

**Pinned PSC commit:** `f671658784090c34d6758455c8d31c6c9ecb2b93`, the same as the Mac
(`apps/macos/psc-revision`). To move the pin, change it here, in
`.github/workflows/ci.yml` (`PSC_REVISION`) and in the Windows package version in
`apps/windows/Commonplace.Notes/Commonplace.Notes.csproj`.

CI builds both packages itself from that commit.

## Windows

| Item | Value |
|---|---|
| Package | `PersonalSystemsCoordinator` `0.1.0-alpha.gf6716587`, unsigned |
| Built with | `bindings\windows\build-package.ps1 -Architectures x64`, from a clean clone |
| C# bindings | `uniffi-bindgen-cs` revision `e4f18be96ca812571fd85fc39555646158b06b9c` |
| Native library | `psc_ffi.dll`, C runtime linked statically |

CI builds `x64,arm64`; arm64 is compiled
only and has not been run.

## Android

| Item | Value |
|---|---|
| Package version | `0.1.0`, `library-release.aar`, release build |
| Built with | AGP 9.2.1, Gradle 9.4.1, NDK 28.2.13676358, cargo-ndk 4.1.2, android-37.0, build-tools 36.0.0 |
| ABIs | `arm64-v8a`, `x86_64`; minimum API 26 |
| Needs | JNA 5.18.1, kotlinx-coroutines-android 1.11.0, androidx.browser 1.9.0 |
| Permissions | `INTERNET`, `ACCESS_NETWORK_STATE` |

## macOS

The Mac app builds PSC from the commit in `apps/macos/psc-revision`.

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
Disconnecting keeps what was last synced, so a delete that was never synced is
sent after reconnecting. The apps still offer to sync first (D-025).

Until the first sync after connecting finishes there may be nothing shared on
record, so the apps still hold delete and rename until then (D-030). Reconnecting
to the same repository keeps the record. The exception is a device connected
before this pin that has not connected again since: PSC does not yet know which
repository its record belongs to, so a disconnect then loses it and an unsent
delete comes back. No note is lost.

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
