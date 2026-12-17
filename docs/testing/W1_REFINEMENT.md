# W1 writing refinement batch

Synthetic notes only. Not merged, not released. Builds: `Commonplace W1 Refined` (Mac app, Android APK, browser page).

## Root causes

| Report | Cause | Fix |
| --- | --- | --- |
| Appearance change scrolls the page | The editor put the first visible line back by hand, and rounded a partly hidden line to the top of the window. CodeMirror already keeps that line in place while heights settle | Removed the hand restore from appearance changes. Regression test: the line at the top edge moves under 1 px |
| No caret glide while typing | Every edit counts as a "geometry change", which cancelled the glide and forgot the old caret position each keystroke. It only worked for arrow keys | Reset only for real layout changes (resize). Caret position is compared in page coordinates so scrolling is never motion |
| Toolbar flicker (Mac) | The toolbar rewrote every button's image, tip and style on every caret move, so macOS re-animated them | Write only when the value changed. Not observed in slow motion on a screen: please check |
| Search hard to close | Only a small "Done" button, and Escape only from the page | Visible "Close ✕" button, Escape, Back (Android), and the Find shortcut closes it when focus is in it |

## What was added

- Mac font menu: each typeface drawn in itself with a sample; hover or arrows preview it in the note; Escape or leaving restores. Bundled fonts are drawn by the page (the only place that can read the unmodified WOFF2 files) and tinted natively. Fonts work offline; licences unchanged.
- Block drag handle (mouse): margin handle, drop line, small preview, edge scrolling, Escape cancels, one undo step. Touch shows the handle beside the caret's block. Keyboard: existing Move Up / Move Down.
- Drag rules: a block moves among its siblings (top-level blocks, or items of one list with their sub-items). A heading carries its whole section. Tables are not draggable. Lists renumber after a move. Section styling travels with a moved heading.
- Android: system Back closes an open panel first.

## Selection toolbar and slash list: system glass

On macOS 26 the floating panels use SwiftUI `glassEffect` in a `GlassEffectContainer`; the custom border and window shadow are gone there. The selection bar's buttons use the system's extra-large control size and a 28 pt button token so its height matches the window toolbar. macOS 14 and 15 keep the material fallback. Seen in real-window pictures (light and dark): the note shows through the glass, and the slash list does appear. Earlier blank pictures were Stage Manager shelving the test window, not a locked screen; the test path now sets collectionBehavior and uses orderFrontRegardless instead of activating. Reduce Transparency and Increase Contrast are not checked.

## Verification

Node 60 tests, seven browser suites (new `test/refine.cjs`), Mac self-test 14 checks (unattended), Android instrumentation on an Android 16 emulator including Back closing search. Mac font menu seen in a self-test picture.

## Not verified / limits

- Mac toolbar motion, drag on a real trackpad, and the touch drag handle were not watched live or on a phone.
- Cross-level list drags (changing nesting) are not supported; use indent / outdent.
- Android has no appearance controls, so no font preview there.
- Handle hides when the pointer leaves the text; very narrow windows put it over the margin.

## Audit notes for later

- Toggling the Mac inspector while the font menu is open is untested.
- Section styling still drops on cut and paste (unchanged, no storage format approved).

Model: Claude Sonnet 5.5 (claude-sonnet-5-5)

## W1 Clear batch

Fixed: Source crash with section/paragraph styles; moves joining blocks across single newlines (shared seam rule: a blank line is added unless a heading, except before an HTML block, or two items of one list are involved; moves that would put two lists, two indented code blocks or a list and indented code side by side are refused); renumbering from the moved block as one undo step; touch handle never wider than the margin; glide starts from the shown caret position. Performance: search reruns after the typing pause, outline computed once per rendering and named by number. Removed `requestMeasure` in `restyle` and unused exports. Heading drag takes the section; keyboard move takes only the heading (owner decision).

Automated: Node tests, seven browser suites, Mac self-test (unattended), Android instrumentation. Simulated input only. A person must check: wheel and window drag over the empty title band, Hide/Show Toolbar, full screen, inactive window, real trackpad and phone drag, Reduce Transparency, Increase Contrast.

Model: Claude Sonnet 5.5 (claude-sonnet-5-5)

## W1 Polished batch

Panels: the window is the glass plus a 12 pt clear margin (`Metric.panelMargin`), placed by the glass so gaps are unchanged; clicks in the margin reach the note (checked with a real click through the window server). The selection bar is a Capsule; the slash list a rounded rectangle whose radius is the row radius plus padding. Top edge (macOS 26+): a paper-coloured gradient view above the web view, from the window top to the safe-area top, clicks pass through; stops in `Metric.edgeFade`. It is a fade, not a blur: a scroll-edge accessory did nothing on WKWebView or drew WebKit's hard edge; a blur view changed the paper colour; layer filters and CSS backdrop-filter did not work over web content. Search: a result chosen after an edit acts only if the same place is still that match; otherwise the list refreshes and nothing happens. Seen in pictures (light, dark, tinted, focus, 520 pt). Full screen not captured. The paper band reads within 2/255 of paper (colour conversion).

