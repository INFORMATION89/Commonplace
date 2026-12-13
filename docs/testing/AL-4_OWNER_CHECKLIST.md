# AL-4 owner checks (synthetic notes only)

Part A needs only your Mac and the Pixel. Part B waits for the Windows PC and stays **pending**. Use made-up notes in the existing test account and repository, never real notes.

Already passed on earlier builds and not repeated: connect on both devices, a note and an edit travelling both ways, restore after a delete, an offline conflict with both versions kept, typing during a sync, and "Sync, then disconnect" keeping every other note. One step failed on build 3996d51 (a deleted note came back) and is checked again below on the new build.

## A. Pixel, from the Mac

### A0. The build to install

- Source: GitHub Actions run `49042166147`, code revision `cd10eb5` (all five checks green): https://github.com/INFORMATION89/Commonplace/actions/runs/49042166147
- Under **Artifacts**, download **`commonplace-debug-apk`** (about 20 MB, a zip). Sign in to GitHub to download it. **GitHub deletes it on 2026-12-26.** After that, open the newest green run on branch `claude/al-4-psc-sync` instead and tell us which run you used.
- The branch has two later commits that change only documents, so the app is the same.
- Unzip it. It holds one file, `app-debug.apk`.
- You need `adb` on the Mac. If `adb version` fails, install it, and turn on **USB debugging** on the Pixel (Settings, About phone, tap Build number seven times, then Developer options):
  ```bash
  brew install --cask android-platform-tools
  ```

### A1. Protect the notes first (do not skip)

Installing may need an uninstall, and an **uninstall deletes every note on the Pixel** (the app keeps nothing in phone backup).

1. Open the app on the Pixel and press **Sync now**. It must say nothing is waiting. If it reports an error, a waiting item or **Conflict needs review**, **stop and tell us**.
2. On GitHub, check that your practice notes are in the repository.
3. This Pixel install must hold **only synthetic notes**. If there is any real note, stop.

### A2. Install

Plug the Pixel in, allow USB debugging on its screen, then in the folder with the file:
```bash
adb install -r app-debug.apk
```
- If it says the signatures do not match, the CI build uses a different debug key from the one installed earlier. Only after A1 is done, run `adb uninstall org.commonplace.android`, then the install command again. Your notes come back when you connect and sync.
- Open the app.

### A3. Connect

1. Open the sync settings and connect with the same settings as before. Leave "This repository is new and empty" **unticked**.
2. Expect **Connected. Press Sync now to send your notes.** **Do not press Sync now yet**; A4 comes first.

### A4. D-030: no delete or rename until the first sync after connecting

Do this straight after connecting, **before the first Sync now**.

1. Right after connecting, try to **delete** a practice note. Expect it to stay, with **"Sync once first, so this deletion reaches your other devices."** and a Sync now offer.
2. Try to **rename** a note. Expect it to stay, with **"Sync once first, so this change reaches your other devices."**
3. Press **Sync now**. Expect a line like "Sent 0, received N, removed 0, renamed 0." and every practice note listed.
4. Now delete the note. Expect it to delete. Press **Sync now** again and check on GitHub that the note is gone.

### A5. Disconnect and reconnect

1. Delete a different practice note. Press **Disconnect**. The dialog must offer **Sync, then disconnect** and **Disconnect without syncing**. Choose **Sync, then disconnect**. Expect **"Disconnected. Your notes are still on this device."**
2. Reconnect and press **Sync now**.
3. Expect every other note present and the deleted note still gone.
4. Optional, only if you want to see the warning's effect: delete another note and choose **Disconnect without syncing**, then reconnect and sync. That note is expected to **come back** (documented limit, no note is lost). Write down that you did this.

### A6. Stop

1. Start **Sync now** with several notes and press **Stop** during it. Expect "The sync was stopped before it finished. Your notes are safe."
2. If the app shows **"Stopping… If the last upload has already started, it will finish first."** that is correct. Nothing is lost either way.
3. Press **Sync now** again. It must finish normally.

### A7. Double press

Press **Sync now** twice quickly. The app must not hang or lose text you typed. (The second press can stop the sync, because the button turns into Stop. That is known and harmless; press Sync now again.)

### A8. Credential revocation (authorized; PENDING until you run it)

Use a **dedicated test account** and synthetic notes only, never your real account. This signs **every device** of that account out, including the PC, which will need a fresh sign-in when it is back.

1. Before revoking, write down the number of notes on the Pixel.
2. On GitHub: Settings, Applications, **Authorized GitHub Apps**, revoke the app for the test account.
3. On the Pixel press **Sync now**. Expect **"Sign in again."** and the same notes as before, none changed.
4. **Recover:** follow the app's prompt. If it offers no sign-in, choose Disconnect, connect again with the same settings, and press Sync now. Expect your notes still there and no duplicates. Tell us exactly what you had to do.
5. **Leave the PC alone** until Part B, step B1, so its expired sign-in can be tested before it is renewed.

## B. Windows (pending until the PC is back; do in this order)

1. **After A8 (dedicated test account): test the expired sign-in first, before signing in again.** Press Sync. Expect a "sign in again" message and no note changed. Do **not** reconnect yet.
2. Connect (again, if B1 applied).
3. D-030: delete and rename right after connecting are held; after a sync they work.
4. Disconnect and reconnect: other notes stay; a synced delete stays deleted.
5. The Stop message.
6. Narrator reads the sync dialog, the conflict review and the held message.
7. Keyboard only: connect, sync, review a conflict, disconnect.
8. High contrast, then the light theme: all sync screens readable.
9. Final round trip: PC, Pixel and back, with edit, delete, rename and a conflict.

## C. AL-5 pending steps (PENDING DEVICE — not passed)

- **C1. Windows .NET 10 smoke test (PENDING HARDWARE):** install the CI build, create, edit, rename, delete a note, open Sync settings.
- **C2. TalkBack (PENDING DEVICE):** every row button announces its note's name; sync progress is announced; headings are navigable.
- **C3. Narrator (PENDING DEVICE):** toolbar buttons, dialog fields and the conflict choice are named.
- **C4. Keyboard only (PENDING DEVICE):** Tab order, Enter on the default button, Escape closes dialogs.
- **C5. High contrast (PENDING DEVICE):** all text readable on both apps.
- **C6. Returning-note re-check (PENDING):** after PSC PR #94 is merged and pinned, repeat A4 and A5.
- **C7. Live credential revocation (PENDING):** step A8 and the matching Windows step; dedicated test account and synthetic notes required.

### AL-5 feedback record
For each finding write: source revision (commit or build), OS and device, expected, observed, limitations (what you could not check). Synthetic data only.

## What to report

For each step: the time, and what the app said, in its own words or a screenshot. Also tell us:

- **Anything lost, doubled or changed that you did not change.** Stop and tell us at once; do not keep testing.
- Any message you did not understand.
- For any deleted note that came back: whether you deleted it from the list or from Recently Deleted, whether the app said **Connected** at that moment, and which button you used (**Sync now**, **Sync, then disconnect**, or **Disconnect without syncing**). A screenshot of the repository's commit list for that time helps. This is what would explain the earlier returning note.
