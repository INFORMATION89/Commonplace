# Try sync between your PC and Pixel 7 (about 20 minutes)

Use made-up notes only. This is a test version. It talks to GitHub only when you
press **Connect** or **Sync now**.

## Before you start

- You need the test repository, its GitHub App client ID, and the GitHub account
  that owns it. No new accounts.
- The apps are already built: Commonplace on your PC, and Commonplace on the
  Pixel.

## Connect (skip if both already say Connected)

1. PC: **Sync settings**, fill in the form, branch `commonplace-al4`. Tick
   **This repository is new and empty** only the very first time. **Connect**,
   enter the code on GitHub, and come back.
2. Pixel: open sync, fill in the same repository and branch, and leave the box
   **unticked**. **Connect**, enter the code, and come back.

Connecting sends nothing. Notes move only when you press **Sync now**.

## First, once

The Pixel (and possibly the PC) may list an old test conflict that was already
decided. That is expected with this version. Open sync, press **Review**, then
**Dismiss**, and confirm. Dismiss changes no file.

If both files of a conflict are still there, you get the three choices instead.
**Dismiss** appears only when one of them is missing or cannot be read.

## Check these

- [ ] PC: write a note, **Sync now**. Pixel: **Sync now**. The note appears.
- [ ] Pixel: add a line to it, **Sync now**. PC: **Sync now**. The line appears.
- [ ] Press **Sync now** again on both. It says nothing was sent or received.
- [ ] PC: delete a note and sync both. It goes from the Pixel too (it may ask
      first). On the PC it is in the Recycle Bin; on the Pixel in Recently
      Deleted.
- [ ] Restore it and sync both twice. It comes back and stays.
- [ ] Turn on airplane mode on the Pixel. Change the same note on both. On the
      Pixel, **Sync now** says you are offline. Turn airplane mode off, sync the
      PC, then the Pixel. Both versions are there. Open sync and review them.
- [ ] While a sync runs, keep typing. The text is saved right after.
- [ ] After connecting again, before any sync, try to delete a practice note. It
      stays, and you are offered **Sync now**. After syncing, deleting works.
- [ ] Delete a practice note, then **Disconnect** and choose **Sync, then
      disconnect**. Every other note stays; the deleted one is gone from both.

## Good to know

- If the internet drops in the middle of a sync, you may see "Sync could not
  read or write on this device". Your notes are safe. Reconnect and sync again.
- Right after a conflict you may see "This copy is still being synced". Press
  **Sync now** once more and carry on.
- If you choose **Disconnect without syncing**, a delete you have not synced
  comes back when you connect again.
- With only a few notes, removing one or two may already ask for approval.

## Tell us

- Anything lost, doubled or changed when you did not change it.
- Any message you did not understand.
