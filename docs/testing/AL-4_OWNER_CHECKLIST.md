# AL-4 owner checks (synthetic notes only)

Use made-up notes in the existing PSC test account and repository. Nothing here needs the Windows PC to be set up first; part A needs only your Mac and the Pixel. Part B waits for the PC.

## Earlier results that still stand

Passed on the earlier builds and not repeated: connect on both devices, a note and an edit travelling both ways, restore after a delete, an offline conflict with both versions kept, typing during a sync, and "Sync, then disconnect" keeping every other note. The step that failed (a deleted note coming back) is checked again below.

## A. Pixel, from the Mac (do now)

Get the build: open the latest green run of the CI workflow on GitHub and download the artifact `commonplace-debug-apk`.

1. **Protect the notes first.** Installing the CI build may need an uninstall, and an uninstall wipes the notes on the Pixel (the app keeps nothing in phone backup). So, before any uninstall:
   - (a) Open the app on the Pixel and press **Sync now**. It must report that everything is synced with nothing waiting. If anything is waiting or a conflict is open, **stop and tell us**.
   - (b) On GitHub, check that your practice notes are in the repository.
   - (c) This Pixel install must hold **only synthetic notes**. If it has any real note, stop.

   Then unzip the artifact, plug the Pixel in with USB debugging on, and run:
   ```bash
   adb install -r app-debug.apk
   ```
   If it says the signatures do not match, that is because the CI build is signed with a different debug key from the build installed earlier. Uninstall the current app (`adb uninstall org.commonplace.android`) and install again. The notes come back when you connect and sync.
2. Open the app. Connect (settings as before, the box "This repository is new and empty" left unticked). Press **Sync now**.
3. **D-030.** Reconnecting counts as new: open a practice note and try to **delete** it before syncing. It must stay, and you are told "Sync once first" with a **Sync now** offer. Try **rename** too (same).
4. Press **Sync now**, then delete the note. It must delete. Press **Sync now** again, then check on GitHub that the note is gone.
5. **Disconnect and reconnect.** Delete another practice note, choose **Disconnect**, then **Sync, then disconnect**. Reconnect and **Sync now**. Every other note is still there; the deleted one stays deleted.
6. **Stop wording (D-028).** Start a **Sync now** on a bigger set of notes and press **Stop** during it. If the app says a started upload will finish, that is correct.
7. **Double press.** Press **Sync now** twice quickly. The second press must not leave the app stuck or lose text.
8. **Optional, only if you choose to (see the decision in the report): revoked sign-in.** On GitHub, open Settings, Applications, Authorized GitHub Apps, and revoke the app for the test account. **This signs out every device**, so the PC needs a new sign-in later. On the Pixel press **Sync now**. It must say to sign in again and change no notes.

Please write down, for each step, the time and what the app said. For the deleted-note step, say whether you used the list or Recently Deleted.

## B. Windows (pending until the PC is back; one list)

Do these in one go. The parts that need a new sign-in come first.

1. Connect again. (Needed only if you did step 8 in part A; otherwise the PC is still signed in.)
2. D-030 live: delete and rename right after connecting are held; after a sync they work.
3. Disconnect and reconnect: other notes stay; a synced delete stays deleted.
4. The Stop message (D-028).
5. Only if step 8 in part A was done: Sync says to sign in again and no note changes.
6. Narrator reads the sync dialog, the conflict review and the held message.
7. Keyboard only: connect, sync, review a conflict, disconnect.
8. High contrast, then the light theme: all sync screens readable.
9. Final round trip: PC, Pixel and back, with edit, delete, rename and a conflict.

## Tell us

- Anything lost, doubled or changed that you did not change.
- Any message you did not understand.
