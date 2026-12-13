# PSC SDK compatibility (AL-1)

Commonplace has validated PSC package loading but does **not** implement authentication or synchronization yet. This records the compile-and-load baseline for AL-4. Nothing from PSC is committed here.

## Checked on 2026-12-07, Windows x64

| Item | Value |
|---|---|
| PSC commit | `429f89fd7a04ff78d994207c207cf1015c13c795` (merge of PSC PR #91; its checks were green) |
| Package | `PersonalSystemsCoordinator` `0.1.0-alpha.g429f89fd`, unsigned |
| SHA-256 | `f3fde0010eba3e8998cac8c117e860a8a6e19072bbbbd750c0f616035a31e8c2` (this local build; a rebuild will differ) |
| Built with | `bindings\windows\build-package.ps1 -Architectures x64` |

Result, with the package temporarily referenced from `Commonplace.App`:

- Built with 0 warnings and 0 errors.
- `psc_ffi.dll` and `commonplace_ffi.dll` were both copied next to the app.
- Inside the running app both libraries loaded, PSC's API checksum checks
  passed, and Commonplace still listed its notes. No PSC feature was exercised.

Both native libraries link the C runtime statically.

## Android, checked on 2026-12-07

| Item | Value |
|---|---|
| PSC commit | `429f89fd7a04ff78d994207c207cf1015c13c795` |
| Package version | `0.1.0` (PSC workspace version), `library-release.aar`, release build |
| AAR used locally | 7,972,101 bytes, SHA-256 `0f3ae3a12c43c2147d9ef52837e6c727174e554b7c74f173533c530ccca02324` |
| Where it came from | PSC CI run `47962153901` ("B20 Android package", passed) on `fd745ae`, whose source tree is identical to `429f89fd` |
| Built with | AGP 9.2.1, Gradle 9.4.1, NDK 28.2.13676358, cargo-ndk 4.1.2, android-37.0, build-tools 36.0.0 |
| ABIs | `arm64-v8a`, `x86_64`; minimum API 26 |
| Its dependencies | JNA 5.18.1, kotlinx-coroutines-android 1.11.0, androidx.browser 1.9.0 |
| Its permissions | `INTERNET`, `ACCESS_NETWORK_STATE` |

The app uses it for a load check only: `uniffiEnsureInitialized()` and cancelling
a `SyncCancellation`. No network, sign-in or sync code. The check passed on a
Pixel 7 (arm64, Android 17 beta, API 37). Commonplace's CI builds the package
itself from the pinned commit and runs the same check on x86_64 emulators.

The app deliberately removes both permissions and leaves out `androidx.browser`,
which only sign-in uses. AL-4 needs all three back.

## Open PSC items (before or during AL-4)

- Windows: build and load check for arm64.
- Wrap `NoteStore`'s writes (Windows and Android each have one) in
  `ManagedFileCoordinator.WithAccess`, registering only app-private folders (it
  works within one process; Commonplace is already single-instance).
- Sign-in, credential storage and a real GitHub round trip. Never log
  `GitHubCredential`: its `ToString()` includes the token.
