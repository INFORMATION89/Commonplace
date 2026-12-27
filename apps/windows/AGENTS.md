# Windows app notes for agents

- Build with `build.ps1` and test with `-Test` (see `README.md`).
- All note writes go through `Commonplace.Notes/NoteStore.cs`. AL-4 wraps that
  one place in PSC's `ManagedFileCoordinator`.
- The editor control reports line breaks as `\r`; `LineEndings` restores the
  file's own. Do not bind editor text straight to a file.
- Contract: `docs/specs/CORE_API.md`. Library behavior: `docs/specs/LIBRARY_UI.md`.
- Design: `docs/DESIGN_DESKTOP.md` and `docs/DESIGN_DIRECTION.md`. Check UI changes against `docs/KNOWN_MISTAKES.md`.