Model: Claude Sonnet 5.5 (claude-sonnet-5-5)

## W1 Final batch

**Move Up/Down on a heading** moves its section (decision D-049). The keyboard moves the *neighbour* past the selected blocks, so the caret, folds and styling of the user's own blocks stay put; drag moves the dragged run itself. Both use the same seam and refusal rules. Fixed with it: a caret or selection end at the very edge of a block now travels with it (it stayed behind before, so a second Move Down moved the wrong block), and a paragraph or section passing an ordered list no longer rewrites its numbers (renumbering happens only when the moved unit is itself a list item).

Results: Node tests 75 pass (new `sections.test.mjs`: nested, sibling, skipped-level, first/last, intro text, Setext, lists, tables, code fences, images, caret and selection edges, down-then-up, drag equals keyboard). Differential check against 8c9a7b0: 892,740 keyboard moves (all caret and selection positions, both separators, 13 block kinds, 3-block notes) gave identical text except 25,448 cases where a selection runs from one list into another block or list; those used to move an item into the wrong list and are now refused. Browser: section/style/caret/undo/redo, refused move leaves history untouched, list numbers untouched by keyboard and drag, contrast/forced-colours/reduced-motion emulation. Folds were lost when the folded text moved (the neighbour's fold on Move, or a dragged folded section); folds inside moved text are now folded again where the text lands, with a test.

**Checks added to the Mac self-test:** full screen enter/leave (toolbar, fade, top inset and caret equal before, during and after), panels inside the window at 480 pt wide with and without the inspector. Not possible unattended: an inactive window (the test run fakes the key window). Reduce Transparency cannot be switched inside our process; it needs the owner. The increased-contrast look is simulated through the window's appearance on our app only; the page's contrast, forced-colours and reduced-motion cases are browser emulation.

Model: Claude Sonnet 5.5 (claude-sonnet-5-5)

**Final follow-up.** A triple click selects up to the start of the next line; Move Up/Down now treats that as ending on the line before, so a triple-clicked heading moves its section and a triple-clicked paragraph or item moves alone (node and browser tests). Counts: Node 75; browser refine 20, editing 16, keyboard 10, tables 5, panels 11, web 4, selection 2; Mac self-test 18 checks pass with the screen unlocked; Android instrumentation passed.

Two self-test failures seen while the screen was locked were environmental. "Inspector gives the text its own space" failed on 8c9a7b0 too and passes again unlocked. The paper-band check read the system's Dark appearance (the run never set one): in Dark the web view's own snapshot reads 41,45,44 against paper 31,34,33, but the real window picture is uniform (28,31,30 from the top edge to the body), so the difference is in the snapshot, not on screen. The check now sets Light (`W1_BAND=dark` runs it in Dark, where it still fails). The margin click was flaky when the app was not yet active; it now sends two clicks.

**Independent review (Claude Opus 5.5).** 17,638 random non-heading moves matched 8c9a7b0 exactly, and 1,244 section moves changed no block and put no text under a different heading. The first bright and dark picture shots were invalid: the page's security rule blocked the test pictures, so only outlines were drawn. The check now loads them the way the editor does and fails if a picture is missing. With real pictures the toolbar stays readable in all four light and dark combinations. The ragged glass behind the inspector at the narrowest width appears in pictures of our windows alone, with nothing behind them; it needs one look on a real desktop.

Model: Claude Opus 5.5 (claude-opus-5-5)

## Refinement, 2026-12-16 (preview, still needs testing)

| Area | Change |
| --- | --- |
| Reading place | Style changes keep the same line at the same height |
| Toolbar | On/off buttons stay in the shared capsule; the inspector button replaces Search |
| Inspector | Information, Outline and Appearance; search is a mode that returns to where you were |
| Attachments | One "Attach File…" action; accepted kinds and safe names; a picture can be shown as a card; sizes in percent |
| Appearance | Line spacing, paragraph spacing and column width sliders; font search; redundant overrides are not stored |
| Slash list | Room for the scroll bar, long names truncate |

Simplifications against the brief: the Mac "Other Size…" uses a system alert with a field rather than a field inside the menu; spacing sliders apply to application, notebook and note, not sections or paragraphs (as density did).

Model: Claude Sonnet 5.5 (claude-sonnet-5-5)

## Review corrections to 6d27c9c (2026-12-16)

- Files chosen together are attached one at a time, in order; one that cannot be read gives a notice and the rest follow.
- A table is as wide as the text at every column width. Link names with backslashes survive repeated editing.
- Image Size is offered only for a picture on its own line. Spacing shows "Custom" when the numbers match no name. Opening another panel ends the search.
- Mac: a typed percentage is no longer overwritten by the slider, and closing the font list with Escape restores the font it opened with (both found by the new checks). A toolbar button added back shows its state; the slash highlight runs the full width; the percent sign sits with its number.
- CI: the W1 APK was already built by `apps/android/w1/test-on-emulator.sh`; a missing file now fails the upload.
- Mac checks now drive the real sliders (synthetic clicks; macOS 26 has no `NSSlider` inside them), fields, reset arrows, font list, palette button, attachments, slash list with each scroll bar style and tight line spacing in every font.
- With the screen locked, "a click in the clear margin" fails and "a style change keeps the reading place" sometimes moves 2.3 pt. Both happen on 6d27c9c too. They need a run on an unlocked Mac.

Model: Claude Sonnet 5.5 (claude-sonnet-5-5)

**Independent review (Claude Opus 5.5).** The occasional 2.3 pt was real, not a screen effect. The Mac rounds each scroll position, so one slider drag of 50 small changes moved the text about 20 pt. While nothing is typed or scrolled, every change now returns to the same remembered place. The Mac check covers a whole drag.

The first full online run ([49965511277](https://github.com/INFORMATION89/Commonplace/actions/runs/49965511277)) then found a second cause on Linux: a single correction trusts estimated heights, and with wider typefaces it landed up to two paragraphs away. The editor now checks where the text landed and corrects again. This reproduces on the Mac with Verdana, and the browser suite covers wide and narrow typefaces. One assertion was replaced: the scroll number need not return to its start, because estimates above the window change; the text itself must.

The second run ([49969594205](https://github.com/INFORMATION89/Commonplace/actions/runs/49969594205)) pointed at a third cause. The editor held the start of the paragraph, or a blank line above it, instead of the row being read. In a very long paragraph a spacing change could therefore move the text by more than a screen. It now holds the first visible row. The browser suite follows the same letters through short and very long paragraphs; a one-time sweep of 1,224 changes over six typefaces moved none of them by more than 2 pixels.

Model: Claude Opus 5.5 (claude-opus-5-5)

## Refined 3, 2026-12-17 (preview, still needs testing)

Decision: [D-051](../DECISIONS.md). One batch from the owner's feedback on Refined 2, then one correction round from the Opus review.

- **Full screen:** the title bar is a standard one in full screen and transparent when windowed (window callbacks). The window background does not influence the left rectangle, so it is no longer switched. A Mac check samples the toolbar band at four places, inspector open and closed, Everyday and a tinted palette, and expects one even colour. The check waits for the system's own "did enter / did exit full screen" notices; where the system never sends them (seen on the test Mac, also with a bare window) it reports NOT RUN rather than passing or failing. The fix is then verified only by the reviewer's measurement on a real screen. The window is compared with the screen less its top safe area (camera housing).
- **Block handle:** hover only, fades by opacity, goes on leave, typing, scroll and blur, and while a block is carried. It now also appears on tables, code blocks, pictures, dividers and other widgets. Click selects what a drag carries (`carried`); Shift-click extends; "Select Block" is a command.
- **Dragging:** a card of the real block (column-wide, a tall one capped with only its words fading), a slot at the landing place, neighbours slide (transforms only). Dropping on its own place makes no undo step. Escape, pointer cancel, window blur and letting go outside the page cancel; moving outside while pressed keeps dragging. A pointer drop never scrolls to the caret; the card glides straight onto the text, in every direction (the preview has the layout the move will have, the separator included).
- **Appearance:** three-stop sliders, percent steppers, small pop-ups from one table (D-051). The lists of choices and role properties are written once in appearance.mjs and sent to the panels in order.
- **Pictures:** centred; every size comes from the picture's proportions, so a picture with no size of its own (the sample SVG) fills the column up to the height share; a raster picture is never enlarged. One line box around the picture (normal paragraph spacing). Steps of 5% from either edge; a click or a cancelled pointer keeps Automatic. Captions follow the Captions style (family, size, weight, line height, spacing, quiet colour, centred). Slider and badge show the effective percent. The Size menu (Mac and browser/Android page) offers Automatic, Small 40, Medium 70, Full 100.
- **Font row:** matches the pop-up rows beside it (value colour, baseline, edges, round chevron), measured from a real capture within 1 pt, also with a long name (drawn from a picture of the name alone at pop-up size, cut off before the chevron).
- **Tested:** lint, 81 unit tests, all seven browser suites (new tests for every item above, including the web page without the Mac stand-in), Android emulator test. Mac self-test on an unlocked screen with `W1_UNATTENDED=1`, light and dark: all pass except the two full-screen checks (see above). Pictures were taken from real captures and looked at.

Model: Claude Sonnet 5.5 (claude-sonnet-5-5)
