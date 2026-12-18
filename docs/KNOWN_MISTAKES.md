# Known mistakes

Short rules from the Mac evaluation feedback (M2, December 17, 2026), reviewed at the start of **every platform batch** and
checked against each evaluation build before the owner sees it. Add a line when a new mistake is found; never remove one.

## Look and surfaces

1. **No custom backgrounds.** Lists and forms inside a panel hide their own background so the panel's surface shows (fonts, palettes).
2. **Named surfaces only.** Bar, popover, card and menu come from the token file (`Surface` on the Mac); no ad hoc material or
   corner radius, and no spacing value used as a corner.
3. **Native controls.** Settings pages are the platform's standard form or table, not custom rows.
4. **Check the toolbar against its menu** in light, dark and a tinted palette; differences between glass and menu material are expected.

## Layout and motion

5. **Controls never shift their neighbours.** A control that appears (a reset arrow) has a fixed slot and fades in; nothing moves.
6. **Anchor a popover to the whole row**, not to the control inside it, so it stays put when the row changes.
7. **Hover highlights in every list**, including the slash menu: the highlight follows the pointer as well as the arrow keys.
8. **Previews end when the pointer leaves**, at once, not after a delay.
9. **Motion has tokens and respects Reduce Motion**: a fade or glide takes its duration from config, is absent with Reduce Motion,
   and a new change interrupts the old one.
10. **A floating bar hides only after a small scroll** (a config value), and fades.

## Keyboard

11. **Tab never drops focus.** In a plain paragraph it does nothing; Escape then Tab is the documented way out.
12. **Shortcuts follow keyboard focus, never the pointer** (⌘F).
13. **Escape works outward**: popup or selection first, then the note's row.

## Behaviour

14. **A slider compares with the last stop chosen**, not the value shown, which lags.
15. **A typed marker does not jump.** "-" alone is drawn where the finished bullet will stand.
16. **No teaching toast** after a button; shortcuts live in tooltips, menus and command search.
17. **The window title is the note's name; the subtitle is the save state.** The state stays visible when scrolled.
18. **Errors and Undo stay visible** with every column hidden and in focus mode.

## Process

19. **Logic goes in the shared core**, not the platform's UI code, if another platform would need it.
20. **Every editor bug gets a test in the shared browser or unit suite.**
21. **One behaviour spec per screen, before building** ([LIBRARY_UI](specs/LIBRARY_UI.md)).
22. **Decision numbers:** take the next number after the highest on *any* open branch.
