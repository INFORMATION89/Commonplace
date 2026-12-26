# Android app notes for agents

- Build and lint with `build.ps1 -Test` (see `README.md`). The tests need a phone or emulator (`-DeviceTest`); CI runs
  them for level 3 files and when a PR changes `src/androidTest`.
- All note writes go through `NoteStore.kt`. AL-4 wraps that one place in PSC's
  `ManagedFileCoordinator`.
- File work runs on `NotesSession`'s single writer thread, in a scope that is
  never cancelled, so a save started when leaving the app finishes.
- The Compose text field keeps line breaks and byte-order marks as they are
  (`ScreenTest`). Re-check that if the editor control changes.
- Contract: `docs/specs/CORE_API.md`.
- Library behavior: `docs/specs/LIBRARY_UI.md`.
- Design: `docs/DESIGN_MOBILE.md` and `docs/DESIGN_DIRECTION.md`; detailed research in `docs/ANDROID_RESEARCH.md` and `docs/ANDROID_HOME.md`. Check UI changes against `docs/KNOWN_MISTAKES.md`.
