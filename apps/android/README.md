# Commonplace for Android

A small Jetpack Compose app on the shared Rust core: a list of notes, the shared
writing editor, Recently Deleted and sync with a private GitHub repository
through PSC ([how sync behaves](../../docs/specs/SYNC_CONTRACT.md)). Nothing is
sent until you connect, and nothing syncs until you tap Sync now. Notes open in
the shared CodeMirror writing page: the `editor/` sources are packaged into the
APK, and AndroidX WebKit hosts them.

## A2 writing preview

Model: GPT-6.2-sol · [A2 verification](../../docs/testing/ANDROID_A2.md)

**Commonplace A2 Preview** uses `org.commonplace.android.a2` and a separate
synthetic library. APKs for A1 and A2 can remain installed together. The main app
now uses the same writing page; the A2 preview stays as a separate install for
comparing builds. For A2, install Node 24 and npm 11 in addition to the Android
prerequisites below. The build compiles the repository's locked shared editor to a
local HTML asset.

```powershell
pwsh apps/android/build.ps1 -A2 -Test
pwsh apps/android/build.ps1 -A2 -Install -Serial <serial>
```

The APK is at `<build folder>/gradle-build/app/outputs/apk/a2/app-a2.apk`.
The existing `-DeviceTest` suite still drives the separate instrumented app.

Search for **charger**, open Work’s **Trip**, select words and tap Bold. Use
**More** to switch between editable Markdown source and Live Preview and to
choose the formatting toolbar placement. Android Back can first dismiss the
keyboard. Back in the note toolbar saves and returns to the search results.
The title at the top of the page is editable. Typed slash stays as Markdown
text in A2. Use the formatting toolbar and the More menu for commands.

## A1 evaluation preview

Model: GPT-6 · 2026-12-18 · [Review notes](../../docs/testing/ANDROID_A1.md)

Use **Commonplace A1 Preview** (`org.commonplace.android.a1`) for invented notes only.
It installs beside Commonplace, W1 and the isolated test app. The A1 source set includes
the starter library. The single writer stages it before the first vault open and publishes
the folder atomically. An existing library, even an empty one, is left alone.

After the setup below, run in PowerShell from the repository root.

```powershell
pwsh apps/android/build.ps1 -A1 -Test -DeviceTest -Serial <serial>
pwsh apps/android/build.ps1 -A1 -Install -Serial <serial>
```

Keep `-A1` on the install command. Without it, `-Install` targets the regular debug app.
The preview is `<build folder>/gradle-build/app/outputs/apk/a1/app-a1.apk`.
Check the installed identity with `adb -s <serial> shell pm path org.commonplace.android.a1`.

Search for **charger**, scroll to the two **Trip** rows, then open **Work**.
Back dismisses the keyboard first if it is visible. Back from the note saves and
returns to the same search. Removing the word leaves **Family** visible. Try the
Clear search button after a query with no matches. Tap More or hold a row for
Rename and Delete. Ctrl+F focuses search and Ctrl+N creates a note in this list.

The normal A1 launch tries Haze over the scrolling Compose list on supported devices.
For a comparison, launch a fresh activity with the stock header. Do this from the
list, with edits saved. Omit the extra to return to the usual header.

```sh
adb -s <serial> shell am start -S -n org.commonplace.android.a1/org.commonplace.android.MainActivity --ez plainHeader true
```

## What you need

- The Android SDK with platforms `android-37.1` (app) and `android-37.0` (PSC), build-tools `36.0.0` and NDK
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
| `WritingHost.kt` | The writing page's host: opening, saving, commands, recovery. |
| `EditorPage.kt` | The WebView that serves the packaged editor page. |
| `ui/` | The screens, including `WritingScreen.kt`. Words are in `res/values/strings.xml`. |
| `AppConfig.kt` | Delays and folder names. |

Versions are pinned in `gradle/libs.versions.toml`.
