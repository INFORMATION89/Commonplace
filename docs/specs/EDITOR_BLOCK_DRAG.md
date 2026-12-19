# Editor block drag and drop (J16)

**Status:** Draft for owner review, 2026-12-19. Not approved, no code written.
**Area:** `editor/`, the shared writing editor. Mac first; Android and Windows reuse it.
**Reference:** Notion on desktop, as the owner asked. Where this document is silent, copy
Notion. Where it differs, this document wins, because Commonplace keeps its own Markdown
model: a heading owns a section, a list item owns its children, and the note is plain
Markdown that must stay readable outside the app.

**Sources:** the owner's F7 feedback (J16, 2026-12-18), the note
"2026.12.17 Commonplace Evaluation", D-049 (a heading moves its section), D-070
(dragging and tables), D-073 (the handle zone), and the editor code at `49063bb`.

**Model:** SubQ Savant 1.4 Free (subq-savant-1.4-free)

## How to read this

| Word | Meaning |
|---|---|
| **MUST** | Required for J16. A failing case blocks it. |
| **SHOULD** | Wanted in J16; park it with a reason if it costs more than its share of the batch. |
| **LATER** | Written down so it is not lost, but not part of J16. |
| **OPEN** | A choice the owner has not made. The recommendation is below; do not invent a different one. |

Every rule is testable. Appendix A gives each one an ID and a starting case, so a test can
be written before a fix. Appendix B maps the current code.

## 1. Terms

- **Block:** a unit the handle can carry: a paragraph, a heading with its section, a list
  item with its children, a quote, a code block, a table, a picture, a divider or an HTML
  block.
- **Run:** the exact text a block occupies, as whole lines. A run always starts at a line
  start and ends at a line end (or the end of the note).
