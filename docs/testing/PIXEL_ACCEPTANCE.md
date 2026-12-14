# Pixel acceptance checks (AL-4 and AL-5)

Use **synthetic (made-up) notes only**, in a **dedicated test GitHub account and test repository**. Never real notes. Nothing here has been passed yet. Tick a box only when you saw the result yourself, and write what the app said.

**Stop and tell us at once** if any note is lost, doubled or changed when you did not change it. Do not keep testing.

Build to use: the newest green run on the branch we name in the hand-off message. Write down its run number and code revision here: `__________`

## Before you start
- [ ] 1. Install the build (download `commonplace-debug-apk` from the run, then `adb install -r app-debug.apk`). If it asks for an uninstall, **first** press **Sync now** and check the notes are on GitHub; an uninstall deletes every note on the Pixel.
- [ ] 2. The Pixel holds only practice notes.

## 1. Connect, edit and sync (with Windows/GitHub)
- [ ] 3. Open sync settings and connect. Leave "This repository is new and empty" unticked. Expect "Connected. Press Sync now to send your notes."
- [ ] 4. Before the first sync, try to delete a note. Expect it to stay with "Sync once first…". Try a rename: same.
- [ ] 5. Press **Sync now**. Expect "Sent 0, received N…" and all practice notes listed.
- [ ] 6. Edit a note on the Pixel, sync, and check the change appears on GitHub. When a Windows PC is available (see `WINDOWS_DEFERRED.md`), also check it there.
- [ ] 7. Delete a note, sync, check it is gone on GitHub.

## 2. The returning note (needs the fixed sync engine, PSC PR #94, merged and pinned first)
- [ ] 8. Connect, delete a practice note, press **Disconnect** and choose **Disconnect without syncing**.
- [ ] 9. Reconnect and press **Sync now**. Expect the deleted note to **stay deleted** (before the fix it came back).
- [ ] 10. Repeat with **Sync, then disconnect**. Expect the same.

## 3. Disconnect: keep and remove
- [ ] 11. **Keep:** disconnect, check every note is still on the Pixel. Reconnect, sync. Nothing lost or doubled.
- [ ] 12. **Remove:** disconnect, then delete the practice notes on the Pixel itself, reconnect and sync. Expect them to come back from the shared copy and **no deletion sent** to GitHub. (Write down exactly what you did and what the app said.)

## 4. Joining an empty shared copy
- [ ] 13. Create a second, empty test repository. On the Pixel connect to it with "This repository is new and empty" **unticked**. Expect "set up your first device first" (or similar), nothing changed.
- [ ] 14. Connect with it **ticked**, sync, and check the notes arrive on GitHub.

## 5. Real interruption
- [ ] 15. Start **Sync now** with several notes and **force-stop** the app mid-sync (Settings, Apps, Commonplace, Force stop). Reopen, press Sync now. Expect every note intact, no duplicates, sync finishes.
- [ ] 16. Press **Stop** during a sync. Expect "The sync was stopped before it finished. Your notes are safe." Sync again: it finishes.

## 6. Airplane mode
- [ ] 17. Turn on airplane mode, edit a note, press Sync now. Expect a clear network message and no lost text.
- [ ] 18. Turn it off, sync. Expect the edit to arrive.

## 7. Revoked sign-in (dedicated test account and test repository ONLY)
This signs every device of that account out.
- [ ] 19. Write down the number of notes on the Pixel.
- [ ] 20. On GitHub: Settings, Applications, Authorized GitHub Apps, revoke the app.
- [ ] 21. Press **Sync now**. Expect "Sign in again." and the same notes, none changed.
- [ ] 22. Recover as the app prompts (or Disconnect, connect again, sync). Notes still there, no duplicates. Write down exactly what you had to do.

## 8. Accessibility
- [ ] 23. **TalkBack:** every row button announces its note's name; sync progress is announced; headings can be navigated.
- [ ] 24. **Large font** (Settings, Display, Font size and Display size, largest): all sync and note screens usable, nothing cut off.
- [ ] 25. **Dark mode:** all screens readable.

## What to report
For each step: the time, and what the app said (own words or screenshot). Also: anything lost, doubled or changed; any message you did not understand. For findings write: build revision, device, expected, observed, what you could not check.
