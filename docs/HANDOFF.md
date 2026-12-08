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

## Next

1. Independent data-safety review of the pull request.
2. Owner tries the [checklist](testing/AL-2_OWNER_CHECKLIST.md) and approves
   any merge.
3. AL-3: Android app on the same core.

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
- Not tested: arm64 hardware, a second PC, light theme, screen reader, any
  device sync or provider.

## Standing notes

- Use synthetic notes and the existing PSC test resources. No merge, paid service
  or publication without owner approval.
- PR #5 (separate research) is still open; reconcile it without replacing D-014.
