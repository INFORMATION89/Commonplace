# Try the Android notes app (about 10 minutes)

This version keeps notes on this phone only. There is no sync yet. Please use
made-up notes, nothing you cannot afford to lose. Uninstalling the app deletes
them.

## Start it

The app is called **Commonplace** and is already installed on the test phone,
with no notes in it.

## Result, 2026-12-08

**Passed.** The owner completed every item below on a Pixel 7 running Android 17
beta (SDK 37). Everything worked as expected, with no feedback.

What had been checked by computer on that phone, 2026-12-07:

| Check | Status |
| --- | --- |
| Create, edit, autosave, rename, delete, Undo, restore, permanent delete | Automated tests passed |
| Exact bytes, Windows line breaks, byte-order mark | Automated tests passed |
| Change made outside the app gives a conflict copy | Automated test passed |
| Text typed just before leaving the app survives a force stop and reopen | Passed, driven over USB |
| Airplane mode | Not tried by computer; passed by the owner (below) |
| Android backup | Not tried on the phone; the check runs on CI emulators |
| Screen reader (TalkBack), large font, dark theme, rotation | Not performed |
| Typing with the on-screen keyboard | Not tried by computer; passed by the owner (below) |

## Check these

- [x] Tap **New note**. Tap below the three lines at the top and type a few
      lines with your usual keyboard. It says **Saved** a moment after you stop.
- [x] The three lines at the top (`---`, `id: …`, `---`) are expected for now:
      they are the note's permanent name tag. Leave them.
- [x] Tap **Back**, then **More** and **Rename**. Give it a name.
- [x] Type something, go to the home screen straight away, swipe the app away
      from recent apps, and open it again. The text is there.
- [x] **More**, **Delete**. Tap **Undo** while it is offered. The note returns.
- [x] Delete it again, open **Recently Deleted**, tap **Restore**.
- [x] Delete it once more, tap **Delete permanently**. It asks first.
- [x] Turn on airplane mode and repeat a few steps. Nothing changes.

## Tell us

- Anything that looked lost, doubled or changed when you did not change it.
- Where the keyboard covered text, or typing felt wrong or slow.
- Anything confusing in the wording or layout.
