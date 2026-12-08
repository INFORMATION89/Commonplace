# Handoff

Updated 2026-12-07. Plan: AL-1–AL-5 in [development plan](DEVELOPMENT_PLAN.md)
(D-014), not the old Mac-first sequence.

## Done

**AL-2, with the Windows half of AL-1**, on branch
`claude/al-1-al-2-windows-local-notes` (draft pull request, not merged):

- Rust core and C# bindings ([contract](specs/CORE_API.md)).
- WinUI 3 local notes app ([build and run](../apps/windows/README.md)).
- Tests, CI, [licences](LICENSES.md), PSC package load check
  ([PSC_SDK.md](PSC_SDK.md)).
- Decisions D-015 to D-018.

**AL-1 is only half met.** Its acceptance is "C# and Kotlin packages build from a
recorded revision". The C#/Windows half is done ([PSC_SDK.md](PSC_SDK.md)). The
Kotlin/Android half moves into AL-3 as its first gate.

## Next

The data-safety review is done and its fixes are on the branch. On 2026-12-07
the owner tested the [checklist](testing/AL-2_OWNER_CHECKLIST.md) successfully
on Windows.

1. Final review of the pull request, then the owner approves the merge.
2. AL-3: Android app on the same core. First gate: build the Kotlin package from
   a recorded revision (the unmet half of AL-1).

## Future considerations (not current requirements)

Owner ideas from 2026-12-07, to research later. Not scheduled; do not build
without a decision.

- **In-app Trash with recovery.** Keep deleted notes in a folder inside the notes
  directory for easy retrieval, then send them to the Recycle Bin after a while.
  Research how other note apps handle this. Today deleting goes straight to the
  Recycle Bin. Settle how long items stay, how restore works, and whether the
  folder syncs.
- **User-selectable note storage location.** Today the location is fixed
  ([D-016](DECISIONS.md)). A chosen folder, including a cloud-drive one (D-005),
  needs safe handling of outside writers first.

## Known limits and risks

- No sync, search, images, formatting preview or folders in the UI. Notes in
  subfolders are listed by name only.
- The editor shows the `id:` block at the top of a note.
- A small window remains against outside writers: a change made between the
  core's last check and the file replace is overwritten. Accepted for the alpha
  because the library is app-private, the app is single-instance, and AL-4 wraps
  `NoteStore.Write` in `ManagedFileCoordinator.WithAccess`.
- A note without an `id:` that is renamed outside the app gets a new identity for
  the session.
- If Windows shuts down within a second of typing, that last bit may not be
  saved.
- A failed save is retried when you type, press Ctrl+S, switch notes or return
  to the window, not on a timer.
- Files that are not UTF-8 text are listed but cannot be opened or deleted in
  the app.
- Undo history resets when the `id:` block is first added to an existing note.
- Conflict copies are named with UTC time.
- The `trash` crate does not support Android: AL-3 needs another way to delete.
- Renaming uses a hard link so it can never replace a file. Android is expected
  to refuse hard links in app storage (rename would fail safely), so AL-3 needs
  another never-replace rename there.
- A rename that only changes letter case is done in place on Windows and macOS
  only. On a case-insensitive Android volume it would fail safely
  ("already exists") instead of working.

## Not verified

- Light theme and high-contrast mode.
- Screen reader (Narrator).
- Keyboard-only use (not recorded).
- arm64: CI compiles it, but it was not built locally or run on arm64 hardware.
- A second PC, and any device sync or provider.

## Standing notes

- Use synthetic notes and the existing PSC test resources. No merge, paid service
  or publication without owner approval.
- PR #5 (separate research) is still open; reconcile it without replacing D-014.
