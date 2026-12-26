# Known mistakes

Short rules from the Mac evaluation feedback (M2, December 17, 2026), read before work on a screen and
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
17. **The window title is the note's name (not drawn with a library); the save state is a small label in a fixed slot.** The state stays visible when scrolled.
18. **Errors and Undo stay visible** with every column hidden and in focus mode.
19a. **A glass bar shows what scrolls under it.** The title seen through the toolbar capsule is the material, not the title drawn above; judge "both visible" by the page's own numbers, not only the picture.
19b. **A CodeMirror range selection is not collapsed by Escape.** Add the key to the editor's keymap and test it against the editor's own selection, not a DOM range.
19e. **A picture's widget must compare by address, not by object**, and its handlers must ask the figure for the current widget (`figure.picture`): a reused figure keeps the handlers of the widget that made it.
19d. **Never animate several labels separately** (a name, a state and its neighbours each with their own timing): it looks broken. Do not animate them at all, or as one.
19c. **Check the real window before believing a guess about WebKit.** The apparent bugs C5 (caret after "what's "), C8 (drift near the bottom) were tried with real key events in the app window and did not happen; do not "fix" what cannot be shown.

## Added in Mac batch 4 (D-080 to D-083)

23. **A palette lists only what the menu bar can do now.** Its commands are read from the menu items and their own validation, before the palette takes the keyboard (afterwards the checks run against the palette's window); nothing is listed by hand.
24. **Closing a panel with a text field ends its typing first**, then gives the keyboard back to where it was (and tells the page to focus). Otherwise the page's keys (Escape) can go nowhere.
25. **Focus mode's hiding is never the person's own choice of hidden columns**: it is not remembered as one, and leaving puts back what was showing, including the inspector and toolbar.
26. **The list column's header is part of the column, not the system's top accessory.** The accessory drew a lighter surface and a hard edge above the first heading (All Notes and Tasks, dark). The header sits at the top of the column on every macOS version; the list starts below it, and header, list and Tasks share the column's one background. This did not remove the whole band: on screen (dark, macOS 27.3) the toolbar strip over the list column is still lighter, with a hard edge at the toolbar's bottom. What draws that strip is not yet known; do not claim the edge is gone until it is seen gone. The list has since been moved to reach the window's top with the header as a bar over it (D-109 addendum), which is meant to remove that strip; same rule: not claimed until seen.
27. **Rows are found by their cell, not by position** (a row view also holds its separator view).

## Process

19. **Logic goes in the shared core**, not the platform's UI code, if another platform would need it.
20. **An editor bug that could change or lose text gets a test** in the shared browser or unit suite. Others follow the [testing levels](../AGENTS.md#testing).
21. **One behaviour spec per screen, before building** ([LIBRARY_UI](specs/LIBRARY_UI.md)).
22. **Decision numbers:** take the next number after the highest on *any* open branch.
23. **Never set a class or style on the CodeMirror editor's own element**: CodeMirror rewrites its class list. Use a data attribute (`data-in-cell`).
24. **A drag never cancels by fading the card.** The card always flies to a place inside the window; letting go at or above the top edge drops first.
25. **While a block is carried or a table cell is edited, the note's own caret and selection layers are hidden**, so no caret or bar shows outside the thing being edited.
26. **Controls that appear on hover fade in over a config time and have none with Reduce Motion** (table "+" and grips, the picture ring).
27. **Grips and handles must not share a spot**: the block handle owns the margin left of a table; the row grip straddles the table's own edge.
28. **Do not move the page for a picture whose size was already reserved.** Scrolling redraws figures, and a `scrollBy` in `onload` then jumps the view.

28. **Use the system's swipe on lists, even if its blur and bounce cannot be tuned**: our own tracking (D-096) felt inverted and odd to the owner and was removed (D-100).
