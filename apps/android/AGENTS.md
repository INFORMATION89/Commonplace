# Android app notes for agents

- Build and test with `build.ps1 -Test` and `-DeviceTest` (see `README.md`).
- All note writes go through `NoteStore.kt`. AL-4 wraps that one place in PSC's
  `ManagedFileCoordinator`.
- File work runs on `NotesSession`'s single writer thread, in a scope that is
  never cancelled, so a save started when leaving the app finishes.
- The Compose text field keeps line breaks and byte-order marks as they are
  (`ScreenTest`). Re-check that if the editor control changes.
- Contract: `docs/specs/CORE_API.md`.
