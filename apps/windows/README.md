# Commonplace for Windows

A native WinUI 3 app: a list of notes and a plain Markdown editor, on the shared
Rust core.

## What you need

- Windows 10 1809 or later (developed on Windows 11, x64)
- [Rust](https://rustup.rs) (the exact version installs itself from `rust-toolchain.toml`)
- .NET 8 SDK
- Visual Studio Build Tools with "Desktop development with C++" (for arm64, also
  the ARM64 C++ tools)
- Git

The first build downloads packages and compiles the binding generator, so it
takes several minutes.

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
| Recovery copies and crash log | `%LOCALAPPDATA%\Commonplace\State\` |

To try the app without touching those, set `COMMONPLACE_DATA_DIR` to an empty
folder before starting it.

## Layout

| Project | Contents |
|---|---|
| `Commonplace.App` | Window, XAML, single-instance start. Settings for looks are in `DesignTokens.xaml`. |
| `Commonplace.Notes` | View model, `NoteStore` (every write goes through it), line-ending handling. Settings are in `AppConfig.cs`. |
| `Commonplace.Tests` | MSTest tests against a temporary library. |

The generated C# bindings are never edited by hand or committed.
