# PSC SDK compatibility (AL-1)

Commonplace does **not** use PSC yet. This records a compile-and-load check, so
AL-4 starts from known versions. Nothing from PSC is committed here.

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

## Open PSC items (before or during AL-4)

- Build and load check for arm64.
- Wrap `NoteStore`'s writes in `ManagedFileCoordinator.WithAccess`, registering
  only app-private folders (it works within one process; Commonplace is already
  single-instance).
- Sign-in, credential storage and a real GitHub round trip. Never log
  `GitHubCredential`: its `ToString()` includes the token.
- Android/Kotlin package (AL-3), including the `trash` crate, which does not
  support Android.
