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

## Capture, search and placement

Cross-platform proposals · 20 December 2026 · Model: GPT-6. The [library contract](specs/LIBRARY_UI.md) and D-010, D-032 and D-054 remain in force. These choices need owner review before implementation. See also [returning to work on another device](DESIGN_DIRECTION.md#experience-across-devices).

### Where does a new note go?

**Recommendation for the first release.** Keep one prominent **New note** action. It creates a fresh loose note, even when another note is open. Loose Notes means the note has no folder. An unplaced note has no position on a canvas. A filed note can be unplaced, and a loose note can be on the desk.

The [shared creation contract](specs/CORE_API.md) creates only at the library root. [Mac New Note](../apps/macos/Sources/Notes/NotesModel.swift) returns to All Notes, clears the search and requests title focus. While viewing Work, explain the destination in the action’s accessible description and make Loose Notes visible as the destination after creation. Do not offer **New note in Work** until the app can honor it. Creating at the root and then attempting a move would leave a misplaced note if the second step failed.

| Alternative | Benefit | Why choose differently here? |
|---|---|---|
| [OneNote Quick Notes](https://support.microsoft.com/en-au/onenote/onenote-help-and-learning/create-quick-notes) saves captures for later organization. | Write immediately and find the idea later. | Borrow the behavior using Loose Notes. A separate inbox would give people two places to check. |
| [Obsidian](https://obsidian.md/help/settings) can use the active file’s folder. | Convenient for several notes about one project. | A search result or a still-open note can belong to another binder. A future explicit destination is safer than inferring one from focus. |
| [Apple Quick Note](https://support.apple.com/guide/notes/create-a-quick-note-apdf028f7034/mac) can resume the previous quick note. | Useful for collecting several thoughts together. | A person invoking **New note** expects a clean page. Resume a draft only when returning to the interrupted task. |

| Starting point | Recommended outcome |
|---|---|
| Global quick action, All Notes, Home or a library-wide search | Create a loose note available in All Notes. On Home offer **Place on desk** after creation. Skipping placement leaves the arrangement untouched. |
| Future explicit **New note in Work** | Keep Work selected. If two destinations share the name, show the shortest distinguishing path and expose the full path to assistive technology. If the destination disappears, retain the draft and ask before saving elsewhere. |
| A search with no results | Keep search text out of the new note. Clear the search after successful creation per the current contract. Preserve it on failure. |
| A deliberate spatial action such as **New sticky here** | The action itself requests placement. Recommend creating one searchable note and placing it at the chosen spot. If placement fails after saving, offer **Show in list** so another attempt does not create a second note. |

**First keystroke needs a decision.** D-053 starts in the title on Mac. [Android A2](ANDROID_A2.md) requests body focus. Keep both directions for now. For a future quick action outside the editor, prefer body focus without a naming dialog. [Bear](https://blog.bear.app/2023/07/get-started-with-bear/) treats the first line as the title. Commonplace already has a separate title, and renaming changes the filename. Automatically renaming from the first line could expose private text in a path. Use the existing list preview to recognize a quick note. Keep its body and filename independent.

**Compare before standardizing.** On phone and desktop, capture “buy charger”, then create “Trip” with a two-line packing list. Can the person type immediately, tell where each note went and retrieve it without renaming? Check the first line appears once in the editor and survives reopening. If one starting position works for both tasks, prefer it over another permanent button or preference.

**When capture is interrupted**

| Last confirmed outcome | What the person can do next |
|---|---|
| Previous draft cannot be saved | Stay with the draft and its error. Preserve the original search. Do not begin creation. |
| Creation failed before a note exists | Keep the original location and query. Offer Retry. |
| A note was created but opening or placement failed | Identify the saved note and offer **Open note** or **Show in list**. Retry only the failed step. If creation is uncertain, check the library before offering another creation. |
| The person returns to an untouched blank note | Reopen that same note. A blank body alone cannot justify deleting a titled note or discarding a draft. |

### How far does search reach?

[OneNote](https://support.microsoft.com/en-us/onenote/onenote-help-and-learning/search-notes-in-onenote) lets people narrow a broad search. [Apple Notes](https://support.apple.com/en-mide/guide/notes/not18ab658ed/mac) exposes account scope in its search controls. Keep **Search Notes** library-wide by default. When scoped search is available, show **In Work** beside the query and offer **All Notes** without retyping. A narrower search reduces noise but can hide the result someone remembers. Never silently broaden an empty result.

**Example for a future scoped search.** Start in Work and explicitly limit “charger” to Work. Include its descendants, exclude the similarly named Work Archive, and show the full scope to assistive technology. If only Family contains it, show “No matches in Work” and **Search All Notes**. Opening Family/Trip and returning keeps the broader results. End the search to return to Work at its previous position. Starting a new note instead follows the creation rules above. **Find in Note** searches only the open document. Keep Recently Deleted separate.

### Is a sticky a note or a separate object?

[Obsidian Canvas](https://obsidian.md/help/plugins/canvas) supports both file cards and text cards. Its text cards need conversion to participate in backlinks. For Commonplace, recommend one searchable Markdown note with a sticky presentation for standalone desk stickies. This keeps capture available to people who use only List. The trade-off is more short entries in All Notes. Keep annotations attached to a passage open for separate research on anchors and export.

| Action | What the person should see |
|---|---|
| **Place existing note** | Another view of the same note. An edit is visible from every placement. Search returns one result per note. |
| **Remove from desk** | Only this placement disappears. The note remains in its folder, in search and in other placements. Offer Undo for the placement. |
| **Duplicate note** | An explicitly independent note. Editing the copy leaves the original unchanged. |
| **Delete note** | A distinct library action. Explain the wider effect when other placements exist. Use the existing recovery rules. Restoring placement locations is a separate unanswered question. |

**Keep placement actions separate.** [Milanote](https://help.milanote.com/en/articles/5147264-synced-notes) can connect duplicates. For Commonplace reserve **Duplicate** for an independent copy. Keep Delete note out of the placement menu. Follow the [Android Home experiment](ANDROID_HOME.md#follow-up--where-else-is-this-note) for zero, one and multiple locations. If identity is ambiguous after a rename or conflict, never link by title.

**Smallest useful comparison.** Use one synthetic library on one device with an unplaced idea and two notes titled Trip. Place the idea on Home and in a second allowed view, edit once, remove one placement and find the same note through the remaining location. Ask what will remain before removal. Repeat using keyboard or screen reader actions without dragging. This isolates comprehension from sync. Test transfer separately when supported. Layout synchronization and storage remain undecided.

## Navigation and retrieval

Cross-platform design review · Model: GPT-6. Proposals for discussion alongside D-010, D-032, D-054 and D-081. Follow the [current library controls](specs/LIBRARY_UI.md) where the proposed experience goes further. The examples below use invented notes.

### What belongs in the sidebar?

**Keep the everyday route short.** Start with All Notes, Loose Notes, Recently Deleted and the person’s binders. Keep search in reach. Add Home when the desk is usable. Someone with three loose notes should be able to write without first learning a hierarchy. Hide unused groups, while keeping a binder the person deliberately created reachable even while empty.

| If I want to… | Use | What stays the same |
|---|---|---|
| See everything I have written | **All Notes** | Each current note appears once, even with several placements. |
| Sort out notes I haven’t filed | **Loose Notes** | Placing a note on Home leaves its filing alone. |
| Browse one subject | **Binder**, such as Work | A note can sit directly in Work or in a nested binder. |
| Keep something handy | **Pin** at the top of the normal list | The note stays in its original location. Avoid a second Favorites feature for the same purpose. |
| Connect ideas across subjects | A **tag** for a topic, a **link** for a specific connection | Neither action files a note. Tags and internal links are future choices. |
| Get back to something I just read | **Recent** in the command palette | Reading leaves the edited date alone. Preserve the current Mac fallback to newest notes on launch. |

[Apple Notes](https://support.apple.com/guide/notes/sort-and-pin-notes-apdb54e469b6/mac) keeps pinned work close. [OneNote](https://support.microsoft.com/en-us/onenote/onenote-help-and-learning/navigate-your-notes-with-onenote) offers a way back to recently viewed pages even with navigation hidden. Those solve different needs. Consider a dedicated Recents destination only if people repeatedly miss the palette route.

**Names worth settling.** Recommend **note** everywhere for the thing a person writes, including commands on a notebook page. Use **binder** consistently for existing filing locations, including nested ones. Use **folder** when choosing storage in the operating system. Reserve **notebook** for the planned experience of arranging pages together. Avoid renaming every nested binder a notebook by depth. That would make an ordinary directory change meaning when moved. Keep the [planned bookshelf and notebook views](DESIGN_DESKTOP.md) and existing disk organization intact. How a notebook is created or associated with a binder is still open.

### Find the right Trip

Imagine searching for “charger” before leaving for the airport. Two notes share a title. The path is more useful than a second line of generic preview.

```text
Search Notes     charger                    All Notes

Trip                                    Work › Berlin
Bring the USB-C charger for the projector.

Trip                                  Family › Berlin
Pack a spare charger for the camera.
```

Use the shortest path that distinguishes the results. On a phone, move the path below the title before cutting it off. At large text sizes allow wrapping and give the path priority over the preview. Read the full path with the title for assistive technology. The sample shows the desired excerpt when available. The current preview is the first eligible line. Never imply it contains the match when the term occurs elsewhere. A match excerpt is a future improvement.

Keep the three entry points distinct. **Search Notes** builds a list to browse. **Find in Note** moves through the open text. **Find notes and commands** jumps directly to a known note or action. Preserve the library query while the palette is open. A quick jump should leave a way back to the filtered list. Do not add a fourth search field for links.

### Back follows the visit, location follows the filing

1. Search for “charger”, scroll to **Work › Berlin › Trip** and open it. Keep that result and the nearby rows in place.
2. Follow a link from the second paragraph to **Packing list**, filed in Personal. Open in the same reading area by default. Keep its location visible on demand through note details or a compact path.
3. **Back** returns to the link in Trip. Returning to the list restores the charger query and row. **Show in binder** from Packing list goes to Personal instead. A location label answers “Where is this filed?” even when the visit began elsewhere.
4. If an edit removes Trip from the results, preserve the search and show a surviving neighbor. If a link target is unavailable, keep the reader at the source and offer search. Never guess between two notes with the same title.

**Keep history short.** Record deliberate jumps such as following a link or opening a palette result. Scanning rows with arrow keys, changing the window width, scrolling, typing a query and opening a menu should not each consume a Back step. On desktop offer Forward after returning from a jump. Keep each window’s trail local. This is a session behavior proposal, without a persistent reading log.

| Situation | Phone | Desktop or wide tablet |
|---|---|---|
| List and note | Open the note full width. After closing temporary controls and the keyboard, Back returns through the visit. | Keep results beside the note when room permits. Returning to the list restores focus to the row. Mac Escape dismisses temporary UI or collapses a selection. Keep ⌘Return for returning to the row. |
| Resize while reading | Preserve the active note and return destination. | Reveal the original list as space returns. Resizing creates no new visit. |
| Compare two notes | Offer a simple return to the previous note before considering tabs. | Propose **Open Beside** as an explicit secondary action. Keep Trip visible while checking Packing list. Closing the second pane returns focus to Trip. |

[Android’s list-detail guidance](https://developer.android.com/develop/adaptive-apps/guides/list-detail) explains why a phone and a wide layout can need different return behavior. [Windows navigation history](https://learn.microsoft.com/en-us/windows/apps/design/basics/navigation-history-and-backwards-navigation) provides a familiar Back model. [Obsidian tabs](https://obsidian.md/help/tabs) demonstrate explicit splits and separate windows. Start with one comparison action before introducing a permanent tab strip. Opening a second editable copy of the same note needs separate safety review.

### Discover connections without interrupting writing

[Bear](https://bear.app/faq/how-to-use-the-info-panel-table-of-contents-and-backlinks-in-bear/) groups backlinks with note information. [Obsidian](https://obsidian.md/help/plugins/backlinks) shows surrounding text to explain a connection. For Commonplace, try **Linked from** in note details with a count, source title, distinguishing path and a short excerpt. Start with explicit links only. Selecting a source should return to the referring passage. Avoid automatic suggestions while typing.

**Check with a reader.** Ask someone to find the work charger, follow Packing list, return to the paragraph, then show where Packing list is filed. Ask them to compare the two notes and return to their original search. Repeat once with a keyboard or screen reader. Watch whether they reopen search, lose the passage or mistake a pin for a move. These are proposed checks. No walkthrough was run.

## Home across devices

Model: GPT-6 · Proposal under D-032. The [desktop study](DESKTOP_DESIGN_RESEARCH.md#a-personal-desk-with-a-library-behind-it) defines the desk, bookshelf and notebook. The [phone study](ANDROID_HOME.md#five-interactions-worth-testing) covers touch, jump destinations and readable zoom. The [inspiration collection](DESIGN_DIRECTION.md#home-and-canvas) holds the visual references. These shared choices remain open for owner review.

**One desk per library, with a local view on each device.** Imagine leaving a yellow reminder beside the blue Architecture binder. On the computer the whole desk fits. On the phone, jump to Architecture and the reminder is still beside it. Independent desks would mean arranging everything twice. Automatic reflow would break that visual memory. Keep List available for a compact reading order.

- **Empty desk.** If the library already contains notes, say “Your notes are in All Notes” and offer **Place from library** alongside the existing New Note action. Preview a position before confirming. Use the [capture rules](#where-does-a-new-note-go) for new items.
- **Growing desk.** Expand as needed. Jump to a named group, binder or individual placement, including a covered item. Reveal it temporarily. Only **Bring to front** changes the stacking order. Try one named group before adding editable groups or more desks.
- **Reading and arranging.** Compare direct opening with selection first on the same crowded desk. A pan never moves a card. Preview a move until release or confirmation. Cancellation restores the original position. One Undo reverses one move without touching text or filing. Moving across a boundary never changes group membership. See [placement versus duplication](#is-a-sticky-a-note-or-a-separate-object).
- **What travels.** Eventually consider sharing deliberate placements, layers and groups. Keep zoom, visible region, selection, panels and history local. [Whole-library sync](DECISIONS.md#d-014-addendum--whole-library-sync-owner-decision) covers Markdown notes only. Before approving layout sync, decide how to preserve separate offline moves, surface competing moves of the same card and recover a missing reference without guessing by title. Removing a placement must never erase a note edited elsewhere.

### One JSON file per board

Model: GPT-6 · [D-032 addendum](DECISIONS.md#d-032-addendum--home-and-moodboard-formats) approves C for Home and A for moodboards. The examples and sync behavior below are proposals. [JSON Canvas](https://jsoncanvas.org/) already stores JSON in files ending in `.canvas`. The choice is how much another app can understand and safely edit.

| Option | What travels with the board | Trade-off for Commonplace and PSC |
|---|---|---|
| Standard JSON Canvas 1.0 | Cards, file paths, web links, positions, sizes, stacking order, visual groups and connections. [Obsidian](https://obsidian.md/help/plugins/canvas) uses this format. | Best starting point for exchanging moodboards. A card ID identifies a placement. The standard has no dedicated fields for the target note’s permanent identity, live binders or stack behavior. PSC would need to allow `.canvas`. |
| Commonplace’s own `.json` | Complete control over Home, stacks and recovery. A published format would be readable, but other apps would need an importer to understand it. | Useful if essential features cannot be represented safely in the open format. A broad `.json` filter could also upload unrelated settings. Standard export and import would need separate upkeep. |
| JSON Canvas with optional Commonplace details | A standard board plus a small, separately named set of extra fields for features the standard lacks. | Best fit for Home if the underlying board remains useful without the extras. Other editors may discard them on save. Same PSC extension change as standard boards. |

**Home · C approved.** Keep one board for the library. A stack should still look like a labeled group of recognizable cards when opened elsewhere. Keep ordinary positions, order and paths in the [standard fields](https://jsoncanvas.org/spec/1.0/). Reserve extras for behavior such as opening a binder, stack membership and a stable note reference when available. Never maintain two competing copies of the layout. [Advanced Canvas](https://github.com/Developer-Mike/obsidian-advanced-canvas) illustrates extension in practice. The standard gives no guarantee that another editor will preserve these details.

**Moodboards · A approved.** Use standard JSON Canvas for every moodboard. Save one file per named page. For example, Trip can sit on Home and a travel moodboard at different sizes. Editing Trip updates the one Markdown note. Moving its card on Home leaves the moodboard unchanged. Keep imported text cards intact until the person explicitly converts one to a note.

**Taking a board elsewhere.** Offer a standard copy with a preview of what will change, such as a live stack becoming a visual group. Preserve the original. A board alone carries references. For a self-contained copy, show exactly which notes and images would be included, warn about missing files and let the person review private material before copying. Rewrite paths only in the copy. Test in a different library with the original unavailable. Visual export remains a [separate goal](DESKTOP_DESIGN_RESEARCH.md).

#### What PSC would carry

The pinned [PSC Commonplace study](https://github.com/INFORMATION89/Personal-Systems-Coordinator/blob/1107ca2fa17bf3e9d57a6f9c6a2564a5dd33ff2c/docs/INTEGRATION_COMMONPLACE.md) proposes one JSON file per board in a Commonplace area outside the note folders, with local zoom and viewport. Follow that separation and expose moodboards as pages in the app. Use a distinct ID for each placement so one note can appear twice. Keep the standard file path usable. When a rename or conflict makes the target uncertain, preserve its space and offer **Locate Original**. Some [notes lack stable IDs](specs/CORE_API.md#what-counts-as-a-note). Never guess by title or rewrite a note simply to place it.

The [current contract](specs/SYNC_CONTRACT.md#2-folders-and-scope) and Windows and Android settings allow only Markdown. [PSC configuration](https://github.com/INFORMATION89/Personal-Systems-Coordinator/blob/1107ca2fa17bf3e9d57a6f9c6a2564a5dd33ff2c/spec/CONFIG.md) permits an extension list. Adding `.canvas` alone could include unrelated boards. Verify how to limit sync to intended boards inside the managed library, including recovery copies. Explain the expanded scope before the first upload. Keep zoom, selection and window state local. Images need separate approval for transfer. Show missing images in place instead of implying a complete moodboard arrived.

**Offline changes.** One board per file isolates unrelated boards. Moving different cards on the same board can still produce a file conflict. Treat per-card reconciliation in PSC’s study as a future goal. Start by preserving both layouts under the [conflict rules](specs/SYNC_CONTRACT.md#5-conflicts). Show previews labeled by device with an accessible list of changes. Keep one active Home and offer to save the other arrangement as a recoverable copy or decide later. Choosing a layout must never replace a note.

**Before implementation.** Check an ordinary moodboard in another editor, then save and reopen an extended Home there. Record lost details, preserve unfamiliar fields in Commonplace and protect unsupported originals from destructive saves. Compare two offline moves, a moved note with an old path now occupied, an interrupted sync and an older device that understands only Markdown. Confirm unrelated JSON and boards stay local. If another editor can silently destroy essential Home behavior, report the risk for owner review before reconsidering the format. See [attachment availability](WRITING_EXPERIENCE_RESEARCH.md#rich-content-and-attachments) for boards with images.

### When notes arrive before the desk

Model: GPT-6 · Proposal for a future Home with local arrangements. The shared desk above is a longer-term goal. [PSC covers Markdown notes](DECISIONS.md#d-014-addendum--whole-library-sync-owner-decision). A successful sync tells us nothing about where someone placed a card on another device.

Imagine arranging Trip beside a packing list on a laptop, then connecting a phone. Start the new device in **All Notes** so the person can find Trip immediately after it arrives. Respect a returning device’s chosen start screen. Never switch screens when sync finishes.

| Situation | What the person sees |
|---|---|
| Connecting a library with local-only desks | Alongside the existing sync summary, say “Use manual sync to update your Markdown notes. Each device keeps its own desk.” Keep the existing whole-library choice. |
| First sync unfinished or failed | Show the actual sync status in the library and keep local notes available. Avoid declaring the library empty or suggesting another setup. |
| Notes available, Home empty | “Your notes are in All Notes. This desk stays on this device.” Offer **View All Notes** and **Place from Library**. Keep New Note available. |
| Trip already placed here | After a successful sync, reflect edits in the same card. Preserve its position and the current view. Other incoming notes remain in All Notes until placed. |
| Trip has no local placement | Say “Trip isn’t on this device’s desk.” Keep **Open Note** available. Only offer placement once the local arrangement is known to be empty for this note. |

Distinguish an unavailable arrangement from an empty one. If the desk cannot load, offer **Try Again** and **View All Notes**. Avoid creating a replacement desk. Keep the explanation in setup and empty states so it stays out of the writing area.

[Obsidian Sync](https://obsidian.md/help/sync/settings) separates sync status from device choices. [Firefox Sync](https://support.mozilla.org/en-US/kb/how-do-i-choose-what-information-sync-firefox) names the kinds of information that travel. Borrow the explicit scope wording. Adding switches for individual notes would conflict with the whole-library decision.

**Check with the existing Trip scenario.** Show the laptop and a second device with the same notes and an empty desk. Ask “Where would you look for Trip?” and “What will happen on the laptop if you place it here?” Record whether people find the original without creating a duplicate or retrying sync. Repeat with a desk that failed to load. These are comprehension checks using invented states. They cannot verify sync.

### How to build and compare Home

Compare native screens with the same invented desk. Keep the existing editor and List. [Desktop controls](DESKTOP_DESIGN_RESEARCH.md#desktop-canvas-controls) and [Android controls](ANDROID_HOME.md#native-android-feasibility-and-boundaries) follow each platform’s input and accessibility conventions. D-003 confines the web view to the editor. No new engine, shared module, data format or API is approved.

| Owner of the information | What belongs there |
|---|---|
| Library | Note identity, text and filing. [Some imported or copied notes have temporary identities](specs/CORE_API.md#what-counts-as-a-note). Moving a card must never rewrite a note to obtain a permanent ID. |
| Arrangement | A placement references one object and has its own position, size, layer and optional group. Two placements can reference one note. [JSON Canvas](https://jsoncanvas.org/spec/1.0/) is a comparison for geometry and stacking. File paths alone cannot resolve moves. |
| Window | Map desk positions to screen positions and reverse that mapping for input. Zoom around the gesture point. Changing window size never writes placement positions. |

**One experiment, after approval.** Reuse the [existing phone scenario](ANDROID_HOME.md#smallest-useful-experiment-after-approval) across screen sizes. Compare pointer and touch on Mac and Android, then verify Windows on Windows hardware. Use an in-memory layout and synthetic notes. Add the [desktop checks](DESKTOP_DESIGN_RESEARCH.md#next-design-review) where relevant. Include a covered note, a distant outlier and a move without dragging. Count wrong opens, unintended moves and lost positions. Identical starting arrangements do not demonstrate sync.

For the [existing performance question](RESEARCH.md), start small and then test hundreds and thousands of lightweight cards. Measure input delays and memory before adding complexity. If needed, render visible items plus a margin while retaining focus, dragged objects and searchable offscreen destinations. [tldraw’s performance notes](https://tldraw.dev/sdk-features/performance) illustrate this trade-off.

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

The original comparison used Android `3a2eae0` and Mac `49063bb`. It led to the separate [L1 assignment](ANDROID_LIST_L1.md). See the [L1 results](testing/ANDROID_LIST_L1.md) for sticky headings and [Android handoff](HANDOFF.md) for later pin actions. The original A1 gaps are historical.

Keep list search, grouping, previews, duplicate-title disambiguation and return position independent of Home. Preserve desktop keyboard focus and per-window pane choices. Keep layout experiments isolated until approved. Changes to pin writes, deletion and recovery require independent review.
