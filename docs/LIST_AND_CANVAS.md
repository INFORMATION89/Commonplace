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

## What the list needs before the canvas

Model: GPT-6.2 Sol · Proposed delivery sequence and current Mac source review. A person should be able to organize and retrieve their entire library through List, including once Home offers a spatial view.

| What someone wants to do | Where the Mac evaluation app stands | What the list still needs |
|---|---|---|
| Capture an idea and find it later | All Notes and Loose Notes are present. Loose Notes shows notes at the library root. | Verify quick capture and finding the note again after filing. Give people a deliberate way to move a loose note into a container and back. |
| Open a binder and find a book | The sidebar builds a nested binder tree from folders containing notes. Selecting one scopes the list. | Settle how books differ from nested binders. Then cover creating, naming, opening, moving and keeping empty containers visible. The last-note deletion case is tracked separately in MR3. |
| Make and find a sticky | A distinct sticky is still a design proposal. Pinned notes already provide quick access to ordinary notes. | Try a distinct **New Sticky** action and a recognizable row in List. Make it searchable and editable in the same library, with the same identity if it is later placed on Home. Page annotations can be designed separately. |

**Recommended walkthrough.** Capture “Packing list” in Loose Notes. Open Travel, create a Japan book, and file the note there. Add a sticky, find both through All Notes, and return to the book. Move the note again and confirm it appears once in search at its new location. Complete the same path using keyboard or touch. Later, opening an item from the canvas should lead to the same content.

