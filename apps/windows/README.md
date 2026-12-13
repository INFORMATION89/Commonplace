# Commonplace for Windows

A native WinUI 3 app: a list of notes and a plain Markdown editor, on the shared
Rust core, with GitHub sync through PSC ([how it
behaves](../../docs/specs/SYNC_CONTRACT.md)).

## What you need

- Windows 10 1809 or later (developed on Windows 11, x64)
- [Rust](https://rustup.rs) (the exact version installs itself from `rust-toolchain.toml`)
- .NET 10 SDK (10.0.100 or a later 10.0.1xx feature band)
- Visual Studio Build Tools with "Desktop development with C++" (for arm64, also
  the ARM64 C++ tools)
- Git

The first build downloads packages and compiles the binding generator, so it
takes several minutes.

## The PSC package (once per pinned revision)

Sync uses PSC, which is not on nuget.org. Build its package from the revision in
[docs/PSC_SDK.md](../../docs/PSC_SDK.md). It is never committed.

With a clone of PSC checked out at that revision, in the clone:

```powershell
powershell -ExecutionPolicy Bypass -File bindings\windows\build-package.ps1 -OutputDirectory "$env:LOCALAPPDATA\Commonplace-dev\psc-nuget" -Architectures x64,arm64
```

The output folder must not exist yet. To keep the package elsewhere, set
`COMMONPLACE_PSC_NUGET` to its folder.

## Build, test, run

From the repository root, in PowerShell:

```powershell
powershell -ExecutionPolicy Bypass -File apps\windows\build.ps1 -Run
```

```powershell
powershell -ExecutionPolicy Bypass -File apps\windows\build.ps1 -Test
```

Options: `-Configuration Debug`, `-Architecture arm64` (build only).

Build output goes to `%LOCALAPPDATA%\Commonplace-dev\`, not into the repository.
The built app is
`%LOCALAPPDATA%\Commonplace-dev\dotnet\bin\Commonplace.App\release_win-x64\Commonplace.exe`.

Core checks, from `core\`:

```powershell
cargo fmt --check
```

```powershell
cargo clippy --all-targets -- -D warnings
```

```powershell
cargo test
```

## Where data lives

| What | Where |
|---|---|
| Notes | `%LOCALAPPDATA%\Commonplace\Library\` |
| Recovery copies, crash log, sync settings and PSC data | `%LOCALAPPDATA%\Commonplace\State\` |
| GitHub sign-in | Windows Credential Manager |

To try the app without touching those, set `COMMONPLACE_DATA_DIR` to an empty
folder before starting it.

To prefill the connect screen on a development machine, put
`State\sync-defaults.json` in the data folder. It stays on this machine; never
commit it.

```json
{ "Owner": "", "Repository": "", "Branch": "", "ClientId": "", "DeviceLabel": "Windows PC" }
```

## Layout

| Project | Contents |
|---|---|
| `Commonplace.App` | Window, XAML, single-instance start. Settings for looks are in `DesignTokens.xaml`. |
| `Commonplace.Notes` | View model, `NoteStore` (every write goes through it), sync and conflict handling, line endings. Settings are in `AppConfig.cs`. |
| `Commonplace.Tests` | MSTest tests against a temporary library. |

The generated C# bindings are never edited by hand or committed.