- **Carry:** the run being dragged, plus everything that belongs to it (a heading's
  section, an item's children).
- **Handle:** the margin button that picks a block up.
- **Card:** the floating preview of the carry.
- **Void:** the empty space left where the carry was.
- **Slot:** the open space that shows where the carry will land. It is the drop line.
- **Drop point:** a legal landing place, as a position among a parent's children.

## 2. What a drag may change

A drag is a plain text move inside one note. It MUST:

1. Change only the order or nesting of whole blocks. It never creates, deletes, duplicates
   or rewrites the words of a block.
2. Leave the note in one transaction: exactly one undo step for a move, zero for a cancel
   or a no-op.
3. Never touch the front matter, a note's id, its line endings or anything outside the
   moved run and the seams it leaves and joins. Every inserted separator uses the line
   ending already used at that seam: a CRLF note stays CRLF, and a mixed note keeps its
   mix.
4. Be all or nothing. If the move cannot be completed, the document is left exactly as it
   was; there is no half move.
5. Keep the note valid Markdown at every intermediate state that can be saved. The void
   and slot are decorations, never document changes, so a save during a drag writes the
   unchanged text.

The only text a drag may add or remove besides moving the run is:

- up to one blank line at a seam, when Markdown would otherwise join two neighbours
  (two paragraphs, two lists of the same kind, a list and indented code);
- a list's own numbering, recalculated in the same transaction when order or nesting
  changes.

Both are consequences of the move, not edits to a block's content. They follow the rules
already in `blocks.mjs` (`needsBlank`, `joins`, `renumber`) and are extended, not replaced.

## 3. What can be carried

| Where the pointer is | Carried |
|---|---|
| Paragraph, quote, code block, divider, HTML block | That block |
| Heading at the top level | The heading and its section, up to the next heading of the same or a higher level |
| Heading inside a list item or quote | The item or quote that holds it; it is not a section |
| List item | The item and all its children |
| Table (anywhere in it) | The table, when it is a top-level block; otherwise the list item that holds it |
| Picture on its own line | The picture block |
| Picture inside a line of text | The line's block, with the picture in it |
| Table row or column grip | Nothing by the block handle; the grip has its own drag (D-070) |
| Front matter | Never |
| A table cell's text selection | Not a block drag |

The smallest movable thing at the pointer wins, from the inside out: an inline picture
belongs to its paragraph, a table inside an item belongs to the item, and a heading inside
an item belongs to the item. This keeps a drag from unexpectedly pulling a fragment out of
a larger structure.

## 4. Picking up, and clicking

The handle is a margin overlay, never in the text flow (D-073).

1. **MUST show only near the block's left margin.** It appears while the pointer is within
   `dragging.hoverZone` left of the block's first drawn character, markers and checkboxes
   included, and hides when the pointer is over the text or further away. It never covers
   the first letters of a line (the `room` check in `dragging.mjs`).
2. **MUST hide when there is no room**, below `dragging.narrowest`, and in Source view.
3. **MUST follow the block under the pointer**, fading in where it now is. It never slides
   across the text from one block to another.
4. **MUST go away on pointer leave, typing, scrolling and window blur.**
5. **A press is a click until it moves `dragging.threshold` pixels.** A click selects the
   block (or section, or item) the handle carries. Shift-click extends the selection.
   Focus stays in the note. A drag that started selects nothing.
6. **MUST use pointer capture for the press.** `pointercancel` and `lostpointercapture`
   cancel; they never drop.
7. **A solo picture is picked up by itself:** press it and drag to move it; a press that
   goes nowhere selects its whole line.
8. **MUST close an open table cell editor when a drag starts**, as D-070 says.
9. **No pickup during IME composition**, in the raw source view, or while a table grip or
   picture resize is already dragging.
10. **Touch:** the handle belongs to the block holding the caret, as today. The drag still
    needs a keyboard equivalent; see §12.

## 5. While carrying

1. **MUST show a card that is a faithful preview of the carry**: the rendered lines,
   cloned, at the editor's width, with the same styles. Its left edge is the writing
   column's left edge and never travels sideways.
2. **MUST keep the grab point under the pointer.** The card starts exactly where the block
   is, so nothing jumps when it lifts.
3. **MUST draw the card smaller and slightly see-through while carrying**
   (`dragging.cardScale`, `cardOpacity`), and full size and opaque as it lands.
4. **MUST cap a tall carry** at `dragging.cardMax` and fade its last `dragging.cardFade`
   pixels, so a long section stays usable.
5. **MUST replace the carry with a void** (or an empty slot at its own place) and draw no
   caret or selection in the note while carrying.
6. **MUST open exactly one slot** at the landing place, and no other.
7. **MUST keep dragging while the pointer is outside the window.** Only the release
   cancels (D-070). The card follows the pointer up to the window's edge.
8. **MUST end cleanly if the window loses focus, the note changes or closes, or the
   document changes from outside.** Cancel first, then let the other action happen; never
   apply a stale drop.
9. **MUST respect Reduce Motion**: no slide, glide or fade, but the card still follows the
   pointer and lands instantly where it would have animated.

## 6. Where a block may land

The note is a tree of blocks. A drop point is a place among the children of one parent:
before child *i*, or after the last child. This one model covers paragraphs, list items,
tables and pictures.

A landing place MUST:

1. Be a sibling boundary of the carry's parent (its own level), or a child boundary at a
   legal deeper or shallower level (§10 for lists).
2. Never be inside the carry or one of its descendants.
3. Never make Markdown join two blocks that must stay separate: two lists of the same
   kind, two indented code blocks, or a list followed by indented code. Such a point is not
   offered at all; the slot never shows it.
4. For a heading's section, be before a heading of the same or a higher level, or at the
   end of the note (D-049's rule, which the drag already follows).
5. For the very top and very bottom: a slot above the first block and after the last block
   always exists for a top-level carry.

At least one drop point always exists: the carry's own place. Dropping there is a no-op.

## 7. The slot (the drop line)

1. **MUST be at the exact landing boundary**, never inside a line or on top of the carry.
2. **MUST show the final position.** The slot's top is where the carry's first line will
   be after the move, measured on the layout without the carry and the slot. Within 1 px
   once the slide settles.
3. **MUST be indented to the target level** for a list (the marker column of the item it
   would become a child of, or the sibling's marker column).
4. **MUST be one line of the writing column's width** at that level. It is a thin accent
   line, not a filled block.
5. **MUST not flicker** between neighbouring points while the pointer moves slowly. The
   choice uses the nearest fixed top, not the animated one.
6. **MUST be visible without colour alone.** The line plus the card's position carry the
   meaning; the line keeps a 3:1 contrast against the page in light, dark and high contrast.
7. **MUST show at the carry's own place** (so the pointer can return home) and disappear
   when the drag ends.

## 8. Release and result

1. **A release on a valid slot moves the carry there**, as one transaction with the
   renumbering it needs.
2. **Releasing at or above the top edge drops at the topmost slot offered for the current
   pointer level** (D-070: first in the note for a top-level block). It never changes the
   nesting level beyond the one the slot already showed.
3. **Releasing beside or below the window cancels** (D-070).
4. **Releasing on the carry's own place is a no-op**: no text change and no undo step.
5. **The caret follows the carry only if it was inside it.** Otherwise it stays where it
   was, and the page keeps the reading place; a pointer drop never scrolls to the caret.
6. **The card settles into the slot** (or back to the block's place on a cancel), becoming
   full size and opaque. Neighbours glide from where they are drawn, over the same time.
7. **After the move, the carry is where the slot was.** No second correction jump.

## 9. Cancel

A cancel MUST leave the document byte-identical and add no undo step. It happens on:

- Escape, at any time, before or after the card lifts;
- releasing outside the window;
- `pointercancel` or a lost pointer capture;
- window blur or the page becoming hidden;
- the note being switched, closed or reloaded;
- the document changing from outside the drag (a host message, an id insertion, an
  outside reload);
- a resize or scroll that leaves no legal drop point.

The card flies back to the block's place, kept inside the window, and never fades away
(D-070). The reading place is kept. A cancel during the landing animation still leaves the
note unchanged.

## 10. Lists and nested items

J16 has two parts. **J16a** hardens the drag that exists (siblings at one level).
**J16b** adds nesting by drag. Both are in one batch (owner, 2026-12-19), worked and
reviewed in that order.

1. **MUST carry an item's children with it**, keeping their relative indentation.
2. **MUST rebase indentation when the level changes.** Moving a nested item out means
   removing the level's indent from every line of the carry; moving it in means adding it.
   Children keep their relative extra indent. Reuse the arithmetic in `indentItems`.
3. **MUST offer child slots.** Hovering over an item's middle offers the end of its
   children as a landing place. Moving right widens the legal levels; moving left narrows
   them. This is how Notion nests by drag.
4. **MUST refuse to drop into itself or a descendant.** The slot is not offered.
5. **MUST renumber ordered lists in the same transaction**, only the lists whose order or
   nesting changed.
6. **MUST keep an item's own marker type and checkbox text.** A bullet dropped into a
   numbered list keeps its bullet and starts a new list; nothing is converted silently.
   Task items keep `[ ]`/`[x]`.
7. **MUST keep a list valid**: no item lands between an item and its children; no blank
   line appears inside an item.
8. **LATER: carrying a whole list or several selected items.** The block handle carries
   one item (with children); multi-block drag is OPEN-3.

## 11. Headings, tables and pictures

**Headings.** A heading at the top level carries its section (D-049). It lands only before
a heading of the same or a higher level, or at the end. The slot shows the section boundary.
A heading inside an item or quote is not a section; the item or quote is carried instead.
Folds in a moved section stay folded.

**Tables.** The whole table is one block and drags as one. The row and column grips keep
their own drag (D-070); a grip drag never starts a block drag and is one undo step. A cell
editor closes when a block drag starts. A table is never split by a drag, and a table
inside a list item is carried with the item (§3).

**Pictures.** A solo picture drags by itself or by its handle. An inline picture travels
with its paragraph and gets no card of its own. The Markdown link and the attachment path
move unchanged; no attachment file is created, renamed or deleted. A missing attachment
still carries its link and placeholder.

## 12. Keyboard and other paths

Every pointer action MUST have a non-pointer path (DESIGN_DIRECTION principle 12).

1. **Move Up/Down** already moves the block or selection past its neighbour, with `⌥↑` and
   `⌥↓` among its keys. It keeps the caret with the moved block, restores folds, and is one
   undo step. A heading moves its section only past a sibling section (D-049).
2. **Select Block** selects what the handle would carry; Move Up/Down then moves it.
3. **A refused keyboard move changes nothing** and says nothing changed.
4. **OPEN-1: the shortcut.** The owner's feedback said `⌥⇧↑↓`. On macOS that extends
   the text selection by paragraph in normal text fields, and `⌥↑`/`⌥↓` already move
   blocks here. Notion uses `⌘⇧↑↓`. **Decided 2026-12-19: `⌘⇧↑↓`, with the existing keys
   kept as aliases.**

## 13. Accessibility and motion

1. The handle MUST be a button with a name ("Click to select, drag to move") and MUST NOT
   be the only way to do anything.
2. The card MUST be inert and `aria-hidden`; it never takes focus.
3. A keyboard move SHOULD be announced by VoiceOver (a live message with the block's first
   words and the new place).
4. Reduce Motion MUST remove the slide, glide and fade, not the function.
5. Forced colours and high contrast MUST keep the handle and slot visible.
6. Large text MUST NOT push the handle over the text; if the margin has no room, the
   handle hides and the keyboard path remains.

## 14. Performance

A drag on a long note (800 sections, the existing performance fixture) MUST stay
responsive: no full-document reparse per frame, no per-frame clone of the whole note, and
the card built once per drag. The performance report is a report, not a gate.

## 15. Out of scope for J16 (LATER unless the owner says otherwise)

- Multi-block drag of a selection (OPEN-3).
- Dragging between notes or windows.
- Dropping files from Finder onto the editor.
- Columns or other layout containers.
- Moving table rows or columns by dragging outside the table (the grips cover it).
- Reworking touch to a long-press model.
- Changing the table grip's own drag.
- Dragging selected text (a text move, not a block move).

## 16. Open decisions for the owner

| ID | Question | Options | Recommendation |
|---|---|---|---|
| OPEN-1 | Keyboard shortcut for moving a block | `⌥⇧↑↓` as written; `⌘⇧↑↓` as Notion; keep `⌥↑`/`⌥↓` only | **Decided 2026-12-19: `⌘⇧↑↓`.** The existing keys stay as aliases. `⌥⇧↑↓` is the standard "extend selection by paragraph" on macOS, so it would fight normal text selection |
| OPEN-2 | Is nesting by drag part of J16? | (a) J16a and J16b together; (b) J16a now, J16b next; (c) reorder only, no nesting | **Decided 2026-12-19: (a), both in one batch.** The matrix still marks which cases are reorder (A) and which are nesting (B), so they are reviewed in that order |
| OPEN-3 | Multi-block drag | Now, or later | Later: it needs a selection model and its own data-safety cases |
| OPEN-4 | Caret after a drop | Follow the moved block always; follow only if it was inside; stay | Follow only if it was inside: it keeps the reading place, which is already tested |
| OPEN-5 | Slot at the carry's own place | Show it and no-op; show nothing | Show it: the pointer can return home and the result is the same |
| OPEN-6 | List marker on drop into another list type | Convert to the target's type; keep its own and start a new list | Keep its own: a drag must not rewrite a block's text |
| OPEN-7 | Auto-scroll outside the window | Keep scrolling; stop | Stop: leaving the window is how a cancel starts |

## 17. Development brief

**Goal:** make every P0 and P1 case in Appendix A pass, in the order below, without a new
dependency or a bridge change.

**Starting point:** `49063bb` (M2 F7, already in `main`). Branch from `main` as
`claude/j16-block-drag` unless the coordinating session gives another integration branch.

**Area:** `editor/` only, plus `docs/specs/EDITOR_BLOCK_DRAG.md` and an entry in
`docs/HANDOFF.md`. Do not change `core/`, the file format, `docs/specs/EDITOR_HOST.md`, or
the editor bridge.

**Order of work:**

1. Add the missing cases to `editor/test/` first, as failing tests, using the existing
   harness. Do not write a new harness or a new browser suite if an existing suite fits.
2. Fix data-safety cases (P0 in the `UN` and `CX` groups): exact cancel, exact undo, line
   endings, front matter, one transaction.
3. Fix the core pointer cases (`PK`, `SL`, `DP`, `HD`, `TB`, `PC`, `SC`).
4. Then J16b (`LS` nesting), in the same batch (owner, 2026-12-19), after J16a is
   reviewed.
5. Park anything over about a quarter of the batch, with a reason, and finish the rest.

**Rules for the work:** reuse `blocks.mjs`'s model (`blockUnits`, `dropPoints`, `relocate`,
`renumber`); extend it, do not add a second drag system. All sizes and timings stay in
`config.mjs` or `appearance.mjs`; no hard-coded values. Use the note's own line ending for
every inserted separator. Never rewrite text outside the moved run and its seams.

**Checks:** `cargo` is untouched. In `editor/`: `npm run lint && npm test`, then
`npm run build`, then the browser suites (`node test/refine.cjs`, and any suite that
gains cases). Run the Mac app self-check once, in one appearance, if a Mac build is
available; say so if it is not.

**Stop and ask** before: a new dependency (including a CodeMirror drag extension), a
bridge or file-format change, or a behavior this spec does not cover.

**Report, per the owner's work rules:** each case done, partly done or parked; each choice
made without asking; what was tested and how; what could not be checked; the commit and
the CI result.

**Acceptance:** every P0 and P1 case in the J16 batch passes or is parked with an owner
decision; no P0 parked; `npm run lint`, the node tests, the touched browser suites and
the build pass; no new dependency; no change outside `editor/` and the allowed docs.

## Appendix A: case matrix

Columns: **P** priority, **B** batch (`A` J16a, `B` J16b, `L` later), **Now** what exists
today (`yes` covered by a named test, `part` partly, `no` none). A `no` marked
`(manual)` or `(unit)` is best checked by hand or as a unit test instead of a browser
case. The test names are from `editor/test/refine.cjs` and the other suites at `49063bb`.

### Pickup and handle (PK)

| ID | P | B | Start | Do | Expect | Now |
|---|---|---|---|---|---|---|
| PK-01 | 0 | A | Paragraph, pointer in the margin | Move the pointer over the text and then into the margin | The handle shows only in the margin, never over the first letters | yes |
| PK-02 | 1 | A | Two paragraphs | Move the pointer from one block's margin to the next | The handle fades in at the new block; it does not slide across the text | yes |
| PK-03 | 1 | A | Handle shown | Leave the page; type; scroll; blur the window | The handle hides on each | yes |
| PK-04 | 0 | A | Two paragraphs | Press the handle and release without moving; then Shift-press another | The first block is selected; Shift extends; focus is in the note; no card | yes |
| PK-05 | 0 | A | Solo picture | Press and drag; then press and release | Drag moves the picture; a press selects its line | part |
| PK-06 | 0 | A | Table with a cell being edited | Start a block drag from the table's handle | The cell editor closes first; the table is carried | part |
| PK-07 | 1 | A | Markdown Source view | Hover the margin | No handle | no |
| PK-08 | 1 | A | IME composition | Try to pick up a block | Nothing is picked up; the composition is untouched | no (manual) |
| PK-09 | 2 | A | Narrow window; coarse pointer | Hover; then put the caret in a block on a touch screen | No handle when there is no room; on touch the handle belongs to the caret's block | yes |

### While carrying (DR)

| ID | P | B | Start | Do | Expect | Now |
|---|---|---|---|---|---|---|
| DR-01 | 1 | A | Paragraph | Lift it | The card clones the drawn lines at the editor's width, left edge at the writing column's left | yes |
| DR-02 | 1 | A | Paragraph | Lift, then move | The grabbed point stays under the pointer; nothing jumps at pickup | yes |
| DR-03 | 1 | A | Tall section | Lift | The card is capped with a fading end; small and see-through while carrying | yes |
| DR-04 | 1 | A | Paragraph | Lift | The source run is a void; no caret or selection is drawn | yes |
| DR-05 | 1 | A | Paragraph | Lift and move over several blocks | Exactly one slot exists at all times | yes |
| DR-06 | 2 | A | Paragraph | Drag left and right | The card's left edge never moves sideways | yes |
| DR-07 | 1 | A | Any | Repeat a drag with Reduce Motion on | No slide, glide or fade; the card still follows and lands instantly | part |

### Slot (SL)

| ID | P | B | Start | Do | Expect | Now |
|---|---|---|---|---|---|---|
| SL-01 | 0 | A | Paragraph | Drag to every offered place | The slot only appears at a place where a drop succeeds | part |
| SL-02 | 1 | A | Paragraph | Drag over a target and release | The slot's top equals the landed block's top, within 1 px | part |
| SL-03 | 1 | A | Three paragraphs | Drag above the first and below the last | A slot appears at the very top and the very bottom | part |
| SL-04 | 1 | B | Nested list | Drag an item to a sibling level and to a child level | The slot's indent matches the target level | no |
| SL-05 | 2 | A | Paragraph | Move the pointer slowly between two neighbours | The slot does not flicker back and forth | no |
| SL-06 | 2 | A | Any | Check light, dark and high contrast | The slot and handle stay visible, not by colour alone | part |
| SL-07 | 1 | A | Paragraph | Return the card to its own place | The slot shows there; release changes nothing | part |

### Drop (DP)

| ID | P | B | Start | Do | Expect | Now |
|---|---|---|---|---|---|---|
| DP-01 | 0 | A | `One. Two. Three. Four.` | Drag Two between Three and Four | `One. Three. Two. Four.` | yes |
| DP-02 | 1 | A | Same | Release at or above the top edge | The block is first (D-070) | yes |
| DP-03 | 0 | A | Same | Release outside the window | Cancel; text unchanged | yes |
| DP-04 | 0 | A | Same | Release below the bottom edge | Cancel; text unchanged | yes |
| DP-05 | 1 | A | Same | Drop at the bottom slot | The block is last; no trailing blank line is added | part |
| DP-06 | 1 | A | Same | Drag One just past Two | The slot shows after Two and the order swaps once | no |
| DP-07 | 1 | A | Same | Drop on the own place | No text change and no undo step | yes |
| DP-08 | 1 | A | Long note, scrolled | Drop a block | The reading place is kept; the page does not jump to the caret | yes |
| DP-09 | 1 | A | Caret in another block | Drag and drop | The caret stays unless it was inside the carry, then it follows | part |
| DP-10 | 0 | A | Any | Change the document from the host during the drag, then release | Cancel; text unchanged; no stale drop | no (unit) |

### Cancel (CX)

| ID | P | B | Start | Do | Expect | Now |
|---|---|---|---|---|---|---|
| CX-01 | 0 | A | Mid-drag | Press Escape before and after the lift | Cancel; exact text | yes |
| CX-02 | 0 | A | Mid-drag | Release outside; send `pointercancel`; lose capture | Cancel each time | part |
| CX-03 | 0 | A | Mid-drag | Blur the window | Cancel | no |
| CX-04 | 1 | A | Mid-drag | Switch or close the note | Cancel first, then switch | no |
| CX-05 | 1 | A | Mid-drag | An outside change arrives | Cancel; no stale move | no |
| CX-06 | 0 | A | Mid-drag over another block | Cancel | Exact original bytes; no undo step | yes |
| CX-07 | 1 | A | Scrolled note | Cancel | The reading place is kept; the card returns to the block, never fades | yes |
| CX-08 | 1 | A | Drop, then Escape during the landing | Wait for it to settle | The drop stands; no second text change and no extra undo step | no |

### Undo and data safety (UN)

| ID | P | B | Start | Do | Expect | Now |
|---|---|---|---|---|---|---|
| UN-01 | 0 | A | Paragraph moved | Undo; redo | One undo returns it; redo moves it again | yes |
| UN-02 | 0 | A | Note with blank lines, CRLF and no final newline | Drag; undo | Byte-identical to the start | part |
| UN-03 | 0 | A | CRLF note | Drag across blocks that need a separator | Every inserted separator is CRLF; no LF is introduced | no |
| UN-04 | 0 | A | Note with front matter | Drag the first content block | The front matter and id are identical | no |
| UN-05 | 0 | A | Native host | Save during a drag; drop; save again | The first save has the old text; the second has the final text once | no |
| UN-06 | 0 | A | A move that the rules refuse | Try it by drag and by keyboard | Nothing changes; no partial edit | part |
| UN-07 | 1 | A | Native host | Drag | The host sees one `changed`, not the void or slot | no |
| UN-08 | 0 | A | Type, then drag, then undo twice | Undo twice | The drag is undone first, then the typing | part |

### Lists and nesting (LS)

| ID | P | B | Start | Do | Expect | Now |
|---|---|---|---|---|---|---|
| LS-01 | 1 | B | Item with children | Drag the item | Children travel, relative indent kept | part |
| LS-02 | 0 | B | Nested item | Drop it at a shallower level | Every line is rebased; children keep relative indent | no |
| LS-03 | 1 | B | Item with children | Drop another item into it | The item becomes its last child at the right indent | no |
| LS-04 | 0 | B | Item with a child | Try to drop the parent into its own child | No slot is offered; nothing changes | no |
| LS-05 | 1 | B | Ordered list | Reorder items; then undo | Renumbered in the same step; undo restores the numbers | yes |
| LS-06 | 1 | B | Task list | Move a task item | `[ ]`/`[x]` text and state unchanged | no |
| LS-07 | 1 | B | Bullet item, numbered target | Drop it between numbered items | The bullet stays; a new list starts; no silent conversion | no |
| LS-08 | 1 | B | Last item | Move another item to the end | Separators are right; no blank line inside the list | part |
| LS-09 | 1 | B | First item | Drag it above itself and out | Above itself is a no-op; out changes the level | no |

### Headings (HD)

| ID | P | B | Start | Do | Expect | Now |
|---|---|---|---|---|---|---|
| HD-01 | 1 | A | Heading with paragraphs | Drag the heading | The whole section travels | yes |
| HD-02 | 1 | A | Heading H2 and another H2 | Drag the first section past the second | It lands only before a same/higher heading or at the end | yes |
| HD-03 | 1 | B | Heading inside a list item | Hover its margin | The item is carried, not the heading section | no |
| HD-04 | 1 | A | Folded section | Drag it | Folds stay folded | yes |
| HD-05 | 1 | A | Section after other blocks | Release at the top edge | The section is first | part |

### Tables (TB)

| ID | P | B | Start | Do | Expect | Now |
|---|---|---|---|---|---|---|
| TB-01 | 0 | A | Table | Drag its handle | The whole table moves as one block | yes |
| TB-02 | 0 | A | Table | Drag a row or column grip | No block drag starts; one undo step for the grip move | yes |
| TB-03 | 1 | A | Table between paragraphs | Drag it to the top and the bottom | It lands whole, never split | part |
| TB-04 | 1 | A | Table | Try to drop it inside a paragraph or across a section boundary | The slot rules apply; the table is never split | no |
| TB-05 | 1 | A | Table cell with selected text | Drag the selected text | This is a text drag, not a block drag | no |

### Pictures (PC)

| ID | P | B | Start | Do | Expect | Now |
|---|---|---|---|---|---|---|
| PC-01 | 0 | A | Solo picture | Drag it by itself and by its handle | Markdown and attachment path move unchanged | part |
| PC-02 | 1 | A | Picture inside a paragraph | Drag the paragraph | The picture travels with it; no separate card | yes |
| PC-03 | 1 | A | Picture with caption and width | Drag it | The card shows the picture, caption and width as drawn | no |
| PC-04 | 1 | A | Missing attachment | Drag the block | The link and the placeholder move | no |

### Auto-scroll (SC)

| ID | P | B | Start | Do | Expect | Now |
|---|---|---|---|---|---|---|
| SC-01 | 1 | A | Long note | Hold the card near the bottom edge | The page scrolls with a speed ramp and stops at the end | yes |
| SC-02 | 1 | A | Long note, scrolled down | Hold near the top edge | The page scrolls up and stops at the top | no |
| SC-03 | 1 | A | Long note | Scroll while carrying | The slot retargets without flicker | no |
| SC-04 | 1 | A | Mid-drag | Move the pointer outside and back | Scrolling stops outside and resumes inside | no |
| SC-05 | 2 | A | Reduce Motion | Hold near an edge | Auto-scroll still works; slides are instant | no |

### Keyboard (KB)

| ID | P | B | Start | Do | Expect | Now |
|---|---|---|---|---|---|---|
| KB-01 | 1 | A | Three paragraphs | Move Down, Move Up | The paragraph swaps with its neighbour; one undo step | yes |
| KB-02 | 1 | A | H2 with text, then another H2 | Move Up/Down | The section moves only past a sibling section (D-049) | yes |
| KB-03 | 1 | B | Nested ordered items | Move an item | Children move; numbering follows; one undo step | yes |
| KB-04 | 1 | A | A move the rules refuse | Move | Nothing changes | yes |
| KB-05 | 1 | A | Caret in the moved block | Move it | The caret stays with it; folds are restored | yes |
| KB-06 | 1 | A | Any block | Use `⌘⇧↑↓` to move, then `⌥⇧↑↓` | The block moves with `⌘⇧↑↓`; `⌥⇧↑↓` still extends the text selection by paragraph | yes |

### Accessibility and motion (AX)

| ID | P | B | Start | Do | Expect | Now |
|---|---|---|---|---|---|---|
| AX-01 | 1 | A | Any block | Use Select Block, then Move Up/Down | The same result as a drag, without a pointer | yes |
| AX-02 | 1 | A | Any | Inspect the handle and card | The handle is a named button; the card is inert and hidden from assistive tech | yes |
| AX-03 | 2 | A | VoiceOver | Move a block by keyboard | The new place is announced | no |
| AX-04 | 1 | A | Reduce Motion | Drag and drop | The function works; motion is instant | yes |
| AX-05 | 2 | A | Forced colours, high contrast | Drag | The handle and slot stay visible | part |
| AX-06 | 2 | A | Large text | Hover the margin | The handle never covers the text; it hides when there is no room | no |

## Appendix B: current code map

- `editor/src/dragging.mjs`: `BlockDrag`. Handle, hover, pickup, card, retarget,
  auto-scroll, drop and cancel. The pointer lives here.
- `editor/src/dropslot.mjs`: the drag field and decorations, the void and slot widgets,
  `landingTop`, `makeCard`, `slide`, `holdReading`.
- `editor/src/blocks.mjs`: `blockUnits`, `dropPoints`, `relocate`, `moveBlockTo`,
  `moveBlock`, `indentItems`, `renumber`. The text model lives here.
- `editor/src/editor.mjs`: `dropPoints`, `selectBlock`, `moveBlockTo`, `move`, `numbered`,
  `refolded`.
- `editor/src/config.mjs`: `dragging` and `motion` tokens.
- `editor/test/refine.cjs`: the drag cases that exist (pickup, card, slot, cancel, undo,
  heading section, pictures, tables, narrow touch).
- `editor/test/blocks.test.mjs`, `editor/test/structure.test.mjs`: unit tests of the block
  model.

Known gaps in the code, which the matrix turns into failing tests first:

1. `dropPoints` only offers sibling slots; there is no child slot and no level choice
   (LS-02, LS-03).
2. `relocate` moves text as written without rebasing indentation (LS-02).
3. Inserted separators are always `\n`, whatever the note's line ending (UN-03).
4. Blur already cancels, but no test covers it. An external document change relies on
   the drag field resetting, with no explicit cancel path or test (CX-03, CX-04, CX-05,
   DP-10).
5. Multi-block selection drag and multi-note drag do not exist (LATER).

## Appendix C: what we borrow from Notion

To be checked against Notion while implementing; this document wins where they differ.

| Behavior | Borrow? |
|---|---|
| A margin handle on hover; click selects, drag moves | Yes |
| A translucent card and an insertion line | Yes |
| Drop between any blocks, at the top and the bottom | Yes |
| Drop into a list item or out of it by moving the pointer right or left | Yes (J16b) |
| A heading is an ordinary block | No: Commonplace's heading owns its section (D-049) |
| Multi-block drag of a selection | Later (OPEN-3) |
| Escape cancels; releasing outside cancels | Yes |
| Auto-scroll near the edges | Yes |
| One undo step | Yes |
| `⌘⇧↑↓` moves blocks | Yes (decided, OPEN-1) |
| Table rows and columns by grips | Yes, already decided (D-070) |
