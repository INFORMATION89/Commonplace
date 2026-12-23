# Design · Mobile (Android)

**Status.** List and Canvas are owner-confirmed directions. D-106 through D-108 cover the Android previews and version floor. Home interactions remain proposals. Follow [decisions](DECISIONS.md), current contracts and the active plan before research.

Consolidation review · Model: GPT-6

Model: SubQ Savant 1.4 Free

See [Android research](ANDROID_RESEARCH.md) for design alternatives, [Home](ANDROID_HOME.md) for gestures and [List and Canvas](LIST_AND_CANVAS.md) for shared behavior. Compare the original assignments with [A1 results](testing/ANDROID_A1.md) and [A2 results](testing/ANDROID_A2.md).

## Platform

- **Jetpack Compose with Material 3**, following Material 3 Expressive where the pinned version supports it. Native controls and theme roles first; no custom replacement for an ordinary button, field, sheet or bar.
- **Roboto Flex** bundled locally with its license, mapped to Material emphasis and scaled type. Preserve system text scaling and language fallback. Document typography stays independent from UI type.
- **Material Symbols** for icons. System icon sets only; no generated art.
- **Dynamic color** on Android 12 and later under D-108. The static scheme fallback was removed. Keep the document’s page tint separate from the app’s light and dark themes.
- **One web view, editor area only.** The shared CodeMirror editor is confined to the writing area; library, controls, menus, errors and save feedback stay Compose (D-003).
- **Blur is seasoning.** Try Haze on one small stationary surface (for example a list header) against a stock Material surface. No blur on moving content, no per-row blur, no blur over the editor.
- **Design and test around Android 15–18** with Android 12 as the floor (D-108) and the newest SDK as the target. Edge-to-edge, gesture navigation and predictive Back are the baseline.

## The library (List first)

- **All Notes is the complete library. Home is the arranged desk.** Never make a missing note look deleted because Home does not show it.
- **Search continuity.** Keep the query, selected result and scroll position when opening a note and returning. If a match disappears while editing, show updated results and keep a surviving neighbor in view; never turn search terms into note text.
- **Two notes named Trip.** When titles collide, give the distinguishing folder priority over generic preview text. Keep the full path available to accessibility services.
- **One prominent New note action**, within thumb reach. Open directly into writing; clear search on success, keep the query on failure.
- **Pinned above dates.** Pin moves one row; unpin returns to its date. Deletion goes to Recently Deleted and Undo restores it. Keep menu alternatives for every swipe.
- **A sticky date heading** under the app bar and search area while scrolling All Notes. Use native lazy-list support, not fixed offsets or a custom scrolling engine. Search stays one Results section.
- **Adaptive by width.** The Android list-detail pattern decides how many panes fit, including split screen. Keep one selected note while resizing. Back dismisses overlays and the keyboard before leaving the note.

## Home on a phone (proposal)

- **Open on a readable region**, not the whole desk. Offer **Fit desk** and named jumps (groups, sections, placed objects) through a native destination sheet. Keep the last useful location per device.
- **Panning is safe.** Dragging background pans. Holding an item then dragging moves it, with preview, one commit on release and Undo. A normal pan never changes placement.
- **Zoom by detail, not by shrinking everything.** Overview shows named regions and section shapes; the working area shows titles; close view adds previews. Controls and labels keep accessible sizes.
- **Return to previous view** after Fit or a jump. Ordinary pans do not build a Back history.
- **Capture without disturbing the arrangement.** New note writes immediately to the library, then offers an explicit **Place on desk**. An unplaced note is still in All Notes. Automatic placement is an open owner decision; the recommendation is explicit placement.
- **TalkBack path.** Destination list and named directional adjustments must let someone open, locate and reposition without pinch or drag.
- **Shared layout vs local view.** Switching devices must never rearrange the desk. Positions, viewport and conflict behavior are open storage questions.

## Writing on the phone

- **Keyboard never covers the caret.** Compose sizes the editing area and moves the toolbar with animated keyboard insets. Avoid keyboard-height polling or a second animation timer.
- **One writing surface, one title.** The shared editor owns the body; the native app bar holds navigation, save status and overflow. Never create a second editable title with its own pending name.
- **Formatting row.** The current writing preview offers Bold, Italic, Checklist, Undo and Redo while the keyboard is visible. Source uses Undo and Redo. Docked is the default with a floating option. Keep native selection and clipboard controls. More is an earlier proposal. Review access with a hardware keyboard.
- **Writing panel · Concept, on hold · 22 December 2026 · Model: Claude Opus 5.6.** The owner paused the phone work to focus on the Mac. Keep the “Phone · writing” row on the visual identity canvas as a reference, not a plan.
  - **Owner direction:** do not copy the part of [Obsidian 1.16](https://x.com/obsdmd/status/2135502483074281720) where a panel replaces the keyboard. Learn from how its interface is laid out.
  - **Layout ideas to revisit:** a small group of common tools with one separate button beside it, tools that change with a selection or a table, and named groups for the rest.
  - **Known limits:** moving, duplicating and deleting a line need new editor commands. The editor has no format for highlighting. Nothing was tried on a device.
- **Back order:** dismiss an active command surface, let Android hide the keyboard, then leave only on a committed request. Leaving waits for a confirmed save and close. A cancelled predictive Back gesture keeps the session intact.
- **Slash stays literal in A2.** D-107 defers the command menu until dismissal can reliably clear the request. Do not teach a shortcut that could leave Enter acting on a hidden command.
- **Resize and rotation.** Keep the active page, selection, reading position and toolbar preference. Preserve readable labels and touch targets when space is tight.
- **Autosave:** pause plus a maximum wait while typing; save at once when leaving. A delayed save must never let an old acknowledgement mark newer text clean. Renderer loss reopens the durable version in a fresh view with an honest warning; edits held only in a killed renderer are a reported boundary, not silently invented recovery.

## Accessibility and verification

Every control has a label; check TalkBack touch and speech, large text, light and dark, reduced motion, rotation and an external keyboard on the main flows. Report the actual device, OS, WebView and keyboard versions. A passing build is not proof of accessibility or device behavior.

## Rules for agents

- Never invent Android-specific spacing, colors or sizes; use Material theme roles or the component's token file.
- Never add a second action catalogue, a custom gesture engine or a separate animation dependency.
- Never let a delayed callback act on another note's session.
- Keep note content out of logs and out of saved UI state.
- Do not change the editor bridge contract without owner approval.

## Open questions

- Direct opening versus selection-first on a crowded desk.
- Where quick capture lands, and whether placement is automatic or explicit.
- Sticky identity, references and layout persistence.
- Which gestures are worth implementing beyond the menu alternatives.

See [D-032](DECISIONS.md), [D-021](DECISIONS.md) and [List and Canvas](LIST_AND_CANVAS.md).
