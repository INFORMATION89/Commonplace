# Windows checks — DEFERRED (no Windows machine available yet)

**The whole file is deferred.** Nothing here has been run and nothing is marked passed. The Windows app compiles and its automated tests pass in CI, but no one has launched it on a real Windows PC. Use synthetic notes, a dedicated test GitHub account and test repository.

Build: the Windows artifact of the newest green run. Revision: `__________`

## 1. .NET 10 smoke test
- [ ] 1. Install the CI build on Windows 11 and launch it. It opens without an error.
- [ ] 2. Create, edit, rename and delete a note.
- [ ] 3. Open Sync settings, connect, press Sync, and check the notes arrive on GitHub.

## 2. Sync behaviour
- [ ] 4. Right after connecting, delete and rename are held ("Sync once first"); after a sync they work.
- [ ] 5. Disconnect and reconnect: other notes stay, a synced delete stays deleted, and (after PSC PR #94 is pinned) an unsent delete stays deleted.
- [ ] 6. The Stop message appears and nothing is lost.
- [ ] 7. After the Pixel's revoked-sign-in step (`PIXEL_ACCEPTANCE.md` step 19–22), press Sync **before** signing in again. Expect "sign in again", no note changed.
- [ ] 8. **Forced end mid-sync:** start a sync with several notes, end the app in Task Manager. Reopen, sync: every note intact, no duplicates.

## 3. Accessibility
- [ ] 9. **Narrator** reads the toolbar buttons, the sync dialog fields, the conflict review and the held message.
- [ ] 10. **Keyboard only:** connect, sync, review a conflict, disconnect. Tab order is sensible, Enter uses the default button, Escape closes dialogs.
- [ ] 11. **High contrast**, then the light theme: all sync screens readable.

## 4. Windows ↔ Pixel round trips
- [ ] 12. Edit on Windows, sync, sync on the Pixel: it arrives. Edit on the Pixel, sync, sync on Windows: it arrives.
- [ ] 13. Delete and rename in each direction. They arrive and stay.
- [ ] 14. Edit the same note on both while offline, then sync both: both versions are kept, none lost.

## What to report
For each step: time and what the app said. Anything lost, doubled or changed: stop and tell us.