**Approved direction.** Travel › Japan expresses the book-inside-a-binder experience. [D-010’s addendum](DECISIONS.md#d-010-addendum--explicit-binders-and-books) approves explicit roles while preserving existing paths and navigation. The current Mac sidebar still labels folders as binders. Keep the first organization batch independent of canvas positions, layers and board sync. Mobile and Windows parity need their own checks.

### How binders and books fit existing libraries

Model: GPT-6.2 Sol · The owner [approved explicit roles backed by ordinary folders](DECISIONS.md#d-010-addendum--explicit-binders-and-books). The [desktop research](DESKTOP_DESIGN_RESEARCH.md) compares the alternatives. The [approved placement map](#where-the-list-controls-go) gives books a visible home. The scenarios below guide further design.

| Approach | What happens when someone opens an existing library |
|---|---|
| **Use folder depth.** | A top-level folder could look like a binder, with its children shown as books. It would work immediately, but moving the same folder could change how Commonplace treats it. D-010 already calls top-level folders books. |
| **Give binders and books explicit roles backed by folders. Approved.** | Existing notes and folders stay where they are. Someone can create a Travel binder and a Japan book inside it, then explicitly file into either. Existing folders keep their working navigation until the owner chooses a role. |
| **Create virtual binders and books.** | A book could appear under several binders while its files stay elsewhere. That is useful for cross-cutting collections, but the location line would need to distinguish where a note is filed from where it is referenced. It would also depend on a new membership and sync design. |

**Proposed first experience.** A binder groups books and can hold notes directly, so existing libraries with notes beside subfolders remain usable. A book opens to its notes and can retain existing sections. A note has one filing location, including Loose Notes at the root. All Notes includes it once. Keep the same book identity when it moves to another binder. Tags, links and later canvas placements can provide additional ways to reach the same note. OneNote distinguishes notebooks, sections and pages in navigation. Obsidian demonstrates how ordinary files and folders can remain browsable and movable. [OneNote organization](https://support.microsoft.com/en-us/onenote/organize-your-notes) · [Obsidian File Explorer](https://obsidian.md/help/plugins/file-explorer).

**Keep existing locations usable.** Open a library that already has `Travel/Japan/Packing list.md` and `Travel/Bookings.md`. Both should still open from their current paths, and Bookings should remain directly under Travel. If the person chooses to make Travel a binder and Japan a book, preview the resulting labels and retain the paths. The design still needs an approved way to remember explicit roles. Empty books and binders stay visible after their last note moves. Behavior on a second device is open, since the current PSC contract does not carry empty containers or their roles as a product feature.

**Start with moving a note.** Put **Move To…** on its menu. Show the current location, the full destination path and **Loose Notes**. After success, keep the note open and show where it went. If the destination already has a note with that name, ask for a new name or let the person cancel. Preserve both files. Test identity, relative attachment links, failed moves and the existing first-sync restrictions before offering moves on connected libraries. Moving a populated book or binder is a later slice. It has more consequences for deep paths, backlinks and sync.

**Verify with two examples.** Open the existing Travel tree, then create a new Work binder and an empty Research book. Move one note from Loose Notes into Research and back. Ask where the file lives, whether the book is still there, and whether All Notes still shows one result. Repeat with duplicate book names and an occupied destination. Storage, compatibility and move safeguards still need review.

### What happens when you move one note

Model: GPT-6.2 Sol · Proposed behavior for the approved first filing workflow. The [current core contract](specs/CORE_API.md) covers renaming without replacement. Moving between folders also changes the starting point of relative links.

| Moment | Recommended experience |
|---|---|
| **Choose a destination** | Open **Move To…** from the note menu or row menu. Show the note name, its current location and explicit destinations such as **Travel › Japan** and **Loose Notes**. Disable the current location. Two books named Japan must show their parent binders. |
| **The name is taken** | Say “Japan already contains a note named Packing list.” Offer **Choose Another Name…** or **Cancel**. Keep both notes even when their names differ only in case. Recheck the destination at the point of the move. |
| **The note is open and edited** | Save it through the usual path. If saving fails or produces a conflict, leave the draft and its recovery choices visible and pause the move. |
| **The move succeeds** | Say “Moved to Travel › Japan.” Keep the note open and update its location. In All Notes, keep the row selected when still visible. When the move takes it out of scope, stay in the original list and offer **Show in Japan**. |
| **Undo** | Offer Undo when the move can be reversed safely. If the old location is occupied or a concurrent change needs review, keep the note at its current location and explain why Undo could not finish. |

**Keep attachments and links usable.** Move the same note with its ID, history and pin. Keep shared attachments in place. Preserve the targets of supported relative links from the moving note, with the smallest necessary path edits, and preserve unrelated Markdown exactly. Links from other notes to the moved file are a separate case. Before offering the workflow, test whether supported incoming references can be preserved. If the app detects an affected link it cannot safely update, keep the note where it is and explain the specific link problem. External links into the library may need a separate explanation. [Obsidian internal links](https://obsidian.md/help/links) is a reference for making link updates visible.

**Check what the second device sees.** A completed local move changes filing on this device. The [PSC contract](specs/SYNC_CONTRACT.md#5-conflicts) treats a rename as removal plus addition and can preserve an offline edit at the previous path. Test a move through that route before offering it in connected libraries. Keep the [first-sync hold](specs/SYNC_CONTRACT.md#4-deletion-and-restore). If the old location reappears with another edit, show both versions and their paths for review. A shared note ID alone cannot choose which text to keep.

**First walkthrough.** Move a synthetic loose note with a photo and a link from another note into Japan. Check the search result, attachments, incoming link and Undo. Repeat with the destination taken, unsaved text or an offline edit on a second device. Capture what failed and what stayed recoverable. Storage, core changes and the connected-library move contract still need separate approval.

## Capture, search and placement

Cross-platform proposals · 20 December 2026 · Model: GPT-6. The [library contract](specs/LIBRARY_UI.md) and D-010, D-032 and D-054 remain in force. These choices need owner review before implementation. See also [returning to work on another device](DESIGN_DIRECTION.md#experience-across-devices).

### Where does a new note go?

**Recommendation for the first release.** Keep one prominent **New note** action. It creates a fresh loose note, even when another note is open. Loose Notes means the note has no folder. An unplaced note has no position on a canvas. A filed note can be unplaced, and a loose note can be on the desk.

The [shared creation contract](specs/CORE_API.md) creates only at the library root. [Mac New Note](../apps/macos/Sources/Notes/NotesModel.swift) keeps the current place and search, says “Created in …” while searching, and requests title focus. While viewing Work, explain the destination in the action’s accessible description and make Loose Notes visible as the destination after creation. Do not offer **New note in Work** until the app can honor it. Creating at the root and then attempting a move would leave a misplaced note if the second step failed.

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

[OneNote](https://support.microsoft.com/en-us/onenote/onenote-help-and-learning/search-notes-in-onenote) lets people narrow a broad search. [Apple Notes](https://support.apple.com/en-mide/guide/notes/not18ab658ed/mac) exposes account scope in its search controls. All Notes searches the library. On Mac, starting in a book searches that book first. Show **In Japan** beside the query and offer **All Notes** without retyping. Never silently broaden an empty result.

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

### Sticky notes in List

Model: GPT-6.3 Astra · [Owner-approved List design](DECISIONS.md#d-032-addendum--standalone-stickies-in-list) for L19. Scope covers standalone stickies. Page annotations, spatial placement and canvas controls are separate.

**Capture a thought first.** Imagine typing “Ask Emi about the rail pass” while planning a trip. New Sticky puts the cursor in the body immediately. The first meaningful line identifies it in List. Give it an explicit title only if useful. When the thought grows into an itinerary, switch to an ordinary note in place.

| Where to show stickies | Benefit | Cost |
|---|---|---|
| Separate sidebar destination | Easy to discover | Adds another place to check and can obscure the current book |
| Colored strip above the notes | Visible at first glance | Takes space from Pinned and pushes down search results, especially in narrow windows |
| **Mixed rows with a Stickies filter** | One chronological list, with a way to isolate short captures inside any book | Needs an obvious type cue and a visible way to clear the filter |

Use mixed rows. Pinning remains the way to keep a thought at the top. Filtering by type answers “Which were my quick captures?” even when they have moved. A sticky can contain a checkbox. Tasks reveals that checkbox in the same note.

**Evidence.** [Apple Stickies](https://support.apple.com/en-ca/guide/stickies/stk34871/mac) uses the first line for collapsed notes and allows changing color. [Google Keep](https://support.google.com/keep/answer/6191044?hl=en) separates color and pinning. [Microsoft Sticky Notes](https://support.microsoft.com/en-us/windows/apps/stickynotes/see-your-sticky-notes-on-other-devices-and-the-web) filters the list as people search. Commonplace can keep these interactions inside its existing library, including binder and book scopes.

**Visual treatment.** Use a subtle Wada row tint and a small filled paper symbol with a folded corner and a legible edge in the title line. Keep the location line aligned with other paths. The book glyph carries its own tint there. Keep selection, focus, search highlights and drop feedback native. In the editor show the same sticky symbol beside the color control in Note Info. Preserve the chosen writing palette. Let the symbol carry identity whenever selection or contrast requires suppressing the tint.

**Open sticky · Option B approved · Model: GPT-6.** Tint the writing surface lightly and give the folded-paper symbol the stronger ink. Keep normal formatting, optional title and immediate body focus. Adjust the tint in dark mode and suppress it if needed for contrast. Use the same effective hue in the list and editor. Converting to a note removes the paper treatment and preserves the writing palette.

**Proposed color behavior.** Begin with the inherited writing scheme, using Pale Lemon Yellow as the paper fallback. A fixed scheme at a wider scope continues to govern notes that inherit it. When the effective scheme is Automatic, use the note’s stable automatic color once available under D-043. Avoid recoloring on each keystroke. A manual Sticky Color overrides the paper only. Offer Use Inherited to resume following the scheme. The book’s navigation symbol remains independent.

**Wada shortlist.** Use Pale Lemon Yellow as the fallback. Offer five alternatives and a checkmark on the current choice. Use the [bundled color names](../editor/assets/palettes/wada.json) and a suitable edge for contrast. The values below document the preview. Keep the bundled collection as the source.

| Paper | Reference | Paper | Reference |
|---|---|---|---|
| Pale Lemon Yellow | `#ffefae` | Hermosa Pink | `#f9c1ce` |
| Glaucous Green | `#b4cdc2` | Pale King's Blue | `#a7d4e4` |
| Grayish Lavender - A | `#b5b1d8` | Apricot Orange | `#f68c50` |

#### Sticky acceptance tasks

The Mac baseline at `03f41b4` creates an untitled root note, switches to All Notes, clears search and focuses the title. The current row uses the stored title and excerpt. The tasks below describe the proposed changes. L19 is the end-to-end check for this work.

- [ ] **S1 · Create.** Keep the primary New Note click. Offer New Sticky from its adjacent creation menu, File and command palette. On compact layouts use the existing creation menu. Check keyboard and accessible names. One action opens one fresh draft without a mandatory title or color picker.
- [ ] **S2 · Choose the destination.** Global capture lands in Loose Notes. In a book or binder offer New Sticky Here only when direct creation there is supported. Until then name Loose Notes in the action. From a filtered list keep a route back to the original results. Test a failed save before switching.
- [ ] **S3 · Recognize an untitled sticky.** Focus the body. Show the first nonblank readable line as the list label, then the next distinct line if present. Skip Markdown markers and blank lines. An empty draft says New Sticky. Test a checklist, URL, emoji, image-only note and a long first line. Deriving a display label never renames the file. An explicit title wins.
- [ ] **S4 · Render the row.** Show the folded-corner symbol, label, optional preview and scope-aware location. Avoid duplicate lines and “No additional text.” Retain the type cue and distinguishing path in Compact. Check a sticky and a regular note with identical words in the same book.
- [ ] **S5 · Change color.** Put Sticky Color in the row menu and Note Info. Offer the same named Wada choices, visible selection and keyboard navigation. Escape cancels a preview. Verify changing color leaves the book, writing palette, note text and Last Edited order intact.
- [ ] **S5a · Paper tint.** Open two stickies and a normal note under one scheme. Check a wider palette change reaches inheriting notes. Set one sticky’s paper manually, switch the wider scheme to Automatic, then reset that sticky. Verify stable hues after reopening, readable selections and no change to the normal note’s paper from a sticky-only action.
- [ ] **S6 · Filter.** Add View Options → Show → All Items, Notes Only, Stickies Only. Show an active filter beside search with a clear action. Apply it inside the current place before grouping and counting. Clearing it keeps the query, scope and sort. An empty result offers Clear Filter.
- [ ] **S7 · Find by color.** In Stickies Only, test an optional named color filter with Any Color as the default. Combine with a word search. Show why a result disappeared after recoloring and offer to clear the color filter. Compare with type filtering alone before retaining the extra control.
- [ ] **S8 · Pin and file.** Pin, unpin, drag, Move To and Undo use existing note actions. Show a pinned sticky once. Try a yellow sticky in a yellow book, move it to a blue book, then unfile it. Only the location cue changes. On failure retain the original note, color and selection.
- [ ] **S9 · Switch presentation.** Offer Make Sticky and Convert to Note in the item menu. Keep the same identity, title, Markdown, links, attachments, checkboxes, pin and reading position. Show where it went if the filter hides it. Undo restores the original presentation and tint. Never silently turn a long sticky into a regular note.
- [ ] **S10 · Work from Tasks.** Add a checkbox with a deadline and reminder. Find one task and one source note. Open the exact line, complete it and return to Tasks. Converting the sticky must preserve the alert and avoid duplicate scheduling.
- [ ] **S11 · Restore and transfer.** Decide where type and Wada reference live before writes. Prefer existing stable note identity where available. Test rename, two equal titles, an older library, unavailable metadata, restart, deletion, restore and conflict. Preserve readable content on clients without sticky support. PSC transfer of type and tint needs an agreed contract. Independently review persistence and recovery.
- [ ] **S12 · Verify in use.** Test a mixed library with 30 notes, six stickies and two same-named books. Capture without naming, find yesterday’s sticky by text and by color, convert it and find it after relaunch. Verify the tint yields to native selection and the symbol stays recognizable. Check light, dark, increased contrast, large text, keyboard, VoiceOver and a narrow list. Read type, label and location aloud without relying on color.

### Quick Sticky on Mac

Model: GPT-6.3 Astra · [Owner-approved design](DECISIONS.md#d-032-addendum--quick-sticky-on-mac) for capture from another app while Commonplace is running. S1–S12 cover ordinary in-app creation.

[Apple Quick Note](https://support.apple.com/guide/notes/apdf028f7034/mac) supports capture from another app and separates resuming from creating. [Bear](https://bear.app/faq/open-bear-notes-in-separate-windows/) offers Float on Top on a separate window. For Commonplace, distinguish three user intentions.

| Action | Outcome |
|---|---|
| New Sticky inside Commonplace | Open a fresh sticky in the regular editor using the approved List workflow. |
| Quick Sticky from another app | Show one small window on the active display. Resume its unfinished capture if already open. After Done, the next capture starts fresh. |
| Float on Top | Keep that window visible while consulting another app. Pin in List remains an independent action. |

**Window and controls · Option A approved · Model: GPT-6.** Open a small movable paper window from a user-assigned global shortcut or the File menu. Avoid taking the Mac Quick Note shortcut. Use native rounded corners and the same effective Wada hue as the main sticky, slightly stronger where contrast permits. Keep the [mapped controls](#mac-control-placement) visible without hovering. Place native window controls at top left and Float on Top at top right. Keep the body immediately editable. The compact footer holds the color picker, Loose Notes, Open in Commonplace and a trailing Done button. Use the existing editor’s slash commands, selection toolbar, paste and Undo. A separate menu bar icon remains a future option.

**Boundary.** At Mac revision `03f41b4`, closing the last window quits the app. Resigning activation and quitting save through the current library session. A second writing window needs independent validation of both drafts. Avoid requiring background launch or changes to last-window behavior for this first proposal. A shortcut that also launches the app when closed needs separate investigation.

- [ ] **Q1 · Invoke.** Check File and a configurable shortcut from another app with Commonplace running. Detect a shortcut conflict. Never open duplicate capture windows on repeated presses. Keep the main window's scope, search, selection and caret.
- [ ] **Q2 · First keystroke.** Focus the body immediately. Follow the sticky paper rules with Pale Lemon Yellow as fallback and show Loose Notes. Closing a never-edited capture creates no empty note. After first input follow the existing save and recovery guarantees. Clearing a saved body must never cause automatic deletion.
- [ ] **Q2a · Compact layout.** Check the same sticky in both windows in light and dark mode. Preserve its hue and manual color choice. At the narrowest supported size, verify the footer, slash menu and selection toolbar stay reachable without overlap. Check keyboard access without pointer movement.
- [ ] **Q3 · Switch away.** Click back to the source app to copy a link, return and paste. Keep text, caret, color and Undo. Switching focus alone never finishes the capture. Float on Top keeps it visible without taking keyboard focus.
- [ ] **Q4 · Finish.** Return inserts a line break. Done or Command-Return saves, closes and returns to the prior app when available. Escape dismisses a child menu first, then hides the unfinished capture for resumption. A saved capture appears once in Loose Notes and All Notes.
- [ ] **Q5 · Continue writing.** Open in Commonplace transfers focus to the same note. Prevent two editors from overwriting each other. Back restores the prior reading position. Test edits in both windows, a file change elsewhere and a move during capture.
- [ ] **Q6 · Recover.** Simulate save failure, interrupted creation, quit with two drafts, restart and external library changes. Keep the failed draft accessible, clearly identify which save failed, and retry without duplicating the note. Require independent review before enabling concurrent editing.
- [ ] **Q7 · Compare.** In an isolated evaluation build capture a line while reading, collect three links from a second window, then find the sticky tomorrow. Check the active display, full screen, keyboard-only use, VoiceOver, increased contrast and Reduce Motion. Confirm regular capture works with the external shortcut disabled.

## Navigation and retrieval

Cross-platform design review · Model: GPT-6. Proposals for discussion alongside D-010, D-032, D-054 and D-081. Follow the [current library controls](specs/LIBRARY_UI.md) where the proposed experience goes further. The examples below use invented notes.

### What belongs in the sidebar?

**Keep the everyday route short.** Start with All Notes, Loose Notes, [Tasks](DESIGN_DIRECTION.md#task-and-reminder-trial), Recently Deleted and the person’s binders. Keep search in reach. Add Home when the desk is usable. Someone with three loose notes should be able to write without first learning a hierarchy. Hide unused groups, while keeping a binder the person deliberately created reachable even while empty.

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

### Grouping, book rows and dates

21 December 2026 · Model: GPT-6.2 Sol · List design proposal. Keep the current last-edited default in D-059’s shared list behavior. The following options depend on the binder and book model above. Check current commands against the [library contract](specs/LIBRARY_UI.md#4-rows).

**Separate the place from the presentation.** The sidebar chooses what you are looking at. A **View Options** menu beside the list title chooses how those notes are grouped and sorted. Keep the current scope and search when switching views. Keep the selected note open and reveal its row when it still belongs to the results. Offer the same commands in the desktop View menu and use the list’s overflow on touch.

| Group by | What appears |
|---|---|
| **Date** | Keep Today, Yesterday and earlier groups. Use Last Edited by default. If Created Date is selected, group by creation date. Show each note’s book and binder when they add context. |
| **Binder** | One section per binder in a broad view, with a separate Loose Notes section. In a binder with nested binders, group by the immediate child binder and keep directly filed notes in a named section. Show the book and any deeper path needed to locate a note. |
| **Book** | One section per book, with the book’s symbol and binder name when needed. Split same-named books by their actual location. Give notes filed directly in a binder and loose notes their own sections. Inside a single book, omit this redundant option. |
| **None** | A flat list sorted by Last Edited, Created Date or Title. |

Within binder or book groups, offer the same three sort choices. Date groups use the matching date as the sort key so the section order agrees with the rows. Keep the existing Pinned section and show each note once. In search, keep the matching notes and their paths visible. If changing the order of results, make that choice explicit. Apple Notes pairs date grouping with date sort, and Obsidian Bases makes grouping a named view setting. [Apple Notes grouping](https://support.apple.com/en-ca/guide/notes/apd000074a4e/mac) · [Obsidian Bases views](https://obsidian.md/help/bases/views).

**A book should look like a place you can open.** In the binder’s browsing list, use the chosen book symbol, the book title and a secondary note count when known. Add the native disclosure affordance where appropriate. A book row opens its contents, including when the book is empty. It has no excerpt from an arbitrary note. Use a folder or binder icon for a binder and a document icon where needed for a note. In All Notes, book grouping uses headers and the rows are notes. Keep headers and actionable book rows distinct to assistive technology.

**Keep the path legible.** In Date view, use `Travel › Japan` as the small location line on “Packing list.” In a book group already labeled “Travel › Japan,” omit that repeated path. Retain whichever path segments distinguish duplicate titles. Use the path before the preview at constrained widths. A sticky should carry its own icon and accessible type label, with the same path rules. Color can supplement the type and location cues.

**Put both dates in Note Info.** Show **Created** and **Last Edited** with full local date and time when known, in the same place as device attribution. In the list, show only the date driving the current sort, in a quiet trailing position or on the secondary line at narrow widths. Date headers already carry the day, so rows can omit the repeated day unless the person enables dates. Keep the sort’s active field clear in View Options. Current shared metadata reads the file’s modification time and has no durable creation field. Before promising dates across devices, check import, restore, rename, appearance edits and PSC transfer. A local file timestamp can describe the local file when editorial history is unknown. Use **Unknown** in Info and a **Date unknown** group where needed. [Current note metadata](../core/crates/commonplace-core/src/vault.rs) · [Apple Notes date display](https://support.apple.com/guide/notes/view-your-notes-apd8b73d28be/mac).

### Where the list controls go

Model: GPT-6.2 Sol · Owner-approved placement direction. Keep the existing Mac list structure and the [approved New Note placement](F7.md#word-count-and-style-picker). Narrow and phone examples are verification targets.

```text
Sidebar              List                          Editor                    Inspector
Library              All Notes    [View] [New ▾]   Saved · 43 words   Aa ✓ + …  [Inspector]
  All Notes          24 notes                                                Info Outline Appearance Find
  Loose Notes        [ Search Notes            ]   Packing list
  Tasks
  Recently Deleted   Today
Binders       [+]    Packing list         10:15
  Travel             Passport and charger
    Japan            Travel › Japan
```

| Element | Desktop placement | Compact desktop and phone |
|---|---|---|
| **Binder and book navigation** | Keep destinations in the sidebar. Disclose books under their binder. Opening a binder also shows its book entries in the note list. Opening a book shows its notes, with the book name as the list title and its parent binder as secondary context. | Use the same hierarchy from the library navigation screen. Keep the current place in the list’s top bar. Use the platform’s existing Back action to return to the parent screen. |
| **Group By, Sort By and Show Dates** | In the list header, put one **View Options** control immediately to the left of **New Note**. Keep the place and count on the left and Search Notes on the next line. Mirror the commands in the desktop View menu. | When header space is tight, place **View Options** in the list header’s overflow. On a phone, use the list screen’s top-bar overflow. Keep New Note in its established platform location. |
| **Book identity and note location** | Use the chosen book symbol, title and optional count in book rows. On note rows, place the distinguishing path below the title or preview. Keep it quiet and readable. Repeat less path when the visible group or list title already supplies it. | Use the same hierarchy stacked vertically. When space runs short, cut preview text before truncating the location needed to tell duplicate titles apart. |
| **Created and Last Edited** | Put both full dates in the editor’s **Info** inspector under a **Dates** heading near device attribution. In the list use a quiet trailing date for the active sort when dates are shown. | Put **Note Info** in the open note’s overflow and show the same Dates section there. Let the visible list date move onto the secondary line. |
| **Item commands** | Right-click or Control-click the book or note row. Mirror relevant actions in the desktop menu bar for keyboard use. Place **Note Info** in the note row menu as a shortcut to the same inspector. | Use long press or the item’s More action to show the same commands. The list-level overflow holds presentation options. Item menus hold actions for that item. |

Keep the editor toolbar for writing, save status and existing navigation. Keep the current New Note fallback when the list is hidden. List view controls belong to the visible list, with their desktop menu entries available when that list is shown. Preserve search, selected note and writing position when switching presentation. If a group expands or the list narrows, keep the current location and the most useful row details visible.

**Check the placement before building.** Compare All Notes at normal width, a narrow window with the sidebar hidden, a single book, and a phone list. Use the existing duplicate-title example. Ask someone to find View Options, tell the two notes apart, open their full dates and move one note. Check keyboard and screen reader access to every control. This placement guidance does not settle binder identity, navigation history or date storage.

#### Mac control placement

**Current (D-120).** View Options and Add (New Task in Tasks) are window toolbar items at the trailing end of the list column, not in the list header. Recently Deleted has neither. With the list hidden only Add stays. The header keeps Back, book symbol, title menu, count, search, scope and filters. The table and notes below follow this; the drawings show the earlier header placement.

Model: GPT-6 · Mac List only. The diagram above shows the approved target layout. **Keep** describes existing placements to preserve, **Add** describes approved positions for new actions when implemented. The [approved list behavior](DECISIONS.md#d-032-addendum--mac-list-presentation-and-selection) is separate from permission to implement. Check the integrated Mac source before editing. If a position is missing or conflicts with a decision, flag that specific gap before adding a control.

**Window and sidebar**

| Area | Keep | Add |
|---|---|---|
| Top left | Window controls, sidebar toggle, then View Options and Add at the trailing end of the list column (only Add while the list is hidden). After the list divider keep the standard space, save symbol and state, then the optional dot and word count. Status is read-only. | When the list hides, Add keeps its menu. View Options stays in the View menu. |
| Top right | Trailing editor group in order Text Styles (Aa), Checklist, Insert (+), Note Options (…), then the separate inspector toggle at the far right. Insert adds content to the open note. | No extra permanent controls. Put sticky actions in Note Options immediately before Note Info. Show the sticky indicator beside the note title, or above the body when untitled. |
| Library | Keep All Notes, Loose Notes and Recently Deleted in that order. | Insert Tasks immediately after Loose Notes. Stickies stay in the note list. |
| Binders | Disclosure before the folder icon, then name. Indent children one level. Keep Commands below the tree in order New Note, New Book, Search Notes. | Keep the Binders heading visible when empty. At its trailing edge put one + menu with New Binder…, New Book…. Show the Wada book icon before its name. Right-click a binder for creation there. |

**List header, top to bottom**

~~~text
All Notes                   [View] [New ▾]      [‹] Japan ▾             [View] [New ▾]
24 notes                                        3 matches
[ Search Notes                          ]       [ charger                         × ]
                                                [ In Japan | All Notes ]
~~~

1. **Keep** the title leading; the header has no View Options or Add button. The toolbar holds View Options, then one Add menu (New Note, New Sticky, New Task). In Tasks, Add is New Task. Quick Sticky stays in File and its shortcut.
2. **Add** Back before the title only with return history. Forward stays in the navigation menu. Attach a chevron to a book title for Show in Binder (Show in Library for a root book), then Book Info. Keep the full location available there. Back returns to the visit, even when it came from search.
3. **Keep** the second line aligned with the search field’s leading edge. Use it once for place count, match count during search or selection count for multiple selected rows, in descending priority of selection, search, place. A binder can say “3 books · 2 notes here.” Keep the search field full width below it.
4. **Add** an active type filter with its own clear action after the search field. Wrap it below the field when tight. During book search put the scope switch immediately below the field, before any wrapped filter. Query clear stays inside the field. Removing a filter keeps the query. Clearing the query restores browsing.
5. **Add** to View Options in this order — Show (All Items, Notes Only, Stickies Only), Include Nested Notes in binders only, separator, Group By (Date, Binder, Book, None), Sort By (Last Edited, Created when reliable, Title, then direction), separator, Density (Standard, Compact), Show Dates. Check current choices. If trial S7 is retained, insert Color just after Show in Stickies Only. Mirror the order in View.

**Rows and special destinations**

| State | Approved placement |
|---|---|
| Binder and book | Child binders then books above direct notes. Container rows read icon, name, trailing count, disclosure. With Include Nested Notes show the combined note list once. In an empty book keep the toolbar Add, its tooltip saying where the note goes. Center Move a Note Here… below the empty message when supported. |
| Notes and stickies | Title leading, active date trailing. Preview below in Standard, then distinguishing path with a small folder or colored book symbol. Sticky symbol precedes the title. Preserve native selection. Keep actions in the [row menus](#actions-for-the-item-you-clicked). No permanent row ellipsis or floating selection bar. |
| Tasks | Keep Back when available, title, count and search. Replace the usual View Options contents with Show Completed, Past Reminders. Add is New Task. Leading checkbox completes, a click on the title renames, the note name opens the note. Put the deadline trailing, source below, reminder on the next line when set. Row menu in order Open in Note, Set Due Date…, Set Reminder…. |
| Recently Deleted | No View Options or Add. Preserve title and count only, with Restore then Delete… at each row’s trailing edge. Keep existing confirmation and recovery rules. |
| Book sheets | New Book shows Name with icon preview, In with New Binder… last, then Symbol and Color. Cancel then Create at bottom right. Book Info shows name, full parent path, symbol, color and count, Done bottom right. See [book symbol and color](#book-symbol-and-color). |
| Quick Sticky | Window controls leading, Float on Top toggle trailing. Body first for typing. Footer from left to right shows Wada color, Loose Notes, Open in Commonplace, then Done at the trailing edge. |
| Inspector | Keep Info, Outline, Appearance, Find centered in one persistent selector above the divider. Start each pane at the same 10 pt inset below the divider, measured to the control frame excluding focus effects. In Find put Search This Note then Done, next row Similar/Exact, options, previous, next. Reveal replacement controls below that row. Info holds Created and Last Edited under Dates. |

**Acceptance before handoff.** Compare list widths 240, 300 and 420 pt, sidebar 170 and 260 pt, inspector 270 and 440 pt, plus list hidden. Use existing metrics and native control sizes. Keep View and creation trailing at supported Mac widths, overriding the generic compact overflow example above. Truncate long titles first and expose their full names on hover and to VoiceOver. If controls collide at large text, move the trailing pair together onto a second right-aligned line above the count. Preserve the reading order for keyboard navigation. Verify a long book name, empty binder, filtered sticky, multiple selection, Tasks and Recently Deleted. Check light and dark, visible focus, a single New Note toolbar fallback and no overlap or detached menu anchors.

#### Creation and return

Model: GPT-6 · Proposed refinements for B1–B10, S1–S12 and L10–L20. Use the approved slots above. The remaining decision is how people know where a new item went when the list cannot show it.

| Starting point | Pencil or New Sticky | What stays in place |
|---|---|---|
| All Notes or Loose Notes | Create in Loose Notes. Focus the note title or the sticky body. | Reveal the item once if visible. Leave the current sort intact. |
| Binder or book | Create directly in that place, even with Include Nested Notes. Name the place in the tooltip and accessible label. Until supported, explicitly offer creation in Loose Notes only. | Keep the same container. A grouped heading never changes the destination. |
| Search or active filter | Use the visible search scope. Switching to All Notes means Loose Notes. Preview the destination before creation. | Keep query and filters. If excluded, show “Created in Japan” with Show in Book or the equivalent location action. Keep Back available after the message expires. Never inject a nonmatch. |
| Hidden list | Use the last explicit writable scope in that window. Name the destination on the moved creation control. | Keep the list hidden. Global Quick Sticky always uses Loose Notes. |
| Tasks or Recently Deleted | Omit contextual creation. File → New Note and global capture use Loose Notes. | Preserve the prior visit on Back. No creation inside a generated group or the trash. |

If the destination changes or disappears after invocation, keep the draft and offer Choose Location… or Retry. Never silently redirect. Cancel leaves existing text and selection alone. After a failed refresh look for the created item before retrying. Command-N follows the same destination as the pencil when available.

**Empty states.** Center one short message and at most one primary rescue action below the fixed header. Keep Add reachable for an empty place. Empty library says “Write your first note” with New Note and a secondary New Binder… link. Empty binder says “No books or notes yet” with New Book…. Empty book says “No notes in Japan” with Move a Note Here… only when supported. Zero matches names the scope and offers Clear Search. With only a filter active offer Clear Filter. With both, clear the query first and retain the filter. Empty Tasks says “No open tasks” with Show Completed only when relevant. Empty Recently Deleted explains where deleted notes appear. A read failure shows Retry instead of any empty state.

**Identity and color proposal.** Keep each book’s symbol and Wada ink with its explicit library role and each sticky’s type and Wada tint with that note’s portable identity. Reuse existing library metadata where supported. A device-only preference is simpler but loses the cue on another device. Prefer portable metadata after contract approval. Do not invent an identity from a name, path or color. Moving, renaming, restoring and converting preserve identity. Duplicating creates another identity with the original appearance. Converting back to a note removes sticky treatment while keeping the writing palette. Missing color uses Automatic for books and Pale Lemon Yellow for known stickies. Unknown role or type leaves the original folder or note readable. Do not overwrite missing or conflicting metadata with a fallback. Keep app controls for unsupported writes out of the release.

**Acceptance.** Create a sticky while Notes Only is active in Travel › Japan. Reveal it, change its tint, move it to Work › Japan, then return to the original filtered list. Check the same note after restart, offline edits, restore and PSC reconciliation. A conflict must preserve both versions for review. Test an older client and a second library with identical names. Before implementation identify the actual durable identifiers and approve any format changes. Require independent review of the save, move and recovery paths.

### Mac List daily use trial

Model: GPT-6.3 Astra · Proposed tasks awaiting owner release. This updates the earlier Mac baseline using the two owner screenshots and local integration revision `641b39c`. The screenshots establish spacing. Motion observations below come from source and the earlier filing walkthrough. No frame recording was available.

**Trial goal.** Spend several days capturing, filing, finding, editing and recovering synthetic notes entirely in List. A person starting with an empty library must be able to build their own structure. Keep one note identity across every route. Use the [approved control placement](#where-the-list-controls-go). Canvas is outside this trial.

#### Presentation and interaction

- [ ] **L1 · Find spacing.** At the apparent 2× scale the divider ends near pixel 186. Appearance starts at 206, Find’s field body at 202 and its focused outline near 196. Search uses 8 pt top padding while Appearance and Info use grouped forms. Start by matching the field body and Done to the form’s 10 pt top inset. Compare focused and unfocused, docked and narrow popover. Keep the ring visible and the field still when focus changes. Keep the horizontal field edge aligned to Change’s text. Compare Outline’s first row by its control bounds. Tabs and divider stay fixed across all four panes.
- [ ] **L2 · List rhythm.** Keep the title, View Options and New Note on one line with the count and search below. The screenshots already show matching icon centers and aligned left edges. Check the full square targets, pressed and hover states, keyboard order and long binder titles. Preserve both actions before truncating the title. Match the first Pinned header’s bottom gap to later headers. Measure native group spacing before adjusting it. Avoid the extra rule under Pinned when it is the only heading with one. Compare at rest and pinned during scroll. Preserve a visible boundary over moving text.
- [ ] **L3 · Readable rows.** Title first, one useful excerpt, then location only when it adds information. For blank notes omit the repeated “No additional text” and use available location or edit time. Keep a comfortable target. Drop the excerpt first at narrow widths. Suppress identical group paths. Preserve enough parent context for same-named books. Keep Last Edited as default, show the time for today or a short date in broader groups, and give the title priority. Use Note Info for full dates. Created sorting waits for a trustworthy creation value. Compare with [Notes on Mac](https://support.apple.com/guide/notes/view-your-notes-apd8b73d28be/mac).
- [ ] **L4 · Book identity.** Owner direction · Model: GPT-6.3 Astra. Use the existing Sanzo Wada collection for book colors. Offer Automatic and named Wada swatches at creation and in Book Info. Preview each choice on the book symbol. Recommend one recognizable ink from a combination, with contrast adjustment for light, dark and selected rows. Keep the chosen Wada reference independent of the writing palette. Repeat the symbol and tint in the tree, book row, group heading, note location, search and Move To. Keep titles readable and reserve row fills for selection and drops. Allow repeated colors. Always retain the book shape, name and accessible location. Test with color differentiation disabled. [Reminders on Mac](https://support.apple.com/en-ae/guide/reminders/remn8f00ee72/mac) pairs a symbol with a chosen color.
- [ ] **L5 · Drag feedback.** Record a slow and a fast drag before changing timings. Inspect lift, crossing label edges and whitespace, disclosure, release and Undo. In `Sidebar.swift` the target background switches on the label. In `NoteTable.swift` inserts and removals fade, rows move and changed rows reload. These are candidates for a flicker or second movement. Verify which occurs. Keep a stable native preview and one full-row destination highlight. Give collapsed binders a deliberate hover delay and cancel it on exit. Keep selection and the open note steady while hovering. Reject foreign, same-place and unsupported multiple drops before showing success. Preserve Move To as an equivalent path. [Apple drag and drop guidance](https://developer.apple.com/design/human-interface-guidelines/drag-and-drop) calls for continuous feedback.
- [ ] **L6 · Landing.** In All Notes update the path in place if sort position is stable. In a filtered source close the gap once after a successful move. In grouped lists preserve the visible anchor when the last row removes a heading. Check the 52 to 68 pt height change when filing a loose note and the reverse during Undo. Avoid an extra fade on top of native movement. Cancel, failed save, conflict and rejected drops leave the row where it started. Verify Reduce Motion, trackpad, mouse, keyboard, VoiceOver and an offscreen destination reached by scrolling.

#### Complete the library workflow

- [ ] **L7 · Create and open.** Put New Binder and New Book in a small add menu on the sidebar organization heading, also available by keyboard and context menu. Keep New Note at the list header. Test retiring duplicate sidebar commands with the list hidden before removing any fallback. Show the parent explicitly in the creation sheet. From a book default to its containing binder. Currently the sidebar command picks the parent while right-click passes the book itself. Make both agree. Handle root books such as Test Book. Reject a conflicting binder name without converting its role. Leave existing nested folders browsable.
- [ ] **L8 · Browse.** In a binder show immediate child books as openable rows with symbol, name, count and disclosure, including empty books. Follow with directly filed notes. Keep descendant retrieval available through search and grouping. Distinguish counts of books and notes. Opening an empty book offers New Note Here. Back restores query, scroll and selection. All Notes lists each note once. Group by Binder must respect roles, since the current implementation groups by full folder path. Group by Book and Show in Book must agree on the nearest book even for a deeper folder. Verify Pinned across groupings without duplicates.
- [ ] **L9 · Manage.** Supply Book Info, Edit Color, New Note Here and Show in Binder. Verify persistence after quit, two libraries with matching names, and a missing or unreadable role record. Decide how color follows book identity before writing it. Recommend local per-library preferences for the trial if identity can be resolved safely. Shared storage and PSC require agreement. Keep book identity independent of writing palettes. Treat populated rename, move and removal as separate safety work with collision, partial failure, recovery and independent review. Never repurpose a note Delete command for a container.
- [ ] **L10 · Capture and return.** Verify New Note from All Notes, Loose Notes, a binder, a book and filtered results. Name the destination when ambiguous. Keep a new note reachable if the query excludes it. Restore the prior query, position and selection after a detour. Include pinning, renaming, single-note filing, Undo, Recently Deleted and restore after relaunch. For a proposed New Sticky use the [existing one-note design](#is-a-sticky-a-note-or-a-separate-object), expose it through the creation menu and search, and verify conversion keeps the same note. Decide how the presentation is remembered before implementation.

**Acceptance run.** Start empty. Create Travel and Work, a Japan book in each, and an empty book. Give both Japan books the same color, then change one. File a loose Packing list into Travel › Japan. Find it by title alongside a second Packing list in Work › Japan. Switch Date, Binder, Book and None, then return to the same passage. File the last note out of a book, undo, quit and reopen. Repeat at narrow width, in dark appearance and with keyboard only. Capture a before/after drag clip and the four inspector tabs at the same window size. Day two starts with reopening, searching and restoring a deleted synthetic note. Day three tests a larger list, repeated moves and returning to yesterday’s work. Any wrong target, missing note, misleading save result or lost edit blocks the trial.

#### Daily use follow-through

Model: GPT-6.3 Astra · Proposed acceptance tasks for L7–L10. Use the same synthetic library over the three trial days.

- [ ] **L11 · Pick a book color.** In New Book and Book Info show Automatic and a short set of named Wada samples on the book glyph. Preview on selection, commit on Save, restore on Cancel. Check two books with identical names under different binders and one extremely pale swatch. Changing a writing style must leave the book recognizable.
- [ ] **L12 · Choose list density.** Compare current rows with a Compact option in View Options. In Compact hide excerpts first, retain title and meaningful location, keep the same keyboard targets and preserve the first visible note when switching. Compare 8 and 80 notes at both densities.
- [ ] **L13 · Resolve long and duplicate names.** Truncate the middle of long locations and keep the distinguishing parent. Show the complete path on hover, keyboard inspection and in Move To. Verify two books called Research with identical note titles at minimum list width.
- [ ] **L14 · Right-click the intended item.** Check a selected note, another row, a multi-selection, a book, a binder and blank space against the [action map](#actions-for-the-item-you-clicked). A menu on another item must never act on the old selection. Cancel leaves the editor and original selection intact. Keep unsupported batch moves unavailable.
- [ ] **L15 · Navigate without a mouse.** Traverse sidebar, list, editor and inspector. Expand a binder, open a book, create a note, file it with Move To and return by keyboard. Announce type, name, count and selection. Verify a collapsed sidebar still leaves a route back.
- [ ] **L16 · Handle empty places.** An empty library offers New Note and New Binder. An empty book offers New Note Here. No matches offers Clear Search and names the search scope. Empty Recently Deleted explains recovery. Never offer actions on an unrelated open note.
- [ ] **L17 · Return from a detour.** Search inside a binder, visit a result’s book, then go back. Restore scope, query, grouping, selection, scroll and reading position. If the result moved, keep the query and identify its new location when known. Never silently select a different target for an action.
- [ ] **L18 · Reopen tomorrow.** Propose restoring the last library’s open note, expanded binders, pane widths and view choices on ordinary relaunch. Revalidate missing or moved items. Start a different library with its own state. Compare keeping a search across navigation with clearing the query on a fresh launch.
- [ ] **L19 · Try stickies in List.** After agreeing how the sticky choice persists, create a sticky from the creation menu, find it by content, file it in a book, pin it and convert it to an ordinary note. Verify one search result, one identity and working Undo. Pinning alone must never change type.
- [ ] **L20 · Review book changes safely.** Before enabling populated rename, move or removal, walk through a destination collision, interrupted move, stale library, child attachments and rollback. Show the exact affected book and count. Require independent review of saved data, links, recovery and color identity. Keep this separate from the first single-note filing trial.

### Books from creation to return

Model: GPT-6.3 Astra · [Approved Mac book direction](DECISIONS.md#d-032-addendum--browsing-books-on-mac) for L4, L7–L9, L11 and L17. These tasks refine those outcomes for the Mac List trial.

**What changes.** In Mac revision `12b7fe1`, the New Book alert shows only Name. Right-click uses the clicked path even on a book, while the sidebar command uses the book’s parent. Both binder and book lists include every descendant note. Search filters those results to the current place. The [updated library contract](specs/LIBRARY_UI.md) makes the book scope and the switch to All Notes visible.

**Why this arrangement.** [Apple Notes](https://support.apple.com/guide/notes/apd558a85438/mac) uses the sidebar selection to establish where a folder is created. Show that location in the sheet so a hidden sidebar never leaves the destination ambiguous. [Ulysses](https://help.ulysses.app/en_US/the-library/567894-sheets-groups) separates selecting a group from opening a document. Keep the writing position while browsing. [Finder](https://support.apple.com/guide/mac-help/mchlp1236/mac) provides a separate route to the enclosing folder. Preserve the [distinction between Back and location](#back-follows-the-visit-location-follows-the-filing).

| List state | Header | Rows |
|---|---|---|
| Travel binder | Travel · 3 books · 2 notes here | Japan (8), Italy (4), Future trips (0), then the two notes directly in Travel |
| Travel with Include Nested Notes | Travel · 14 notes | All 14 notes once, grouped by the existing View Options choice, with locations |
| Japan book | Japan · 8 notes, with Travel available in the title menu | Pinned first in Date view, then other notes and stickies. Omit repeated Japan paths |
| Future trips book | Future trips · 0 notes | New Note Here and Move a Note Here… when supported |
| Search | Query, explicit scope and match count | Matching notes once with distinguishing paths. Clear restores the previous list |

#### Book acceptance tasks

- [ ] **B1 · One creation sheet.** Use the sidebar add menu, File, command palette and binder context menu. Focus Name, show In, Symbol and Color, preview the tinted book symbol beside the name. Return creates once. Escape cancels. Default to Library from All Notes or Loose Notes, the selected binder from a binder, and a sibling from a book. Offer New Binder from the destination picker without losing the entered book name.
- [ ] **B2 · Protect existing places.** Validate the full destination again on Create. Reject an existing folder, binder or file with that name without changing its role. Offer Open Existing Book for an exact book match. Allow identical names under different binders. Preserve input on failure. A refresh failure after creation must offer refresh without creating another book.
- [ ] **B3 · Customize.** Offer Automatic plus six [bundled Wada inks](../editor/assets/palettes/wada.json) for comparison, Carmine, English Red, Olive Green, Sea Green, Cerulian Blue and Aconite Violet. Preview each on the same book symbol against the current background. Keep the label in the system text color. Compare light, dark, increased contrast and selected states. Book Info changes tint without changing the writing palette or moving notes in Last Edited.
- [ ] **B4 · Reveal creation.** Expand the parent, reveal and select the new book and show its empty list. Preserve the previous query and scroll for Back. Leave any open writing session intact. Prevent actions in an empty focused list from acting on an unrelated open note.
- [ ] **B5 · Browse a binder.** Show immediate sub-binders and books in separate sections when present, then directly filed notes. Use a count and disclosure on a book row. Include empty books. Never present a book row as a note for Pin, Delete or drag. In View Options, Include Nested Notes restores the existing combined note view. Show that switch only where useful. Test counts with nested folders and pinned stickies.
- [ ] **B6 · Open a book.** Single click or Return enters it in the same list column. Keep View Options and New Note at the trailing edge. Put Back at the leading edge when visit history exists. The title menu offers Show in Binder and Book Info. Return to the originating row on Back even with the sidebar hidden. Preserve any existing subfolders and show distinguishing paths for their notes.
- [ ] **B7 · Capture inside.** Enable New Note Here and New Sticky Here only when creation can commit directly to the named destination. Until supported, label global creation as Loose Notes. For Move a Note Here… reuse single-note filing safeguards, show source and destination, support cancel and Undo. Handle a vanished destination without silently redirecting the note.
- [ ] **B8 · Search and return.** Start in the current book. Offer In Japan and All Notes without retyping. Search includes descendants even in direct browsing. Distinguish no matches from an empty book. Clearing or returning restores the right place and filters. Verify Travel › Japan and Work › Japan.
- [ ] **B9 · Manage.** Open Book Info from the sidebar, book row or title menu. Show name, parent, symbol, color, count and full location on demand. Keep right-click anchored to the clicked book. Offer populated rename and move only after L20 safety review. Keep container deletion outside this proposal.
- [ ] **B10 · Trial.** Build the Travel example above from an empty synthetic library. Reach Future trips with the sidebar hidden, file a sticky, undo and reopen. Compare direct browsing and Include Nested Notes, then find a duplicate title via search and return. Check VoiceOver announcements for book versus note, keyboard traversal, narrow widths and reopening after quit. Verify all 14 original notes remain accessible exactly once in All Notes.

#### Book symbol and color

Model: GPT-6 · [Option B approved](DECISIONS.md#d-032-addendum--browsing-books-on-mac). Proposed details for B1, B3 and B9 follow.

- **Choose.** In New Book and Book Info put Symbol immediately above Color. Show the current symbol and its name in a native picker. Begin with Book, then Airplane, Camera, Briefcase, Pencil, Music, Leaf and Star. Keep folder, sticky and action symbols out of this picker. Preview changes beside the name. Choosing Book restores the default shape and preserves the ink. Automatic resets only the color.
- **Recognize.** Use one leading symbol slot in the sidebar, binder rows, book group headings and location lines. In the open book header place it between Back and the title. Prefer a recognizable book silhouette with the chosen motif on its cover where legible. At small sizes use the plain book glyph in the chosen ink if the motif becomes unclear. Keep folders exclusive to binders. Avoid a second badge or a full-row tint. Announce the role and book name even without color.
- **Edit.** Book Info opens from the title and context menus. Use the same choices there. Preview until Done, discard the preview on Escape. In New Book commit only on Create. Keep the note’s writing palette, sticky tint, contents and Last Edited order unchanged.
- **Verify.** Give two books called Japan the same ink and different symbols. Check both in search, selection, narrow layouts and increased contrast. Change only the ink, then only the symbol. Check rename, restart and transfer after storage approval. An unsupported symbol falls back to Book without erasing the original choice. Prefer portable concept names so other platforms can use their own native artwork.

### Density, previews and sorting on Mac

Model: GPT-6.3 Astra · Approved design with acceptance tasks expanding L2, L3, L12 and L18. At `111003a` the Mac table allocates 52 pt without a location and 68 pt with one. It fills empty previews with “No additional text.” Title sorts within date groups, search can repeat the result count, and a flat list loses the Pinned section. Compare the following changes with that baseline.

[Apple Mail](https://support.apple.com/guide/mail/cpmlprefview/mac) makes preview length adjustable. Two choices cover the main Commonplace reading situations while keeping View Options short. [Apple Notes](https://support.apple.com/guide/notes/apd000074a4e/mac) pairs date grouping with date sorting. Adopt that constraint and make the resulting order visible.

- [ ] **L21 · Density.** Put Standard and Compact in View Options → Density. Standard starts with title, one useful preview and location when needed. Compact drops the preview and tightens padding. Keep location where it distinguishes notes. Keep identical type, selection and drag cues. Compare the number of identifiable notes in the same window. Scale with text size and preserve the first visible row when switching.
- [ ] **L22 · Useful excerpts.** Prefer the first readable line distinct from the title. Skip duplicate headings, blank lines and Markdown punctuation. Preserve meaningful checklist text. For a title-only note collapse the unused line. A sticky’s derived first line appears once. Show an attachment label only when the content type is known. Never imply that a generic preview is a search match.
- [ ] **L23 · Dates.** Offer Show Dates, initially on. Use a local time for today, a short date for older rows and a year when needed. Avoid repeating Yesterday or a single-day heading on every row. In Title order use Last Edited as context. Suppress the visible timestamp before it crowds out the distinguishing title or path. Keep full available dates in Note Info. Never substitute file modification for creation.
- [ ] **L24 · Order.** Start on Last Edited, newest first. Offer Oldest First and Title A–Z or Z–A with natural number ordering. Selecting Title in Date view changes Group By to None. Selecting Date restores Last Edited. Preserve Book or Binder groups when sorting inside them. Keep the menu and keyboard path in agreement. Test Trip 2, Trip 10 and equal titles from different places.
- [ ] **L25 · Pins and search.** Show each pinned note once at the top in browsing views. Preserve pin order and keep the location visible. Keep search results together, with one count in the header and a pin symbol on matching pinned notes. Respect the chosen scope, show newest matches first under D-054 and restore the browse order on clearing.
- [ ] **L26 · Preferences.** Remember density and date visibility on this Mac. Start with one library-wide sort and grouping preference. Trial an optional Use Custom Order for a book only if repeatedly switching contexts is disruptive. Temporary scope restrictions and searches must never overwrite the preferred order. Verify quit and reopen.
- [ ] **L27 · Trial.** Compare 8 and 80 synthetic notes in both densities, including identical titles, long paths, stickies, a pinned note, a blank note and notes spanning midnight and New Year. Locate a recent edit, scan alphabetically and file a result. Record truncation, wrong selections, scroll jumps and readability in narrow and wide windows, dark appearance, large text and VoiceOver.

### Actions for the item you clicked

Model: GPT-6.3 Astra · Mac review of the locally available origin/main at `08ed61b`. The note row menu already offers Open, Rename, location reveal when filed, Move To, Note Info, Pin or Unpin, Show in Finder and Delete. The approved refinement groups those actions and brings other command routes into agreement. [Apple’s context menu guidance](https://developer.apple.com/design/human-interface-guidelines/context-menus) supports short groups of relevant actions.

| Target | Recommended menu |
|---|---|
| **One note or sticky** | Open, Rename, Pin or Unpin · Move To…, Show in Book or Show in Binder · Make Sticky or Convert to Note, Sticky Color where relevant · Note Info, Show in Finder · Delete Note. Use separators between groups. |
| **Several notes** | Pin or Unpin with the affected count · Delete with the full count. For two unpinned notes and one pinned, offer Pin 2 Notes and Unpin 1 Note. Defer Move 3 Notes… until partial failures and Undo are covered. |
| **One book** | **Open Book**, **New Note Here**, **Rename Book…**, **Move Book To…** and **Book Info**. Include the parent binder in the destination picker. Keep deleting a populated book out of this first menu until the scope and recovery behavior are approved. |
| **Binder or grouping header** | A binder entry can offer **Open Binder**, **New Book…** and **Rename Binder…**. A generated section header can offer Expand or Collapse where supported. Container edits belong on the actual container. |

Right-click within the selection acts on those selected items. Right-click elsewhere acts on the item under the pointer. Keep the visible targets and count consistent with keyboard commands. Provide the same actions through keyboard-accessible menus and touch long press or a visible More button. Recheck the target before filing or deleting if the list changed while the menu was open. [OneNote’s page and section menus](https://support.microsoft.com/en-us/onenote/organize-your-notes) provide a precedent for putting the destination in a separate chooser.

**Walkthrough.** Use two books named Japan under Travel and Work, each with a note called Packing list. Add a loose sticky and an empty book. Find the correct note in each grouping, switch between Created and Last Edited, and confirm the same note stays open. Check an imported note without a creation date. Open the book menu and note menu, then right-click outside a multi-selection. Confirm each action names and affects the intended target. Repeat with the keyboard, touch and large text. This proposal leaves the file hierarchy, durable dates and move behavior for separate design approval.

### Selection and keyboard on Mac

Model: GPT-6.3 Astra · L14–L15 detail, approved design. Reuse MR1–MR3 for target safety, partial failures and recovery. Their implementation remains paused. These are source findings and proposed checks, without a live walkthrough.

**Current gaps.** The context menu captures clicked row IDs. The window instead uses the open note when the selected ID list is empty, including when the focused list has no rows. Move To also uses that fallback. File’s Delete title stays singular. Rename, location reveal and Finder can read the open note while other commands use a selection. The editor’s ellipsis reuses File commands even though it describes the open note. Verify every entry point with two distinct notes before changing behavior.

| Where the action begins | Approved target |
|---|---|
| Right-click or Control-click on a selected row | The selected notes, with a count for each action |
| Right-click outside the selection | Only the clicked item, temporarily marked while its menu is open |
| Swipe on a row | That row only, even when several are selected |
| File menu, shortcut or ⌘K from note rows | Selected notes at invocation. No selection means no note target |
| Sidebar, heading, blank space or list search field | Place, view or text actions. No fallback to a different open note |
| Editor and its ellipsis | Open note only, even if the list retains a multi-selection |
| Recently Deleted | Existing recovery actions on deleted entries only |

**Keyboard baseline.** Follow [Mac selection conventions](https://support.apple.com/guide/mac-help/select-items-mchlp1378/mac) and the [library keyboard contract](specs/LIBRARY_UI.md). Keep the current shortcuts discoverable through menu labels. [Apple Notes](https://support.apple.com/guide/notes/keyboard-shortcuts-and-gestures-apd46c25187e/mac) is the reference for returning focus and row gestures.

- [ ] **L28 · Context menu.** Test a selected item, an unselected item and an empty area. Show only supported actions. Keep Delete separated at the bottom. Escape restores focus, selection, scroll and open text. Blank space may offer creation and View Options. A generated heading never offers container edits.
- [ ] **L29 · Multi-selection.** Command-click toggles individual rows. Shift-click and Shift-arrows extend from an anchor. Command-A selects all matching note rows in the focused list, skipping headings and containers. In text fields it selects text. Replace the count temporarily with “3 selected” and announce changes. Keep the editor stable during range selection.
- [ ] **L30 · Mixed pins.** Use separate context commands with exact affected counts. For the existing Shift-Command-P shortcut use Pin on the unpinned subset, or Unpin when all are pinned. Identify ineligible items and avoid silent skips. Retain selected identities across row movement. Keep the existing pin order under the library contract pending any later change.
- [ ] **L31 · Single-item commands.** Disable Rename, Note Info, Show in Finder, location reveal, conversion and Move To in shared menus for multiple targets. Test a sticky, a loose note and two same-named notes in different books. Right-clicking a different row still offers its single-item menu.
- [ ] **L32 · Empty scope.** Open A, then focus an empty book or zero-result search excluding A. Verify File, shortcuts and the palette cannot pin, move, rename or delete A. Enter the editor and verify explicit note commands address A. Repeat with the list hidden and with Recently Deleted visible.
- [ ] **L33 · Stale menus.** Open ⌘K on A and B, then replace them with C and D while it remains open. Cancel an outdated action and require a fresh choice. Repeat after switching books, removing a target, changing pin eligibility or replacing an item under the same title. A count alone cannot validate a target. Preserve the query on refresh.
- [ ] **L34 · Keyboard round trip.** Use arrows to skip headings, Return on one note to enter the editor, Command-Return to return to its row, and Return on a book to enter its list. With several notes selected, Return must never open several windows or silently change membership. Verify Tab, Shift-Tab, Escape and focus-aware Command-F. Keep Option-Command-M for single-note filing, Shift-Command-R for rename and Option-Command-Delete for note deletion. Check plain Delete separately against the existing contract, including text fields.
- [ ] **L35 · Filing and Undo.** Preserve the current refusal of multi-note drags for this trial. Before enabling batch filing, define how collisions, partial success, unsaved edits and Undo are presented. For existing batch deletion verify exact count, recovery of successful items, visible failures and intact unsaved text under MR2. Independent review is required.
- [ ] **L36 · Accessibility and trial.** Repeat the selection sequence with keyboard only and VoiceOver, active and inactive list selection, increased contrast, narrow widths and large text. Verify focus, announced action names, affected counts and destination paths. Compare right-click, File, ⌘K, toolbar and swipe against the target table using synthetic notes.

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

For the proposed local history limits and what a board restore would recover, see [How much space should history use?](DESIGN_DIRECTION.md#how-much-space-should-history-use).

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
