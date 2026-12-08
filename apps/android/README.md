# Commonplace for Android

A small Jetpack Compose app on the shared Rust core: a list of notes, a plain
Markdown editor, Recently Deleted and sync with a private GitHub repository
through PSC ([how sync behaves](../../docs/specs/SYNC_CONTRACT.md)). Nothing is
sent until you connect, and nothing syncs until you tap Sync now. The editor is a
temporary alpha text field, not the planned CodeMirror editor.

## What you need

- The Android SDK with platform `android-37.0`, build-tools `36.0.0` and NDK
  `28.2.13676358` (Android Studio is not needed)
- JDK 17 or newer
- [Rust](https://rustup.rs), then in the repository folder:
  `rustup target add aarch64-linux-android x86_64-linux-android`
- `cargo install cargo-ndk --version 4.1.2 --locked`
- The PSC Android package, `library-release.aar` ([how it is
  pinned](../../docs/PSC_SDK.md)). It is not in this repository. CI builds it from
  the pinned commit; `.github/workflows/ci.yml` shows the commands.

Set `JAVA_HOME`, and `ANDROID_HOME` if the SDK is not in the usual place.
`COMMONPLACE_BUILD_DIR` moves build output off the system drive, and
`COMMONPLACE_PSC_AAR` points at the PSC package (default:
`<build folder>/psc-aar/library-release.aar`).

## Build, test, install

From the repository root, in PowerShell. `adb devices` shows a device's serial.

```powershell
powershell -ExecutionPolicy Bypass -File apps\android\build.ps1 -Test
```

```powershell
powershell -ExecutionPolicy Bypass -File apps\android\build.ps1 -Install -Serial <serial>
```

```powershell
powershell -ExecutionPolicy Bypass -File apps\android\build.ps1 -DeviceTest -Serial <serial>
```

```powershell
powershell -ExecutionPolicy Bypass -File apps\android\test-core-on-device.ps1 -Serial <serial>
```

The debug app is `<build folder>/gradle-build/app/outputs/apk/debug/app-debug.apk`.
The default build folder is `%LOCALAPPDATA%\Commonplace-dev`.

- `-DeviceTest` installs a separate `.instrumented` copy of the app and removes it
  afterwards, so the app holding your notes is left alone. The phone must be
  unlocked with the screen on.
- `ci/test-on-emulator.sh` boots an emulator and runs all of the above plus the
  backup check (`ci/check-backup.sh`). It is written for the Linux CI machine.
  Never run the backup check on a real phone: it changes backup settings.
  A failed test run is never repeated; it prints any native crash Android
  recorded (`ci/print-crash.sh`).
- CI creates its emulators with pinned command-line tools and stops if the
  emulator's target does not match its image. The runner's older tools (12.0)
  wrote `target=android-0` for API 37.0, which broke the emulator's graphics:
  Android's system process then aborted in `mapper.ranchu`
  (`!hasReadColorBufferDma`) when the app left the screen. Same cause and fix:
  [Maestro PR 3546](https://github.com/mobile-dev-inc/Maestro/pull/3546).

## Filling in the connect form

The repository and GitHub App client ID are never committed or built into the
app. To avoid typing them on a phone, a developer can write them to the installed
debug app from a private file. Open the app once, then:

```powershell
Get-Content -Raw sync-defaults.json | adb -s <serial> shell "run-as org.commonplace.android sh -c 'cat > no_backup/State/sync-defaults.json'"
```

`sync-defaults.json` holds the keys `Owner`, `Repository`, `Branch`, `ClientId`
and `DeviceLabel`. Keep it outside the repository.

## Where data lives

Both folders are private to the app, under its no-backup storage:

| What | Where |
|---|---|
| Notes | `no_backup/Library/` |
| History, Recently Deleted, recovery copies | `no_backup/State/` |
| Sync settings, and PSC's own records | `no_backup/State/` and `State/psc/` |
| GitHub sign-in | Encrypted with a key in the Android Keystore |

Only `Library` is synced.

Uninstalling the app deletes them.

## Layout

| File | Job |
|---|---|
| `NoteStore.kt` | The only door to the core. Every write goes through it. |
| `Document.kt` | The open note: saving, conflicts, rename, delete. |
| `NotesSession.kt` | Screen state, autosave, ordering of file work. |
| `SyncController.kt` | Connect, Sync now, deletions, disconnect (PSC). |
| `ConflictResolver.kt` | What each conflict choice does to the files. |
| `ConflictDecisions.kt` | Which conflicts still wait for the user (D-026). |
| `ui/` | The screens. Words are in `res/values/strings.xml`. |
| `AppConfig.kt` | Delays and folder names. |

Versions are pinned in `gradle/libs.versions.toml`.
