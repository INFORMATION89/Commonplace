# Try the Windows notes app (about 10 minutes)

This version keeps notes on this PC only. There is no sync yet. Please use
made-up notes, nothing you cannot afford to lose.

## Start it

Open PowerShell in the Commonplace folder and run this. The first time takes
several minutes.

```powershell
powershell -ExecutionPolicy Bypass -File apps\windows\build.ps1 -Run
```

## Check these

- [ ] Press **Ctrl+N**. A note called "Untitled" appears. Type a few lines.
      The bottom of the window says **Saved** a moment after you stop.
- [ ] You see three extra lines at the top (`---`, `id: …`, `---`). That is
      expected for now: it is the note's permanent name tag. Leave it.
- [ ] Press **F2**, give the note a name, press Enter.
- [ ] Make a second note, then click back and forth. Nothing is lost.
- [ ] Close the window and start the app again. Both notes are still there.
- [ ] Select a note in the list and press **Delete**, then confirm. The note
      disappears and is in the Windows **Recycle Bin**. Restore it, then click
      another window and back: it returns to the list.
- [ ] Open your notes folder (paste `%LOCALAPPDATA%\Commonplace\Library` into
      File Explorer). Each note is an ordinary `.md` text file.
- [ ] With a note open in the app, open the same file in Notepad, add a line and
      save. Click back to the app: the new line shows up.
- [ ] Start the app a second time while it is open. No second window appears.
- [ ] If you use the light Windows theme or a screen reader, check that
      everything is readable and every button is announced.

## Tell us

- Anything that looked lost, doubled or changed when you did not change it.
- Anything confusing in the wording or layout.
