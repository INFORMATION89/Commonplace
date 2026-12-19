# List and Canvas on Android and desktop

18 December 2026 · Model: GPT-6

**Owner-confirmed direction.** Keep developing the original List experience while researching Canvas. Both remain available on Android and desktop. A person who prefers List must be able to work entirely there. The [mobile Home study](ANDROID_HOME.md) explores the spatial experience. [D-032](DECISIONS.md) and the [active roadmap](DEVELOPMENT_PLAN.md) keep layout separate from filing. The controls, defaults and batches below are recommendations.

## What switching means

| Where | List | Spatial view |
| --- | --- | --- |
| Top level | **All Notes** includes every library note, including unplaced notes. | **Home** shows the objects someone arranged on their desk. |
| Binder | Notes in that binder, with notebook context. | A structured shelf of notebooks. |
| Notebook | Pages in that notebook. | A contained canvas with pages and nearby objects. |
| Open note | The same editor regardless of how the note was reached. | Return to the originating location. Switching Live Preview and Markdown source stays independent of library navigation. |

At the top level, **Home** and **All Notes** communicate different coverage. A generic view toggle could make a missing note look deleted. Within a notebook, a visible **List / Canvas** choice makes sense because the notebook stays the same. A Binder can say **List / Shelf**. The exact membership of a notebook canvas is still open.

**Proposed defaults.** Keep All Notes as the initial screen during development. When both experiences exist, let people choose where to start per device. A phone could start in List while a laptop starts on Home. Keep Home itself canvas-first. An automatic change in available width must never change that preference. No preference storage or sync design is approved here.

## A concrete trip through both views

1. In All Notes, search for “charger”. The Work and Family results called “Trip” are distinguishable by path.
2. Choose **Show on canvas** on Work/Trip. Focus its existing placement. If it lives only in a notebook, offer that notebook. When there is no placement, keep Open available and explain that the note is unplaced.
3. Return to the search. Keep the query, scope, result identity and scroll position. Restore keyboard focus to the result when applicable. If editing removed the match, show the current results and retain the nearest surviving row.
4. On Home, **Show in list** should locate the same item in its containing list. If an old filter hides it, offer to reveal it temporarily and preserve the original filtered view for Back. Never silently clear an unrelated search.
5. Pinning a result changes its library ordering only. Moving an existing card changes its position only. Neither action files, duplicates or edits the note. If multiple placements become possible, present the matching locations before choosing one.

A switch that would leave an open editor must use the existing save and conflict rules. On desktop, preserve the open editor when only its neighboring pane changes. A cancelled navigation or failed save keeps the draft and both prior locations intact.

## Reference findings

- [Apple Notes on iPhone](https://support.apple.com/en-gb/guide/iphone/iph65637affe/27/ios/27) and [Mac](https://support.apple.com/guide/notes/view-your-notes-apd8b73d28be/mac) offer list and gallery presentations. Borrow the continuity of the current folder. A gallery alone cannot represent intentional free placement.
- [Notion views](https://www.notion.com/help/views-filters-and-sorts) keep presentation settings per view. Preserve the list's search and scroll independently of canvas zoom and location.
- [Obsidian Bases](https://obsidian.md/help/bases/views) distinguishes shared filters from view-specific ones. For Commonplace, make the current collection visible and avoid a hidden list filter making canvas objects disappear.
- [Milanote nested boards](https://help.milanote.com/en/articles/9860073-nesting-boards) keep a path through nested locations. Use that path for returning to a containing notebook when a search result has no Home placement.

## Parallel work without collisions

The Android checkpoint is `3a2eae0`. The Mac comparison is `49063bb`. Inspect those revisions through Git. These observations are from source and existing reports, not new device tests.

| Work | Evidence and recommended next step |
| --- | --- |
| Keep A1 usable throughout A2 | Preserve search, grouping, previews, folder labels, duplicate-title disambiguation, New note and list position. Open Work/Trip from search and return through the A2 editor. No canvas dependency. |
| Candidate independent list batch | Mac `NoteTable.swift` floats group headings. Android `ui/NotesScreen.kt` uses ordinary heading items inside its lazy list. Try persistent section headings below the measured app bar and search area. Check the current group remains legible at large text sizes, without covering a row or adding a second blur. Keep accessible heading navigation, stable row IDs, Ctrl+F and Ctrl+N. |
| Actions requiring coordination | Android displays pins but lacks Pin and Unpin commands in A1. Mac checks stable identity before pinning. Use the existing core and avoid adding an ID merely to pin an unedited file. A2 currently owns the session and store. Schedule those writes after coordination and independent review. Preserve D-100's preference for native swipes. |
| Desktop continuity | Keep All Notes reachable from the sidebar, existing keyboard focus behavior, optional split editing and per-window pane choices. Verify Mac behavior before porting to Windows. Avoid a desktop redesign just to mirror the phone. |
| Canvas research | Compare named jumps and direct opening against selection first, using the same example notes. Keep all layout and capture experiments isolated until approved. |

### Smallest independent list assignment for review

Use the A1 checkpoint in a separate worktree. Own only Android `ui/NotesScreen.kt` and a dedicated list test file after verifying ownership. Keep changes out of the A2 checkout, session, store, editor, navigation shell, dependency pins and CI. Reuse A1's existing test fixtures. Confirm the search header and measured insets allow a sticky heading with the pinned Compose version. Reject a solution that relies on fixed offsets or a custom scrolling engine.

Demonstrate scrolling from Pinned into Today, then into an older section. Check a long search result, clear it, open and return to a note, rotate once and verify heading announcements and row visibility. Keep the current single Results presentation during search. If a floating heading duplicates the count or consumes too much space, omit that extra heading in the search state. Report the observed trade-off before broadening scope.

This assignment needs a non-overlapping coding owner and batch approval. It does not authorize a new session, a new dependency, pin writes or Home implementation.
