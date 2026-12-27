# Handoff log (entries up to 2026-12-26; search it, do not read it through)

## Mac: note toolbar line, inspector bands, full-screen layout · 2026-12-25

Claude Sonnet 5.6, on `claude/mac-check-tools-ed4d3d`. Not pushed.

- **The earlier line fix did not work.** `titlebarSeparatorStyle = .none` (ba962d6) changed nothing and is removed.
- **Line and flat toolbar area: fixed and measured ([D-134](DECISIONS.md)).** The app sends the toolbar's height to the editor (`covered`). Not using `obscuredContentInsets` was not enough: WebKit set the same 52 pt by itself. Setting it to 1 and then 0 stops that. The editor keeps the title, caret, find results, task and heading jumps, page keys, popups and reading place below the toolbar.
- **Text under the toolbar is sharp.** It passes behind the buttons and the Saved label with no blur or fade, and the scroll bar starts just below the toolbar.
- **Inspector slide: half done.** The owner wants the text still during the slide, then eased to its new place ([D-134](DECISIONS.md)). The held page now stays against the pane's left edge: the overshoot and the bare first frame are gone. Opening, the text stays still and then moves in one step. Closing, it moves in one step as the slide starts, because the page takes the wider width then. The easing was tried once on 2026-12-25 and dropped. It held the page at its old width and column while the inspector slid, then moved it with the editor's 150 ms glide. Headless, the text stayed still. In the app, light appearance, it still moved sideways 62 to 100 pt in one frame, opening and closing, so none of it is committed. Why the glide did not show in the app is not known. Dark was not measured.
- **Date pills: a click no longer selects them ([D-130](DECISIONS.md)).** The choices still open, and the caret goes to the end of the task's title, so typing never replaces a clicked date. A click between the pills and Left past them go there too, before `#task` where the line has it. Browser tested; the first safety review's findings are fixed and need its second look and a try in the app. Still open, as before with the keyboard: on an untagged Task with a date and no title, typing writes straight against the date (`- [ ] x📅 …`). Known and low, not being changed: typing over deliberately selected pills on a tagged task changes `#task`, and a tagged task with no title and a single space gives `x#task`.
- **Sidebar and note list:** unchanged. They move the pane's left edge, so a strip without grain still shows beside the page on the first frame of hiding. Another anchor was not tried.
- **Saved toolbar layouts:** none exist. The toolbar has never saved its layout (`autosavesConfiguration` is off), so the old inspector separator cannot come back.
- **Full-screen layout: fixed in an off-screen check.** The system's inspector separator stops following the edge when the inspector is not full height. The toolbar now uses its own, swapped for a plain space beside a closed inspector.
- **Not proven:** nothing was run in real full screen. The check applies the full-screen settings to a background window. The gray toolbar color in the owner's picture did not show up that way, and the item animation when the inspector toggles was not seen. A live look is needed.
- **Fixes (2026-12-26, not pushed):** the page no longer keeps a 32 pt covered top under a 52 pt toolbar (`measure.sh toolbar-covered`; the top edge self-test checks it too and has not been run since). A task's empty date, reminder, repeat and more buttons are readable (3.9:1 in light, 6:1 in dark). Not checked: the system's Increase Contrast setting and a blue (frontmost) row selection. The unchecked task circle is still faint (1.8:1 in light).
- **Checks (2026-12-25):** `measure.sh toolbar-line toolbar-inspector toolbar-fullscreen`, light and `--dark`. `toolbar-line` and `toolbar-fullscreen` pass. `toolbar-inspector` fails on the inspector's one-step text move and on the sidebar and note list. Logic tests (671), editor lint and tests (156) and the strict build pass.
- **Two self-test checks rewritten, not yet run** (they bring the window forward, so they wait for a time the owner picks): the top edge check now expects the page to run to the top with no separate band. The panel spacing check now ignores the editor's empty cursor buffers, which stand 2.08 pt above the letters; the panel itself was already 8 pt from the text. Run: `W1_ONLY="the top edge|floating panels"`.

## Mac 1.0 adds note-text sync · 2026-12-26

Claude Sonnet 5.6, on `claude/mac-check-tools-ed4d3d`. Docs only; no sync code.

- **Scope:** the Mac syncs note text through PSC, manually, as Android and Windows do ([D-133 addendum](DECISIONS.md#d-133-addendum--note-text-sync-joins-mac-10-2026-12-26-owner-decision-relayed-by-the-coordinator)). Attachment, `library.json`, look and pin sync wait for 1.1.
- **Order:** toolbar work, binder and book rename, Mac sync, note mentions (safety plan to the owner first), full checks.
- **Next:** the two self-test checks, at a time the owner gives.

## Mac work merged with main, Mac 1.0 scope recorded · 2026-12-25

Claude Sonnet 5.6, on `claude/mac-1-0-merge-9e730f`.

- **Done:** `origin/main` is merged into the Mac work. The Mac 1.0 list is [D-133](DECISIONS.md#d-133--mac-10-scope-and-order-of-work-2026-12-25-owner-approval-relayed-by-the-coordinator).
- **Tested:** core fmt, clippy and tests; editor lint, unit, build, browser suites and Android transport contract; Mac swift format lint, logic tests (670), build and self-test type check. The Mac format check failed on this work and passes after formatting.
- **Not run:** self-test, `measure.sh`, `xcodebuild test`, the app itself.
- **Next:** the draft PR waits for CI and an independent data-safety review. The toolbar and inspector fix on `claude/mac-check-tools-ed4d3d` follows.
- **Risk:** the toolbar is undecided. The owner confirmed the D-112 glass on 2026-12-23, after D-117 chose the system toolbar. The app uses the system toolbar.

## Mac: Tasks click lag, bold "All Notes", Tasks header · 2026-12-25

Claude Sonnet 5.6, on `claude/mac-check-tools-ed4d3d`. Not pushed. Dark, 300 sample tasks, median and worst in ms.

- **Click on a task:** 52.5 / 54.4 before, 10.3 / 14.4 after. Every update refilled all visible rows, every chip redrew, and each redraw built a new symbol image. Rows with an unchanged line are now left alone and symbol images are cached. Date words are redone at midnight and when the locale or time zone changes.
- **View switches:** Today, Upcoming and All now switch in about 11 to 13 (worst 72). Notes to Tasks 87 to 93 / 95 to 96 over two runs (110 / 132 before), Tasks to Notes 68 to 74 / 93 (80 / 101). Stalls of 50 to 60 ms remain on view switches, and the first one can take about 85. What remains on opening Tasks is SwiftUI and AppKit drawing the header, mostly outside our code.
- **Bold "All Notes":** a sidebar row the app selected itself could keep its bold lettering after the selection moved on. A row that is left is now built again. Binder and book rows are built separately and were not checked for the same fault.
- **Tasks header:** the task list started below the header, so the first heading had its own band. It now reaches the top, as the note list does.

The sidebar scenario checks the last two.

## Mac: task rows drawn with AppKit, folder deletion fixes · 2026-12-24

- **Done:** the Tasks list is now an `NSTableView` with AppKit cells (`TaskTable.swift`, `TaskCell.swift`, `TaskListLines.swift`). Only the new-task row and the date panel are SwiftUI. Four faults from the folder deletion review are fixed.
- **Safety check fixes:** the list's keys and Edit > Delete act only when the list itself has the keyboard. An open title belongs to its rename, so it follows its task when lines shift (`TaskRename.key`). A held key on a row's button presses once. A kept folder that had no notes no longer mentions Recently Deleted.
- **Tested:** logic tests (669 passed) and the strict build.
- **Not run:** the display was asleep. No in-app checks (`build-app.sh --test`), no `measure.sh` (Tasks, switch, scroll, task menu) and no pictures. The new list has never been seen on screen.
- **Next:** with the display awake, run those, compare Tasks speed with the table below, and try the list by hand with sample notes: swipes, right-click, keys, the date panel, VoiceOver. Also: keys on a focused row button, a held Space on a repeating task's check, and renaming while another app adds a line above (the cursor should stay in the title).
- **"All Notes" bold:** no cause found in the code. It has the same modifiers as the other rows and only differs in being the first one. Take the pictures with Tasks, Recently Deleted and a binder chosen at the next awake run.

## Mac: Tasks speed and "All Notes" bold, still open · 2026-12-24

- **Done:** a misplaced comment in `MeasureScenarios.swift`. No app code changed.
- **Not run:** the display was asleep, so there is no new profile, no window pictures and no measurements.
- **Tasks speed, from earlier runs the same day** (median / worst ms, one run each, about 20% noise). These are trial builds made before commit `3464cf6`:

  | Rows | Today to Upcoming | Upcoming to All |
  | --- | --- | --- |
  | Committed build | 129 / 180 | 78 / 137 |
  | Without the date, reminder, repeat and note line | 62 / 70 | 35 / 42 |
  | Without its buttons | 90 / 93 | 64 / 87 |
  | Plain text rows | 37 / 42 | 31 / 46 |

  The cost is inside the rows, mostly the line under the title (`TaskChips`). A table that still hosts these SwiftUI rows would keep that cost.
- **Next:** with the display awake, profile again, then draw the line under the title with standard AppKit controls. If Today to Upcoming still misses 50 ms, move the whole row to AppKit cells in an `NSTableView`, as `NoteTable.swift` does.
- **"All Notes" bold:** still bold with Recently Deleted, a binder, a book or Tasks chosen, in pictures taken before commit `b8402e3`. No code sets its weight. Cause not found, and no font weight was forced.

## Mac: delete a binder or book · 2026-12-24

Done (D-132): "Delete Binder…" and "Delete Book…" in the sidebar menu, the menu bar and the Delete key. Logic in `NotesModel` and `NoteStore.removeEmptyFolders`, tests in `FolderDeleteTests`.

How it behaves:
- One note that cannot be deleted stops the job. The folder and the rest stay.
- Colors, icons and order stay in `library.json`, so Undo and a later restore get them back. A new folder with the same name gets them too.
- A binder or book's role is removed from `roles.json` and remembered in this Mac's preferences, so a later restore brings it back on this Mac only.
- A later restore brings back the note's own folders. Empty nested folders come back with Undo only.

Next: independent safety review. Not accepted until it passes. Not checked by hand: the dialog, the menus, the Delete key and VoiceOver.

## Mac: Tasks lag · 2026-12-24

Clicking a task now meets the target. Changing Tasks views does not.

Causes found by profiling 7d6df8a:
- The list header was asked for its minimum size again and again, and each time measured both the view switch and its fallback menu. About a third of the busy time. Fixed: `ListBarAccessory` asks only for the content's size.
- Every row held four live menus and was rebuilt when the selection changed. Fixed: the buttons are plain and open a system menu on click, and a row is rebuilt only when something it shows changes.

Times in ms, median / worst, on the same Mac (load average 6 to 8, so expect about 20% noise):

| Action | 7d6df8a | Now | Target |
|---|---|---|---|
| Click a task | 62 / 68 | 40 / 43 | 50 / 100 (met) |
| All to Today | 60 / 67 | 16 / 23 | met |
| Today to Upcoming | 193 / 217 | 129 / 180 | missed |
| Upcoming to All | 152 / 183 | 78 / 137 | missed |
| Notes to Tasks | 139 / 177 | 128 / 136 | missed |
| First opening of Tasks | 515 | 415 | |

What is left is the cost of building each visible row in SwiftUI. In trials, rows of plain text switched in 13 to 37 ms (median), rows without the date line in 12 to 62 ms, and full rows in 14 to 141 ms. So the list itself is not the limit. Next options: draw the date line as one AppKit view inside the SwiftUI list, or move the list to `NSTableView`. Owner or coordinator decides.

The `task-draft` scenario fails in some runs ("New Task from Notes gives the new row the keyboard"), on 7d6df8a too (4 of 6 runs). Not investigated.

Not checked: VoiceOver by ear (the row's buttons are now buttons, not menu buttons), large text, the search scope row and the Deleted header after the header change.

## Ready tasks from the owner · 2026-12-24

The owner gave the go on 2026-12-24: R5 first, then R1 to R4. For R4, findings with pictures come first and nothing in the sidebar changes until the owner has seen them. Model: Claude Opus 5.6.

- [ ] **R1. Lag when opening Recently Deleted.** Owner report. Cause measured 2026-12-24, see "Mac: page switches". Still open. Look first at `NotesModel.showDeleted()`: it saves and leaves the open note, then `store.listDeleted()` reads the list on the main thread, and `arriving` in `Sidebar.swift` builds the new list during the fade. Measure each part with an empty list and with 200 deleted notes, coming from Notes and from Tasks. Done when the click responds at once and the fade is not cut short, with before and after times. The Tasks half of this report (every row builds five layouts and all its menus) is in the fix list already in progress.
- [x] **R2. Heading crossfade.** While scrolling, "Today" should fade into "Yesterday" (Notes, Tasks, Recently Deleted). Today the system pushes one heading out with the next, and nothing fades the words. Try it with standard parts only: no painted cover, fake blur or hidden layer. If it flickers or needs a workaround, show the owner both versions. Check slow, fast, stopping halfway, scrolling back up, and Reduce Motion.
- [x] **R3. Page switches that feel like the inspector's.** Both already use the same fade (`arriving`, `Tokens.swift`). In the inspector the tabs stay still, the glass slides, and the content is light. Do R1 and the Tasks speed fix first, then compare on screen. Change the fade only if a difference remains. Applies to Notes, Tasks, Recently Deleted and Today/Upcoming/All.
- [ ] **R4. Sidebar review.** Recent work covered hiding and showing, shortcuts, notebook colors and moves. The sidebar's own look has had no review. Check spacing, row height, icons, counts, selection, hover, headings, expanding and collapsing, drag feedback, empty state, keyboard and VoiceOver against the Mac's own sidebars, and look for arbitrary values and duplicated pieces. Bring findings with pictures to the owner before changing anything.
- [x] **R5. Checking tools.** `apps/macos/measure.sh` (see the [Mac README](../apps/macos/README.md#measure-and-photograph-the-app)) times page switches, saves frame sequences and tries task actions on sample notes, in the test build only. Every scenario ran with the display on and its pictures were checked (2026-12-24, app code of 25680d8). Found, not fixed: opening Tasks alternates between about 0.1 s and 1.5 to 4 s; some page changes show a blank or half-drawn page, then pop in. The Delete key did nothing on a chosen task then; on the current code it deletes it and Undo restores the file byte for byte (`task-delete`). Real clicks, swipes and the overall feel still need a look on screen.

Suggested order: R5, R1, R3, R2, then R4.

## Mac: page switches (R1, R3) · 2026-12-24

Measured with `measure.sh` in the test build, light mode, list width 300, sample notes, window behind other windows. Times are from the click to the new page, median and worst of 5 visits. Model: Claude Sonnet 5.6.

The cause of the lag: each switch rebuilt the whole list, and a task row is costly to build. The note list and, once shown, the task list now stay built (`page` and `refading` in `Tokens.swift`). The deleted list is still built each time.

| Switch | Before (ms) | After (ms) |
| --- | --- | --- |
| Notes to Tasks | 278 / 298 | 124 / 160 |
| Tasks to Notes | 132 / 156 | 110 / 145 |
| All to Today | 138 / 172 | 35 / 44 |
| Today to Upcoming | 158 / 159 | 167 / 176 |
| Upcoming to All | 202 / 209 | 135 / 152 |
| Tasks to Recently Deleted (empty) | 101 / 105 | 103 / 118 |
| Recently Deleted to Tasks | 256 / 271 | 131 / 136 |
| Notes to Recently Deleted (empty) | 23 / 84 | 96 / 108 |

- [ ] R1 is not finished to "responds at once". The first Tasks opening still takes about 0.4 s, views with new rows take 0.1 to 0.17 s, and Notes to Recently Deleted got slower. Saving the open note is about 30 ms of each departure and did not change.
- Why Notes to Recently Deleted got slower: the hidden Tasks list. In trial runs the switch took about 60 ms without keeping that list and 90 to 110 ms with it. Skipping its redraws made no difference, and the exact step inside the system's layout is unknown. Keeping it is what makes opening Tasks and returning from Recently Deleted faster, so it stays.
- [ ] Choice for the owner: building each task's date menus only when the pointer or selection is on the row should make Tasks views faster. Not tried.
- [x] R3: no change to the fade. Frame by frame, the inspector's tabs and the page switches both clear at once, keep the header still and fade the content in over about 0.13 s. The one difference is a slightly longer blank before page rows appear, which is layout time (R1).

Fixed after review: a half-typed new task with its date panel open was lost on leaving Tasks. It is now added once. The `task-draft` scenario checks this, and `hidden-keys` now also checks more keys and the arrow keys.

## Mac: heading crossfade tried (R2) · 2026-12-24

Kept today's behaviour; no code changed. Model: Claude Sonnet 5.6.

- On this Mac the headings do not push each other. The pinned heading stays still, the next one slides under the header bar, then the words swap.
- Fading the pinned heading in Notes only dimmed "Today" slightly for about one frame. The same idea in Tasks had no effect. A real crossfade needs a second, hidden copy of the heading, which the task ruled out.
- Recently Deleted has no section heading, so there is nothing to fade there.
- Checked only scrolling down in small steps. Fast scrolling, scrolling back up and Reduce Motion were not checked, since nothing was kept.
- Pictures of both versions and the trial code are on the owner's Mac in `~/Library/Application Support/Claude/side-session-notes/local_0df2bb81-b722-4227-9ee0-4bc322a050b0/r2-headings/`.

## Mac: sidebar fixes · 2026-12-24

From the review below. Model: Claude Sonnet 5.6. Logic tests (648) and the strict build pass. **Nothing here has been seen in a window:** the screen locked before the window checks could run.

- [ ] 2: File menu has Rename and Move To for the chosen binder or book; Return renames it.
- [ ] 4: every row shows its full name on hover; the minimum width went from 170 to 180 so "Recently Deleted" fits.
- [ ] 7: dragging notes onto Recently Deleted deletes the dragged ones, with the usual Undo. Folders are refused. The row lights with the same tint as the other drop rows, because a list row offers no system drop highlight here.
- [ ] 8: the "Evaluation library" text moved to the About window.
- [ ] 6: "All Notes" staying heavier is not looked at yet. The cause is unknown.
- To run with the screen unlocked: `./measure.sh switch-views switch-tasks switch-deleted task-click task-menu task-delete hidden-keys sidebar widths`. The `sidebar` scenario now also pictures a chosen place and tries both new menu commands.
- To try by hand: the drag, the hover names, Return, the About window.
- #1 (deleting a binder or book) waits for the owner's choice about its notes.

## Mac: sidebar review (R4) · 2026-12-24

Findings as reviewed; see "Mac: sidebar fixes" for what changed since. Model: Claude Sonnet 5.6. Sizes: S is under an hour of work, M is a few hours, L needs design first.

Pictures (test build, sample notes) are in `~/Library/Application Support/Claude/side-session-notes/local_0df2bb81-b722-4227-9ee0-4bc322a050b0/r4-sidebar/`: `widths.png` (left to right: one binder, closed, then open at 170, 190 and 260), `chosen.png` (a book, a binder, Recently Deleted chosen), `dark.png`.

| # | What is wrong | Suggested fix | Size |
|---|---|---|---|
| 1 | No binder or book can be deleted from the sidebar: its menu and the menu bar have no command for it. | Decide what deleting a binder does to its notes, then add the command. | L |
| 2 | Renaming and moving a binder or book are only in the right-click menu. No Return to rename, no menu bar command. | Add menu bar commands and Return to rename. | M |
| 3 | No counts on any row. Apple Notes shows a count beside each folder. | Owner choice. If yes, the system badge in secondary text. | M |
| 4 | Names cut off with no way to read them: at width 170, "Recently Deleted" and most nested names (`widths.png`, `dark.png`). | Show the full name on hover. Consider a minimum width that fits "Recently Deleted". | S |
| 5 | Nesting has no limit; Apple suggests two levels in a sidebar. Four levels leaves about seven letters at 170. | Keep nesting and add the hover name (4), or show deeper levels in the note list only. | S or L |
| 6 | "All Notes" stays in heavier text after another place is chosen (`chosen.png`). May be only how the picture was taken. | Check on screen first. | S |
| 7 | Dropping onto a row draws our own tint inside the row, not the Mac's row highlight. All Notes, Tasks and Recently Deleted take no drops, so a note cannot be dragged to the trash. | Use the system highlight if the list offers it. Let Recently Deleted accept a note. | M |
| 8 | The "Evaluation library" note always takes three or four lines at the bottom. Apple advises against important text there. | Remove it before release, or move it to About. | S |
| 9 | With no binders, the "Binders" heading has only a small + and no hint (read in code, not pictured). | A quiet "New Binder" row while there are none. | S |
| 10 | The book symbol on a solid card is very small and hard to make out ("Recipes", "Field notes"). The drawing uses bare numbers in `BookViews.swift`. | Larger symbol; name the proportions in `Tokens.swift`. | S |
| 11 | The two move sheets repeat the destination list. One shows folder icons for books and uses 12 pt padding; the other sheets use 16. | One shared list with `BookIcon`, one padding value. | M |

Matches the Mac as it is: row height (32 pt at the Medium sidebar size in System Settings, so it follows that setting), spacing, headings, the choice highlight, the disclosure triangles (open folders are remembered), and hiding or showing the sidebar.

Not checked: hover and drag while they happen (the window stays behind, so no pointer), icon accent color (grey because the window is not in front), a side-by-side with Finder or Mail, the other sidebar sizes, and VoiceOver. VoiceOver finds a list named "Sidebar" and a "New Binder or Book" button, but the rows cannot be read without running it; check that it says which rows are binders and which are books. Apple's guidance read: [Sidebars](https://developer.apple.com/design/human-interface-guidelines/sidebars). Apple Notes counts are from memory.

## Mac: Tasks list and heading fixes · 2026-12-24

Implemented on `mac/stab-editor`. Logic tests and the strict build pass. Checked in pictures of a window that was never shown, with made-up notes; not seen on screen. Model: Claude Sonnet 5.6.

- [ ] Tasks speed: row menus are built when they open, and each row lays out one line. Not enough: see "Mac: Tasks lag".
- [x] Dates, words and note names follow the shrink order (`TaskLineFit`); set and unset buttons look different.
- [x] Task rows, the new-task row included, are one height.
- [x] One line under headings in Tasks and Notes.
- [x] Times show no seconds.
- [x] A VoiceOver press chooses the row. Edit > Delete uses `onDeleteCommand`.
- [ ] To check on screen: opening and scrolling Tasks, lines under pinned headings, space around headings, Edit > Delete and the Delete key, a real click, and note chips with a changed 12/24-hour setting.
- [ ] Light mode: the list header stays white over the cream list. The split view's accessory bar has no color setting, so it was left. Its scroll edge style (macOS 26.1) is untried.

## Mac and editor: date chips in notes · 2026-12-24

Implemented on `mac/stab-editor`, not seen on screen. Clicking a task's date, reminder or repeat chip in a note opens the Tasks list's choices beside it (`chip` in [EDITOR_HOST.md](specs/EDITOR_HOST.md)), and right-click on a task line offers the same three. A repeat rule the Mac cannot follow gets no chips: the line stays as written.

- To check on screen: the menu beside each chip, right-click, the calendar panel and the caret after it closes, Return and Space on selected chips, and VoiceOver on a chip.
- A Quick Sticky does not change dates from a chip; it says to open the note in Commonplace.
- A chip on a line that reads the same as another line opens nothing and says so. Right-click on such a line offers no dates.
- While a find matches text under chips, that line shows as written, so hidden parts (such as `moved from`) are not replaced unseen.
- A copy of a note with the same id line is not pinned, and says so.
- Follow-up: pasting several lines at the end of a tagged or dated task's title puts the extra lines after the unindented lines that follow it (older behaviour, do not fix).

## Mac: pin any note, one heading line · 2026-12-24

Implemented on `mac/stab-library`, not seen on screen. A note without an id line gets one when it is pinned (`ensure_id` in [CORE_API.md](specs/CORE_API.md)); this changes the note's Modified date and keeps the earlier version in history. Decision: [D-131](DECISIONS.md). Notes and Tasks headings draw their line through `ListHeading.drawRule`.

- To check on screen: pinning an open note with unsaved typing, from swipe, right-click and menu; one line, not two, under each heading (also while it floats at the top), at the same width in Notes and Tasks.
- The pinning write still needs the Reviewer.

## Mac: owner feedback batch · 2026-12-23

Everything in this batch is **Implemented, awaiting visual verification**, including preset and note-change motion and the page width held while panels slide. Decisions: D-117 addendum and [D-128 to D-130](DECISIONS.md).

## Mac: Tasks list, owner feedback part B · 2026-12-23

Implemented on `mac/stabilization`, not seen on screen. Logic tests and the strict build pass. The Reviewer still has to check delete and add.

- Each task has one fixed row of date, reminder, repeat, More and note name. It shortens as the column narrows.
- Delete (D-126), adding without a question (D-127), swipes, sorting and Show Completed. The new-task row sits in the group of its date. Escape or a click on empty space deselects and keeps a typed task.
- Moving a repeating task earlier now asks when neither answer has a next date.
- To check on screen: rows at 240 pt, both swipes, the Delete key, a click on empty space, the sort menu, and arrow keys and clicks in the date panel. The panel no longer lets keys reach the list behind it, which may be why "Next" did not change.
- Uses the shared list heading (`ffb7bd8`, cherry-picked); Today, Upcoming and All fade with `.arriving`.
- Known limit: in a note with identical tasks, Delete refuses when the note's tasks differ from the list.
- Undo refuses when the nearest lines with words on them beside the task changed, or when a code block or comment has opened above the place since.
- Known behavior: a new task still goes to a remembered Tasks note that was archived (D-127).

## Mac: only this one, or all future · 2026-12-23

Moving a weekly, monthly or yearly task's date now asks ([D-125](DECISIONS.md)), from the chips, the Date menu and both date panels. Quick notes have no date editing. An independent safety review is still to come.

- To check on screen: the dialog after the date panel closes, Cancel, both answers, and Undo.
- After Only This One the row and menu say Weekly (or Monthly, Yearly) while the date is off that day.
- A reminder moves with the date. An occurrence moved earlier carries `moved from` its original day; rows and the panel do not show it, and the note shows it as written.
- Known limit: a last occurrence that carries `moved from` keeps those words in its completed line.
- Known limit: postponed past its next occurrence and then pulled back with Only This One, a task counts from the postponed day (4 → 13 → 5 January goes on to the 18th, skipping the 11th). The question shows that date. A reminder set in the same edit as the date would not keep the old distance; no screen does that today.
- Android ticks a repeating box like any other and never reads or rewrites the rule.

## Mac notebook colors · 2026-12-23

Colors in the sidebar, lists, All Notes titles (trial, `AppConfig.colorsTitlesByBook`) and the page: implemented, awaiting visual verification.

The open page gets its notebook's cover and band when the note's book has a pair; it is told again only when the note, the book or its color changes. A page colored by its notebook leaves the window, sidebar, list and toolbar plain. A book's list tint is one color per pair, so the list does not reload for nothing. Implemented, awaiting visual verification.

Book Info's Done now writes only the fields the person changed (`7162ddf`, with tests). Outstanding, both Low:
- A book moved or renamed while its Info sheet is open saves the change under the old path. Possible fix: Done refuses when the book is no longer there.
- A color stored as something other than text shows as Automatic, so clearing it means picking a color first, then Automatic.

Outstanding from the page-color review (none blocking):
- A message sent just as the page becomes ready can overtake a waiting `open`.
- The window may tint briefly when leaving a colored note.
- If the page does not answer, its color stays wrong until the next change or reopen.
- A conflict copy of a sticky may keep sticky paper until reopened.
- No tests for a folder move, a conflict copy or a change during an open. `FakeStore` puts conflict copies in the library root; core keeps them in the note's folder.

## Mac list header · 2026-12-23

- On macOS 26 the place, count and search are the list column's top accessory again (`ce7e733`); the note list, Tasks and Recently Deleted reach the window's top under it. Before 26 they stay a bar above the list.
- The list's place is kept as a distance under the header, read from the scroll view's inset (`198d4ee`).
- macOS before 26 keeps an empty first row (`Metric.listLead`) that scrolls with the list and cannot be selected. Tasks headings use `HeadingCount`.
- Status: Implemented, awaiting visual verification (one even surface light and dark, scrolling, pinned heading, gap, scroll memory, empty states, focus mode; macOS 14 and 15 not run).

## Mac repeat end day and known limits · 2026-12-23

A repeating task's end day now changes only when the person changes it: moving the due date or choosing another rule keeps it. Due after it, the task stays open and completing it is final (same rule for Tasks, the note's checkbox and the notification). The date panel's end-day picker was not seen on screen.

- The panel's "follows the due day until chosen" logic has no test.
- To check on screen: open a task already past its end day, move its due date both ways and save.
- Older behaviour: saving the date panel on a repeat with no due date makes it due today.

Known limits, all low:
- Undoing a tick or date on one of two identical tasks closes the other one's open rename.
- From 6f1732c: a paste in a very long, unusually laid out note can land among or just after a task's subtasks (Undo restores it); renumbering is skipped in lists of several MB; unfolding may need a second press; on a very slow machine, pasting right after a jump in a 1.2 MB note can still move the date to the next line.

## Mac Tasks list rework · 2026-12-23 · Model: Claude Sonnet 5.6

- Done ([D-124](DECISIONS.md)): rows open in place with system menus; one-subject date panel; new tasks typed into the list; delayed row movement; Completed section. Replaces the New Task panel and Show Completed described below.
- Known limits: a new task has no per-Mac alert switch; words typed but not added survive an ordinary quit (held once), not a forced one.
- Independent review said not ready; its nine findings are fixed (the panel and open row follow the task's exact line, renames live in the model, a tick waits for the row to settle, quit warns once per new words). Next: the reviewer rechecks, then the screen checks.
- Second recheck: a rename dropped during a quit holds it once and quotes the words; an unreadable note keeps its renames and open row; twins that cannot be told apart are not guessed. All tested. Open: after lines shift, an open date panel can jump or close and lose its choices, and a rename field can lose the keyboard (a known limit: it needs stable row identity, which is not being built). A rename dropped by the quit's own add holds it too, and the app's edit of one twin leaves the other open with its typed words.
- Tested: quit warnings, following a line, a second rename, a refused title, a repeat ticked twice and undone, quitting during an add. Read only: the panel, held keys, disabled chips, the field focus changes, the empty row after Return.
- The open row is not a List selection, so the system paints nothing behind it. A click, Up and Down open rows; Escape closes.
- Flaky under load, cause unproven: `aNoteThatIsOnlyOpenedAndClosedIsNeverTouched` failed once ("not listed", 8 cases, load average about 20) and passed on one rerun.
- Not verified on screen:
  - [ ] One click opens a row with no delay, pointer stays an arrow, no gray or accent fill behind the open row, focused or not.
  - [ ] Double-click on a title renames; on a closed row's date opens the date panel.
  - [ ] Chip menus, checkmarks and narrow-column wrapping.
  - [ ] Date panel: calendar, footer, position at the row and from the menu bar.
  - [ ] New row: focus, Return, click away, Escape, the two questions; hidden list column comes back.
  - [ ] Tick, wait, glide; Completed opens by keyboard and VoiceOver says expanded or collapsed.
  - [ ] After a click: Up, Down (scrolls, stops at the ends), Return, Space, D, R, Escape; also after a tick and after closing a panel.
  - [ ] Tab reaches the list (ring round it only while no row is open); chips and fields keep their focus rings.
  - [ ] Right-click acts on the row under the pointer; VoiceOver says the open row is selected and can open a row.
  - [ ] Reduce Motion; VoiceOver labels.

## Task command and Add to Tasks · 2026-12-23 · Model: Claude Sonnet 5.6

- Done (D-123): Task in "/", Insert and Command-K; Add to / Remove from Tasks in the menu bar and the right-click menu; Tasks symbol on undated lines; Mac symbols (Task `checklist`, Checklist `checkmark.square`). Messages: [EDITOR_HOST](specs/EDITOR_HOST.md).
- Safety review of ffe0fd4: M1, M2 and L1–L3 fixed; that fix commit still needs the reviewer. L2 is documented, not gated: on every host the box prefix leaves one space before a lone `#task`.
- Open: adding to an empty `- [ ]` with no space, then removing, leaves `- [ ] ` (Undo gives the exact text).
- Not verified on screen:
  - [ ] "/task" lists Task above Checklist, with the right symbols.
  - [ ] Task and Return behave as described; the title is typed before the symbol.
  - [ ] The symbol's size and colour in light and dark, and VoiceOver reads "Shows in Tasks".
  - [ ] The menu bar title follows the caret's line; the right-click item acts on the clicked line.
  - [ ] Command-K finds both commands.

Review follow-up: Redo keeps the caret in the title, two Returns leave a nested numbered Task, lines pasted into a dated Task leave its tag and date on it, and deleting a whole empty Task line works. Not verified on screen.

Worded dates (D-123, 2026-12-23): a task's dates stay in words while the caret is in its title. Also changes Android's date display, which shares this code. Not seen in the app window yet. Known limits, not fixed: in an empty Task, Backspace on a selected space and then typing gives `m#task`; plain text placed after a last subtask reads as part of it; Ctrl-K inside double-backtick code that contains a backtick.

Focus mode (2026-12-23): when the side columns leave, the editor holds the text width it had, so the web view may fill the window (paper grain) without re-wrapping. It lets go on leaving, once the page is that narrow again or has stopped resizing. Needs the Mac to widen the web view only after the flag changes. Not seen in the app window yet.

## Stabilization and tasks batch · 2026-12-23 · Model: Claude Sonnet 5.6

Branch `mac/stabilization`, local only; nothing pushed, nothing into main. Adds to the section below.

**Done.**
- New Task is a floating panel (title, due date and time, reminder, note). Tasks has Today, Upcoming and All (Inbox was removed: the owner could not tell what it was for); the task check is the editor's round check. Titles and dates are editable from the list; ticking offers Undo. The command palette and New Task share one motion.
- View Options and Add (New Task in Tasks) are native toolbar items at the trailing end of the list column. Recently Deleted has neither. With the list hidden only Add stays. This replaces the header placement in the section below.
- List headings are small and quiet, and draw no background unless pinned.
- The "/" command list is a rounded glass panel under the start of the typed text (D-122), not an arrowed popover: taller rows, a neutral gray highlight, shortcut at the trailing edge. It may run past the window's bottom to the screen's edge, keeps the side it opened on, and shows fewer rows when short. Known limit: with room for not even one row it hides while the page still offers the list.
- Mac Everyday note page: Archivo, warm paper in light and dark, still grain. Android unchanged. Left out: the 12 pt paragraph gap (it would make the typed line jump) and warm paper on custom looks saved from Everyday (it needs a new saved field and owner approval).
- Fixes: title letters typed while the `id:` line changes are kept; a pin that cannot move to a new id is retried and its message stays.

**Next.** Independent data-safety review (rename and date writes included), then the screen checks below.

**Known limits.**
- The gray band at the top of the list (option B): the header (place, count, search) is the column's top accessory again on macOS 26 (`ce7e733`), after a spell as part of the column. Seen on screen: the place, search, switch and list now share one colour, but the toolbar strip above the list column is still lighter with a hard edge at the toolbar's bottom (dark, All Notes and Tasks); its cause is open. Implemented, awaiting visual verification (All Notes and Tasks, light and dark; content below the toolbar, background up to the top edge). Tag `checkpoint/before-list-rebuild` marks the state before the list rebuild.
- If someone removes the sidebar button while customizing the toolbar, each visit to Recently Deleted can add a blank space until relaunch.
- A pin still owed to a new id is kept in memory only.
- A save landing between a rename's read and write makes a conflict copy.
- Renaming from the list resets the open note's editor undo history.
- Tasks opens on All. A new task without a date is saved to the remembered Tasks note, otherwise `Tasks.md`; undated tasks show in All under No Deadline.
- The core's check that an id is held elsewhere looks only at ids already in memory.
- Undo matches a line's text: if the ticked line is deleted and an identical completed line appears elsewhere in that note, Undo would reopen that one. No Undo is offered when the twin is already there.
- The alert choice Undo restores is kept in memory only.
- Keeping a refused title in its field while another is being renamed has no automated test (view code).

Nothing in this batch has been checked on screen. The independent safety re-check of a70cb2f is READY; its three Low points are fixed after it, with logic tests.

### Checklist: stabilization and tasks

“Verified” means a check that ran proves it. Screen observations from an earlier build do not count for code changed since.

| Item | Status |
|---|---|
| Tasks lists only scheduled or `#task` lines; ordinary checkboxes stay in their notes | Fixed and verified (logic tests) |
| New Task safety: refusals, taken names, renames, open blocks, “which note” rules | Fixed and verified (logic tests) |
| Reminder alerts after delete, restore, rename and reuse of a file | Fixed and verified (logic tests) |
| Complete’s notice says what happened | Fixed and verified (logic tests) |
| Tasks list follows every write; a leftover row changes nothing and says why | Fixed and verified (logic tests) |
| Rename a task from the list: only the words of one proven line change | Fixed and verified (logic tests); independent review outstanding |
| A late or repeated Complete never changes the wrong item; repeats advance the same way from note, list and alert (D-116) | Fixed and verified (logic and editor tests) |
| Ticking any task offers Undo | Fixed and verified (logic tests) |
| Title letters and pins when the `id:` line changes | Fixed and verified (logic tests) |
| Folder move and rename safety, saved order, labels under another spelling | Fixed and verified (logic tests); independent review outstanding |
| Links keep their place through later changes; `#task` added on clearing a date | Fixed and verified (editor tests) |
| Link form’s Open button and hover fixes | Implemented, awaiting visual verification |
| Previewed or chosen font kept on quit and note switch | Implemented, awaiting visual verification (no automated test) |
| Native toolbar material (D-117) | Implemented, awaiting visual verification |
| View Options and Add in the toolbar (D-120) | Implemented, awaiting visual verification (placement rule has logic tests) |
| Small, quiet list headings; Tasks headings match | Implemented, awaiting visual verification |
| Sliding glass switch (D-109 addendum), 30 pt track in all four places, text tabs sized to their labels (Tasks fits a 240 pt column; the pop-up menu only when text is enlarged): inspector tabs, Tasks views (pop-up menu when narrow), search scope, search matching; slides on click and drag, one choice on release, glass follows the model when a choice is late or refused, arrows and one Tab stop, VoiceOver, Reduce Motion, Increase Contrast, right-to-left; fits the 270 pt inspector and the popover | Implemented, awaiting visual verification (position maths has logic tests) |
| "/" list as glass panel (D-122): placement under the "/" (past the window's bottom to the screen edge, above when no room, side kept while typing, fewer rows when neither side fits, never over the typed line), height follows matches, neutral highlight, Increase Contrast highlight, hover moves the highlight in the non-key panel, first click chooses, closes on scroll, window blur, close and note change; light, dark, Reduce Motion and Quick Sticky at its smallest size | Implemented, awaiting visual verification (no automated test of placement) |
| Window: Saved icon spacing, word count, palette shadow, clipping and resize | Implemented, awaiting visual verification |
| A notice that never leaves | Outstanding: not reproduced, left unchanged |
| Section and pane motion; palette and New Task motion; Reduce Motion | Implemented, awaiting visual verification |
| Inspector: permanent tabs, Search spacing, narrow popover | Implemented, awaiting visual verification (inspector rules have logic tests; the self-test assertion has never run) |
| Appearance: Find a Font, preview revert, width animation, resets, style picker | Implemented, awaiting visual verification |
| New Task panel: layout, focus, Return, Command-Return, Escape | Implemented, awaiting visual verification |
| Four task views, click to rename or re-date, list keys, VoiceOver, scroll place | Implemented, awaiting visual verification |
| Add menu, binder and book menus, folder drag, location in search rows | Implemented, awaiting visual verification |
| Everyday page: Archivo, warm paper, grain | Implemented, awaiting visual verification |
| Fullscreen, dark, Increase Contrast, Reduce Transparency, large text | Implemented, awaiting visual verification |
| Gray band at the top of the list | Tried without `.soft` edge style, awaiting visual verification |
| Alert wiring to notices, New Task “which note” sheet, macOS notification delivery | Outstanding: not tested |
| 12 pt paragraph gap on Everyday | Blocked by a specific decision: a way that does not move the typed line |
| Warm paper on custom looks saved from Everyday | Blocked by a specific decision: a new saved field needs owner approval |
| Tagging an existing checkbox from inside the editor | Blocked by a specific decision: bridge change not approved |
| Independent data-safety review | Outstanding |
| App launch, self-test, editor browser suites, Android build, CI | Outstanding: not run |

## Stabilization batch · combined · 2026-12-22 · Model: Claude Sonnet 5.6

Branch `mac/stabilization`: `mac/stab-window-tasks`, `mac/stab-editor` and `mac/stab-library` merged. Local only; nothing pushed, nothing into main.

**Done.**
- Window and tasks: system toolbar (D-117), no extra window motion on content changes, inspector popover when narrow, undated `#task` and New Task (D-119), reminder safety fixes.
- Review fixes: snoozes and choices follow a renamed note; New Task asks which note when two could be meant; Complete says what really happened; clearing a last date in an open note keeps the task with `#task` (owner approved).
- Library: folder move and rename, saved order, binder color (D-118), one Add menu.
- Folder move fixes: a kept move record is finished before something is made at its folders; finishing with both folders there asks first; a taken name ignores capitals; a capitals-only rename never takes another folder’s labels.
- Editor: link form and hover fixes.
- Folder labels stored under another capitalization follow the folder when it moves or is renamed (limits in D-118).
- Font list: a previewed font that autosave had already taken is now saved when chosen; a font is never put back into another note; choosing ends the preview at once.
- Combined: one Add (+) menu (New Note, New Sticky, New Task) in the window toolbar (D-120), Tasks view included; the same commands in the File menu, greyed only when no library is open. An open Tasks view reloads after a folder move.

**Next.** Independent data-safety review of the combined branch, then the visual and device checks below.

**Risks and not verified.**
- Nothing in this combined branch was run on screen: Add menu (header and toolbar), New Task sheet, narrow inspector, fullscreen, Reduce Transparency, dark appearance, folder drag and menus, link form.
- The self-test was type-checked, not run.
- The font list changes (switching notes or quitting with it open or closing) have no automated test: they are in the window code.
- Not tested: how reminder alerts are wired to their notices, the New Task “which note” sheet, and macOS notification delivery.
- Clearing a last date in an open note: the editor change (`mac/stab-editor`) is merged.
- After New Task asks which note and the person picks the earlier one, it asks again each time while both exist.
- A note with no `id:` in its file can still lose snoozes and device alert choices when it is renamed or moved outside the app, which gives it a new id.

## Batch 2 · ungated work · 2026-12-21 · Model: Claude Sonnet 5.6

Branch `mac/batch-2-books-stickies-tasks`, from `a7cfb81`, in `/private/tmp/commonplace-batch-2`. Local commits only.

**Done.**
- A click on a slash list row chooses it.
- Searching inside a place offers "In <place> | All Notes".
- Back and Forward after a deliberate jump (View menu; a Back button beside the list title).
- A binder lists its binders and books above its notes. New Binder and New Book from the Binders heading; an empty library also offers New Binder. A name already in use is refused.
- Grouped lists already distinguish same-named places; no change.
- Storage and reminder contracts: [approved](specs/CORE_API.md#batch-2-additions-approved-d-114) ([D-114](DECISIONS.md)). [Quick Sticky draft safety](specs/LIBRARY_UI.md).

**Review corrections.** Note commands act only on what is in view (selected rows from the list; nothing from the sidebar, search field or a binder row; the open note from the note and its ellipsis). A selected binder row survives refreshes and Back returns to it, with search text and scroll. Back returns to Recently Deleted. A book title menu has Show in Binder or Show in Library. New Binder and New Book use one sheet that shows the destination and can name a new binder. Binder and book rows have a context menu; New Binder is in the File menu.

**Books, rest (built, unverified in the app).** Symbols, Automatic or six Wada inks, New Book preview, Book Info (title, sidebar and row menus), ink and symbol in sidebar, rows, location lines, header and pickers, New Note Here, and New Note inside the binder or book on screen. Sheet cleanups done.

**Sticky notes (built, unverified in the app).** New Sticky (the arrow beside New Note, File menu, command search), Make Sticky and Convert to Note with Undo, six Wada papers in the row menu, Note Options and Note Info, tinted rows with a paper symbol, an untitled sticky named by its text, and View Options › Show (all, notes, stickies) with a Clear Filter way out. Only `.commonplace/library.json` changes; notes are never rewritten.
Paper on the page ([D-116](DECISIONS.md), built, never run): the open sticky and Quick Sticky are tinted and show the folded-paper mark; a sticky with no chosen color follows the fixed writing palette it inherits; Use Inherited is offered. Existing stickies keep a chosen color; ones without a choice now show the inherited color where a fixed scheme applies, otherwise Pale Lemon Yellow as before. D-043's stable automatic color is not available. A scheme change shows when the page saves its looks. An inherited color outside the six papers appears only under Any Color.
Limits: filter is not remembered after a restart; type and color stay on one device.
Check in the app: row tint in light, dark and increased contrast; the two header buttons at narrow width; New Sticky puts the cursor in the text; S12.

**Quick Sticky (built, never run).** [Design and limits](specs/LIBRARY_UI.md#mac-quick-sticky-built-never-run). Window (`App/QuickSticky.swift`), shortcut recorder, File › Quick Sticky and Unfinished Quick Stickies, Float on Top, Done, Open in Commonplace; rules in `Notes/QuickSession.swift` with tests. All of Q1–Q7 and Q2a is unverified on screen; Q6 concurrent editing stays off until independent review.

**Tasks (built, unverified in the app).** Tasks in the sidebar lists every checkbox by Overdue, Today, Upcoming and No Deadline, with source note and search; Show Completed and Past Reminders are in View Options. A row opens its note at the line; its box checks or unchecks it (the note opens, only the box changes, then it saves). Due dates, "(due 17:00)", reminders and repeats are read. The three checkbox messages are approved and in [EDITOR_HOST](specs/EDITOR_HOST.md#batch-2-checkbox-messages-approved-2026-12-21-d-114); **commits `b79128f` and `a961e5c` need independent review**. The coordinator reviewed `b79128f` and `36b729d` (source and tests only, ran nothing), accepted the design and asked for six fixes, now made. That is not the independent review of storage and drafts, still required before merge. Known behavior: checking a task from the list opens its note, so the open note changes (one save path).

**Reminders on this Mac (built, never run).** Settings › Notifications: Allow (off by default), Show task content (off), sound. Waiting notifications are rebuilt from the lines and store only the note id; Complete and Snooze match the line first and otherwise open the note. Last review corrections (from reading the code, nothing run): combined rebuilds, the device choice kept in step, Quick Sticky return app, stuck drafts, one-time rename and silent editor, shortcut wording. Limit: a line the app rewrote but could not save yet loses its device choice.

**Writing dates (on, never run; [D-115](DECISIONS.md#d-115--task-scheduling-needs-no-obsidian-trial-2026-12-21-owner-decision)).** Set Due Date and Set Reminder (row menu, File menu), their sheet, the default reminder time and checking a repeating box from the list. A monthly repeat from the 29th to 31st keeps its day ("every month on the last" and "on the Nth"). A line with a repeat the app cannot follow keeps its dates and has no scheduling commands. Save is off for a new or moved reminder whose time has passed; an old one can stay. Cases: `fixtures/tasks/lines.json`.

**Repeats ([D-116](DECISIONS.md), built, never run).** Ends: Never or On Date. A yearly repeat from 29 February works. Checking a repeating box in the note, the Tasks list or a notification advances it the same way, with Undo. Refused with a notice: a repeat the app cannot follow, or several repeating boxes at once.

**Task limits.** Completing a repeat in Quick Sticky has no notice with Undo (the editor's own Undo applies) and does not carry over this Mac's alert choice. Complete from a notification changes the note shown in the window. The original time zone is not shown. Snooze buttons name the choice, not the new time. An unsigned build may be refused notification permission. Every note is read when the list is first opened and, with reminders on, on each sync; a change outside the app shows when the app is next active. A task change the editor answers after the app has stopped waiting is applied with no app Undo (the editor's Undo works). Completing a repeat while its note changed outside advances the line in the conflict copy only; the original task stays open, so both notes hold the series.

**Quick Sticky known limits.** An unwritable drafts folder with a taken title says "not saved anywhere yet" although the text is in the note. A draft that cannot be removed is offered again after relaunch. A page process that ends loses typing not yet taken, and says so. Completing a repeat during a save conflict can leave both notes alerting until one is resolved. If typing never settles, a quit waits once (and brings Quick Sticky forward only if it was typing); a second quit goes ahead and can miss the last words. The wait ends when each editor that was typing has since saved with nothing outstanding, not on a timer. A Quick Sticky page that stays silent blocks its own note in the main window until it answers, ends or the app restarts; its text stays in the window.

**Correction pass (built from source, never run). Model: Claude Sonnet 5.6.**
- Saving and commands: quit saves Quick Sticky then the main editor in up to three passes (`AppConfig.quitPasses`), waits once if typing never settles, and a second quit goes ahead. A Quick Sticky page that ends with untaken typing says so. The main editor will not open a note Quick Sticky still holds typing for; the refusal says why (never "not lost" unless it is kept), and Back and Forward then change nothing, history included. The command palette keeps its target and checks it again before running; a new menu command that acts on notes needs `usesTarget = true`. `roles.json` is re-read after leaving and never written through a linked `.commonplace`. Unknown sticky kinds are kept: making one a sticky or converting it back is refused. Set Due Date and Set Reminder act on the open note only and use the palette's fixed target.
- Tasks and reminders: completion requests carry an id and a late, unnamed or id-less one changes nothing; a note that cannot be read keeps its waiting and shown alerts, found by its path (alerts carry a digest of it, never the path), while everything else is cleaned up; with task content hidden a kept waiting alert is reworded, and with Allow off it stays only if chosen on for this device; device choices and snoozes are forgotten only after a complete read; a click or button on an unread note's alert changes nothing, opens no other note and says the note can't be read; more than 64 alerts refill while the app is open; identical lines keep separate alerts that only open the note; task dates read in words off the caret line; Set Due Date and Set Reminder start in their own section; the formatting bar stays away from the right-click menu.
- Books and List: book symbols that still read as books, identity in group headings, Move a Note Here, Open Existing Book, Show in Book on the created notice (clears search and filters; Back restores them), Back and Forward on Control-Command-Left and Right.
- Site symbols: GitHub and Figma only; the others keep the globe, with reasons in `editor/src/site-icons.mjs`.
- Limits still open: `roles.json` has no compare-before-write; a folder renamed outside the app leaves a stale book entry; later alerts refill only while the app is open; one unreadable note still locks the per-device alert choice for every task; a note both renamed outside the app and unreadable loses its waiting alert until it reads; an unread note's already shown alert is not reworded; identical lines are review-only; an edited line is a new alert identity.
- Checks: 78 focused Swift tests on the saving fixes and 191 on the books work (each on its own branch, as reported); on the combined code at `68d3f4e`, editor lint and 115 editor tests passing; app and tests type checked as one module before that last merge. After the skipped-note and worded-date fixes: 16 focused Swift tests in 3 suites (reminder cleanup, task requests, schedule), editor lint, 116 editor tests and the one-module type check passed. On the merged code at `7d9eeeb`: 244 focused Swift tests in 25 suites and the one-module type check (app with and without `SELF_TEST`, tests) passed; editor files unchanged since the 116 tests. After the path-based alert cleanup: 251 focused Swift tests in 25 suites and the same type check passed. After alerts were also acted on by path: 45 reminder, task and schedule tests in 5 suites and the type check passed. The editor build had failed on a hand-added notice, now in `editor/assets/licenses/`; `npm run build` (Mac and Android variants), lint and 116 editor tests passed. No self-test in `Checks.swift` relies on the old Set Due Date or Set Reminder availability. Then `build-app.sh` with its real flags (warnings are errors, optimised) and a `-D SELF_TEST` compile with the same flags both succeeded after one unused-variable fix, and the 45 reminder, task and schedule tests passed again. Not run: app launch, self-test, full Swift suite, editor browser suites, Android build, CI, real notifications, anything on screen.

**New Binder/Book limit.** Cancel while Create is running does not stop it.

**Safety review fixes (1a6a524).** Quick Sticky tracks whether its draft is on disk and keeps the window when the text is nowhere else; a quit waits once for each new problem, the main editor's and Quick Sticky's told separately; untaken typing keeps the window or schedules another save; a refused title and a restart no longer make a second note; typing during the closing save is taken; a damaged `library.json` is never started over and never stops the lists; a marker with a variation selector reads the same in app and editor; old daily and weekly repeats advance at once. Looks file: bytes that are not text still read as empty, and the replaced file is kept under `State/recovered/looks`. The App/QuickSticky window behavior itself is untested.

**Final List review (by reading the code).** Fixed: New Note while Tasks was on screen made a note the list did not show; Tasks offered compose and kept its own switch row; a binder's menu had no New Sticky. Since then, a new note the list hides offers Show in Book or Show in Binder, and an empty book offers "Move a Note Here…".

**Sticky color filter (S7, built, unverified).** View Options › Color inside Stickies Only, with an Any Color way out. Not remembered after a restart.

**Dates (built, unverified in the app).** Sort by Created (offered once a note has a date) in both directions, date and other grouping, a Date Unknown group at the end, Created and Last Edited in Note Info. Search stays in Last Edited order. Notes made before this have no Created date and none is invented; a sync or restore that rewrites a file resets Last Edited.

**Limits.** No rename, move or removal of a filled book or binder. Symbols are the motif alone, not a motif on a book. `library.json` is not synced. Item 9 from Batch 1: no new lead.

**Not done.** The List review followed the coordinator's "addendum section 4" list and the control placement map.

**Checks run.** Before the correction pass: core `fmt`, `clippy` and tests; editor lint and 108 editor tests; type check of app and tests; 264 logic tests in 25 suites, all passing. Correction pass checks are listed above. Not run: the app, its self-test, Android build, the editor browser suites, the full test suite, CI.

**Combined deferred checks, Batch 1 and 2** (all required before merge).
- [ ] App build, full Swift tests, self-test (its title-ordering loop now meets the new ordering rules), editor browser suites, format lint, CI.
- [ ] List trial with 8 and 80 invented notes: scan speed, row heights, density, dates on and off.
- [ ] Sidebar drop: one full-row highlight, hover-open, refused drops.
- [ ] Selection bar and slash list at first and last line, both side columns open, narrow window, momentum scroll, Reduce Motion; click a slash row.
- [ ] Links setting: each default on paste and Replace with Link; click elsewhere closes the slash list; no tooltip over the paste chooser.
- [ ] Pinned header gap and inspector field edge measured on screen.
- [ ] Child rows: click, Return, arrow keys, VoiceOver label, large text, dark; a modified click only selects.
- [ ] New Binder and New Book: empty library, taken name, unreadable `roles.json`, Back afterwards.
- [ ] Back and Forward and the search scope picker in a narrow list.
- [ ] Delete, Pin, Move, Rename with a binder row, an empty list, the sidebar, the search field, the editor and its ellipsis, each with an unrelated note open.
- [ ] Back from a book with the sidebar hidden: row, search text, scroll. Back to Recently Deleted.
- [ ] New sheet: with the sidebar hidden, New Binder from the picker, taken name keeps what was typed, Escape, large text, VoiceOver.
- [ ] Book title menu and binder row menu: keyboard, VoiceOver, long names.
- [ ] Independent review and the safety tests: filing, roles writes, library file, Quick Sticky drafts, task line writing, repeats and reminders (including turning scheduling on).
- [ ] Independent review of D-116: the `complete` request, the relaxed box rule, Undo, end dates, and paper storage.
- [ ] Repeats: check a repeating box in the note, the list and an alert; Undo each; last occurrence before an end date; an unfollowable repeat; several at once.
- [ ] Sticky paper: six papers, light, dark, Increase Contrast; Use Inherited; change the scheme while open (caret, scroll, Undo stay); Convert to Note; Quick Sticky; window chrome stays plain; title mark position.
- [ ] Paste chooser: both choices, Escape, click away, note switch, one Undo, VoiceOver.
- [ ] Link: click, drag, right-click, menu order, edit form at large text, text display menu.
- [ ] Site symbols: GitHub and Figma black in light, white in dark, untinted on a sticky; other links keep the globe.
- [ ] Sidebar selection with `.tag` on `DisclosureGroup`: a binder with children is selectable and its children keep their own tags.
- [ ] Scroll position across places, searches, a cleared search and a new note made while scrolled down.
- [ ] Slash list after typing with an input method (no automated test covers composing).
- [ ] Checkbox fade and struck selection, light and dark; keyboard and VoiceOver throughout.
- [ ] Android build against the new core.
- [ ] Quick Sticky: record a shortcut (also one another app uses: both may react); press the current one while recording; invoke from another app, then from inside Commonplace, then close; rename the note elsewhere and keep typing; a silent or reloaded editor on close; press it from another app and in full screen; nothing typed leaves no note; type, Done, back to the other app; a title, a taken title; Float on Top; each color; Escape and close keep the text; quit and relaunch with unsaved text; Open in Commonplace; open the same note in the main window; editor commands stay in the small window; keyboard, VoiceOver, large text, dark.
- [ ] Books: symbols and inks in light, dark and increased contrast; Book Info; New Note Here; New Note inside a book.
- [ ] Sort by Created both ways; Date Unknown group; Note Info dates.
- [ ] Tasks: groups, View Options switches, search, empty states, opening a task, Back, New Note from Tasks, keyboard and VoiceOver on rows. Checking a box opens that note; a quick double click changes it once.
- [ ] Reminders: permission allowed and refused; content hidden by default; "Alert on this device" On, Off, back to Device Default and after completing a repeat; an alert while the app is closed; Open, Complete, each Snooze; a line changed or duplicated after scheduling; a repeating task completed twice from one alert; quit and relaunch; the same task on two devices.
- [ ] Set Due Date and Set Reminder: Save, Escape, Today/Tomorrow/Next Week, repeat preview, a time skipped or repeated by daylight saving.
- [ ] Sticky color filter, with search; New Sticky Here from a binder.
- [ ] From Tasks: open a task, see its line marked, check and uncheck it, Undo once; try two identical lines and a note edited since the list was read.
- [ ] Quit while typing in either editor and in both; a second quit; a Quick Sticky page that dies with untaken typing; opening a note Quick Sticky still holds.
- [ ] Command palette: change selection, rename or delete the target while it is open. A linked `.commonplace`; `roles.json` changed outside; an unknown sticky kind.
- [ ] Worded task dates: inline and wrapped, completed, caret and selection on the line, copy, Undo, VoiceOver, large text, dark, Find, Android and Windows pages.
- [ ] Schedule popover focus; right-click menu without the formatting bar; long press on Android still shows it.
- [ ] More than 64 alerts; identical lines; an unreadable or non-text note (its reminders kept, others still cancelled, device choice locked).
- [ ] Book symbols and heading identity; Move a Note Here; Open Existing Book; Show in Book then Back; Control-Command-arrows.

## Batch 1 · Mac List and writing · started 2026-12-21

Branch `mac/batch-1-list-and-writing`, from `main` (`08ed61b`), in `/private/tmp/commonplace-batch-1`. The owner approved Batch 1 and its design recommendations. One coordinator reviews; one session implements.

- **A, Mac List.** L1–L3, L5, L6, L21–L27, and L10–L20 only where they concern existing workflows.
- **B, Writing.** E1–E14 and E18, within the current editor contract.
- **E19 (default link display).** Added after the owner approved one editor message for it ([D-113](DECISIONS.md)).
- **Out.** Books, stickies, tasks, Canvas, PSC, website icon retrieval, and recovery MR1–MR3 (paused).
- **Not built.** No app build, app run, walkthrough, push or PR in this batch. Those checks are deferred to the integration pass and stay required before merge.

### Result · Model: Claude Sonnet 5.6

**Done.** A: L1–L3, L5, L6, L10, L12–L18, L21, L23–L26. B: E1–E6, E11, E12, E14, E18, E19 (code paths). Partly: L22, E7–E10, E13.

**Limitations.**
- L: no "New Binder" command, so an empty library offers New Note only; an empty book says "Move a note here with Move To."; no Created sort (notes carry no creation date); no Back button (no return history); the excerpt is only the core's preview (L22); no attachment label; error notices still time out; the Pinned header gap (L2) and the inspector field edge are unchanged and unchecked. L4, L7–L9, L11, L19, L20 are out of scope.
- E7: not checked whether WebKit selects the clicked word on a right-click.
- E8: touch and Android keep the modifier click.
- E9, E13: no Clean Link (needs agreed removal rules). A repeated site name is removed from a pasted title only at its ends and only when it matches the address. The link form's Text Display menu does not mark the default.
- E10: the selection bar now shows a mixed style as a dash, not as On. Its groups are otherwise unchanged.
- Held or deferred: E15–E17.

**Review corrections.** Scroll position (new places start at the top, searches are not remembered, a newly opened note stays in view), only changed rows redraw, slash list position through composing, pasted links use the Title form (rules now in `Sources/Notes/LinkText.swift`), Include Nested Notes always in the menu and offered in an empty binder, spec wording and small cleanups.

**Regression addendum** (checked against the source; nothing was run on screen).

| # | Report | Result |
| --- | --- | --- |
| 1 | Find a Font placeholder | Already handled (`SearchField.swift`) |
| 2 | Column width animates | Already handled (`editor.mjs` `glideColumn`, `writing.css` `--column`) |
| 3 | Width and spacing reset arrows | **Fixed:** they compared with the style's default, not an inherited choice |
| 4 | Saved label spacing, list shown and hidden | Same toolbar items in both; visual check |
| 5 | Show Word Count | Already wired (`refreshCount`); it also needs an open note and a wide enough window |
| 6 | Full-window toolbar strip | Superseded by D-117: the system toolbar is used and `ToolbarGlass` is gone |
| 7 | Square shadow behind the command palette | Already handled (`CommandSearch.swift`) |
| 8 | View Options button | Same native button as New Note (`ListActionButton`); visual check |
| 9 | Appearance controls stop responding | **Cause not found.** Ruled out in source: the slider's stop tracking and the one-at-a-time style queue |
| 10 | Inspector tabs during Find | Already handled (`Inspector.swift`) |
| 11 | Find spacing under the divider | Uses the same inset as Outline; visual check against Appearance and Info |
| 12 | Temporary messages | Already handled (`Notice.swift`); "Not saved" and conflict stay in the toolbar. One-off errors still time out |
| 13 | Inline and slash menus anchored | Already handled (`Floating.swift`, `slash.mjs` `move`); visual check |
| 14 | Right-click and formatting menus together | Selection bar was handled; **fixed** for the slash list |

**Site icons.** The owner approved the download. Bundled from Simple Icons 16.41.0: GitHub and Figma, the two whose published rules allow linking with the logo. Drawn in black (white in dark); every other link keeps the globe; the invented evaluation icon is gone. Left out: Apple and Discord (need permission); Google (colour only); Spotify (at least 21 px); Wikipedia (rules cover websites, not apps); Instagram (unclear); GitLab, YouTube, Reddit, X, Medium, Stack Overflow and Notion (rules could not be read); LinkedIn (not in the release). GitHub also limits the mark on its own to places where the brand is clear; a link to GitHub was read as such. Unverified: the look on screen, light and dark; the browser and app checks for it were edited but not run.

**Left for Batch 2 or later.** New Binder and book creation, Back, sort by creation date, Clean Link.

**Tests.** Ran: `npm test` (94 pass), `npm run lint`, a Swift type check of the app, the Notes module and the tests, `git diff --check`. Not run: `apps/macos/Tests` (type-checked only). No test covers the paste chooser, click-to-open, tooltip, tools placement, `LinkForm` or the Links setting, which need a browser or the app.

**Deferred verification.** In the combined checklist under Batch 2 above.

## Design decisions from main · 2026-12-23

**Design decisions brought into main · 23 December 2026 · Model: Claude Opus 5.6.** Documents only.

- Done: the desk, sticky, notebook color, naming, link, task, typeface and paper decisions from several sessions are now in [the decision log](DECISIONS.md) and the design guides. Proposals and drafts keep their labels.
- Settled: the Mac toolbar keeps its translucent glass ([D-112](DECISIONS.md#d-112--the-editor-toolbar-is-translucent-glass-2026-12-21-owner-request)). The desktop guide now says the same. The app on the Mac branch still uses the system toolbar (D-117).
- Risks: nothing here is built, and no entry authorizes implementation unless it says so. The linked design canvas is private.

**Visual direction B chosen · 22 December 2026 · Model: Claude Opus 5.6.** An open book colors its list and page. [The guidance](LIST_AND_CANVAS.md#notebook-color-on-the-page) covers proposed values, checks and open questions. The Mac book screens are drawn (empty book, long titles, narrow windows, New Book and Book Info), and four choices from them are approved. The Android and Windows versions are not drawn. No implementation is authorized.

## Mac List trial research · Model: GPT-6.3 Astra

Model: GPT-6 · [Hybrid storage C](DECISIONS.md#d-010-addendum--hybrid-storage-for-list) approved for Batch 2. [Sequencing](DEVELOPMENT_PLAN.md#batch-2-storage-and-sequencing) records the remaining format and safety review. Batch 1 was at local a1b681b when checked. Recheck before branching. No build or dispatch in this pass.

Model: GPT-6 · [T11](DESIGN_DIRECTION.md#task-and-reminder-trial) covers approved daily, weekly, monthly and yearly recurrence. Late completion, month-end and end-date behavior remain proposals.

Model: GPT-6 · [Notification actions B](DESIGN_DIRECTION.md#task-and-reminder-trial) approved. Open Note, Complete and Snooze are covered by T9b. Device scope and snooze presets remain proposals. Direct completion needs independent safety review.

Model: GPT-6 · [Per-device reminder preferences](DESIGN_DIRECTION.md#task-and-reminder-trial) approved with local exceptions. T9a covers phone-only delivery and offline sync. Initial defaults, portable storage and PSC reconciliation remain open.

Model: GPT-6 · [Schedule option C](DESIGN_DIRECTION.md#task-and-reminder-trial) approved. One popover with quick dates and independent sections. T2b checks that changing one date preserves the other.

Model: GPT-6 · [Task layout C](DESIGN_DIRECTION.md#task-and-reminder-trial) approved for notes. T2a covers adaptive placement. Reminder delivery, storage and PSC remain separate decisions.

Model: GPT-6 · [Quick Sticky option A](LIST_AND_CANVAS.md#quick-sticky-on-mac) approved. The control map supersedes the earlier More menu suggestion. Q2a covers compact layout and tint continuity. Independent draft safety review still required.

Model: GPT-6 · Batch 2 [sticky editor](LIST_AND_CANVAS.md#sticky-notes-in-list) approved for subtle Wada paper tint. S5a covers the proposed inheritance and Automatic behavior. No build or implementation.

Model: GPT-6 · Batch 2 [book personalization](LIST_AND_CANVAS.md#notebook-symbol-and-color) approved for curated symbols and independent Wada colors. Picker details and small-size treatment are proposals. Storage remains open. No coding or builds.

Model: GPT-6 · [Batch 1](DEVELOPMENT_PLAN.md#assignment-briefs-for-the-coordinator) approved for local work. Opus coordinates, Sonnet codes. [E15–E18](WRITING_EXPERIENCE_RESEARCH.md#link-display-and-offline-icons) now cover bundled monochrome icons, with GitHub first. No favicon downloads or persistent cache. Carry this change into the separate Batch 1 worktree. Build and live checks deferred until explicit owner request after both batches.

Model: GPT-6 · [L21–L36 design approved](DECISIONS.md#d-032-addendum--mac-list-presentation-and-selection). [Control placement approved](DECISIONS.md#d-032-addendum--mac-list-controls). The [first Mac trial batch](DEVELOPMENT_PLAN.md#first-mac-trial-batch) is approved for local work. Reconcile the local research with integrated app changes before splitting work. No live layout checks or implementation in this pass. Recovery remains paused.

[L28–L36](LIST_AND_CANVAS.md#selection-and-keyboard-on-mac) review Mac command targets at local origin/main `08ed61b`. Include Move To alongside Pin and Delete when checking an empty list. The editor ellipsis also shares File actions. Verify focus and stale targets live before implementation. MR1–MR3 remain paused. Model: GPT-6.3 Astra.

Owner approved [Mac book browsing](DECISIONS.md#d-032-addendum--browsing-books-on-mac), including book-first search with an All Notes switch. Updated the library contract. [L21–L27](LIST_AND_CANVAS.md#density-previews-and-sorting-on-mac) record approved density, preview and sorting choices from the `111003a` source review. Visual comparison remains pending. Model: GPT-6.3 Astra.

Owner approved [standalone stickies](DECISIONS.md#d-032-addendum--standalone-stickies-in-list) and [Quick Sticky on Mac](DECISIONS.md#d-032-addendum--quick-sticky-on-mac) while the app is running. [Q1–Q7](LIST_AND_CANVAS.md#quick-sticky-on-mac) await batch release. Settle persistence and independently review saving and recovery with both windows open. Model: GPT-6.3 Astra.

Recorded the [owner’s link decisions](DECISIONS.md#d-039-addendum--link-labels-and-offline-site-icons) and [unified Tasks view](DECISIONS.md#d-011-addendum--optional-task-due-dates). The [pending plan](DEVELOPMENT_PLAN.md#pending-editor-and-task-work) includes E19 for global link display and T5 for integrated reminders. Storage and icon retrieval details remain open. Model: GPT-6.3 Astra.

Link follow-up · Model: GPT-6.3 Astra. Reviewed `47f79b0` and the owner’s link popover screenshot. [E4 and E7–E10](WRITING_EXPERIENCE_RESEARCH.md#link-actions-and-selection-priorities) refine existing actions and prevent overlapping menus. The app still lacks a production site icon source. Pending batch authorization.

Owner follow-up · Model: GPT-6.3 Astra. Book color choices reuse Wada. [Editor and task queue](DEVELOPMENT_PLAN.md#pending-editor-and-task-work) records the inline menu overlap, scroll behavior, paste and unlink, checkbox motion and reminders. Slash re-entry and the exact checkbox transition are proposals. No live motion check in this pass.

Compared the owner’s Find and Appearance screenshots with local Mac integration `641b39c`. [L1–L10](LIST_AND_CANVAS.md#mac-list-daily-use-trial) cover inspector spacing, list layout, drag feedback and a multi-day book workflow. Pending owner go-ahead. Confirm motion on a synthetic build, book color persistence and sticky identity. The existing filing walkthrough verifies outcomes only. Recovery remains paused.

## Mac translucent editor toolbar · 2026-12-21 · Model: Claude Sonnet 5.5

Branch `mac/toolbar-translucency`, from `mac/inspector-notices` (`03f41b4`), merged with `main` after PR 50 (`5a247e5`), in `/private/tmp/commonplace-mac-toolbar`.

- **Why it was solid.** With the title bar not transparent, the window's own opaque bar drew a hard line. With it transparent, the old `.headerView` material flattened text to a wash.
- **Superseded 2026-12-22 by [D-117](DECISIONS.md): none of this is in the app now.**
- **Done.** On macOS 26 the title bar is transparent in windowed mode too. `ToolbarGlass` (`WindowController.swift`) puts the system's regular `NSGlassEffectView`, tinted with the paper, over the editor column only. The glass is larger than what shows and is clipped, so its bent, lit rim (which mirrored text and drew a hard line) is cut off, and a 16 pt fade softens the bottom edge. Text blurs steadily from the first scrolled pixel. Clear glass alone only lensed the text, which stayed sharp, so it was not used. Tokens are in `Metric.toolbarGlass`. A window that is not the main window (another app in front, or Settings) gets a 92 % paper wash with the same fade, because the system draws such glass grey; the palette or a popover with a field leaves it glass. Reduce Transparency gets solid paper. Clicks and dragging in the bar still reach the title bar. Before macOS 26 nothing changed.
- **Checked** (isolated build, invented notes): new permanent check for the glass; toolbar, full-screen and focus checks in light; captures (each logged as glass or wash) in light, dark, a tinted palette, inspector open and closed, list hidden, editor only, palette, Settings, another app in front, Increase Contrast, scroll at rest, and text across the bar's lower edge (the fade runs the right way). 174 logic tests; format lint.
- **Not verified.** Reduce Transparency (needs the system setting; not seen on screen), VoiceOver, macOS before 26. In dark, the band above the page and the full-screen band checks fail the same way on `03f41b4` (the glass lifts dark about 10 levels toward grey; not caused here). The same three self-test checks as before fail without a library.


## Mac inspector and notifications · 2026-12-21 · Model: Claude Sonnet 5.5

Branch `mac/inspector-notices`, from `mac/binder-books-filing` (`4455202`), in `/private/tmp/commonplace-mac-inspector-notices`. Pushed, with a draft PR into `main`; because the parent branches are not on GitHub, it also carries their commits. This batch is Mac app only; no core, editor, bridge or file format change.

- **Done:** the [D-109 inspector addendum](DECISIONS.md#d-109-addendum--inspector-tabs-style-rows-and-spacing-2026-12-21-owner-decision). The replacement text now survives a tab switch. Style names use the real bundled fonts, read from the page file the app already ships (`BundledFace`).
- **Notifications:** dismissal, replacement and hidden-host cycles worked in a harness. The one path found that never ends is a hover "entered" with no "left": it cancelled the timer for good. A held message now checks the real pointer position (active app, nothing covering it) and resumes its full time; this also covers a replacement arriving under a resting pointer. A dismissed capsule takes no clicks. The owner's exact case was not reproduced live. A problem that is reported again (each failed save) still restarts its time, on purpose.
- **Checks:** 157 logic tests (3 new in `NoticeTests`), app build, background run of an isolated copy on invented notes: tabs stay during search; switching tabs removes highlights and keeps the query; Escape returns to the last pane; style rows and Editorial selection; an Undo message was gone when looked at 12 s later; dark appearance.
- **Not verified:** VoiceOver speech, Full Keyboard Access, Reduce Motion, whether the segmented selection slides on screen, the narrow-window popover, hover with a real pointer, the Settings cards, the self-test run (it takes over the screen) and CI.
- **For the window session (not changed here):** `WindowController.closeInspector` and `closeSearch` send `endSearch` and then set `model.pane`, which sends it again. Both explicit calls can go; keep the one in `popoverDidClose`. Harmless meanwhile.
- **Seen, unchanged:** with no note open, Info still shows the last note's word count. `swift format lint` reports line-length findings in `NotesModel.swift` and `ModelFilingTests.swift` from before this branch.
- **Integrated for review (Claude Sonnet 5.6).** `origin/main` and `mac/link-icons` (`c0d8318`, which contains `mac/window-list-refinement`) are merged here for draft PR 50. 86 editor tests, all eight browser suites plus the Android contract, 174 Mac logic tests, format lint, app build and self-test type-check passed; The column glide (`ed2cab4`) had left two browser tests stale, since updated. No app run after the merge. Tables now glide with the text (they jumped to their new width before). Review also found the `[] ` checklist shortcut rewriting text inside code; it now stays out of code, and Undo gives back `[]`.

## Web link icons in the Mac app · 2026-12-21 · Model: Claude Opus 5.5

Branch `mac/link-icons`, from `mac/window-list-refinement` (`9c0d512`), in `/private/tmp/commonplace-mac-link-icons`. Local only (no push, PR or merge).

- **Done.** The editor change from `editor/default-type-link-icons` (`0a91b77`, Model: GPT-6, version not exposed): in Live Preview a web link shows a small monochrome icon before its text, from validated local image data or a globe. Its parent `c45577e` (built-in title typography) is left out and still needs its own review. No other dependency was needed.
- **Changed in review.** The original always moved the caret inside a link's label when arrowing right up to it, so text typed there joined the link instead of going before it. That rule now covers only bare addresses. At a labelled link the caret stops before the icon (outside the link) going right and after it (inside the label) going left, as it already did without a visible difference; the arrow-key test now expects that one gap.
- **Checked in the Mac app** (self-test build, own bundle id, invented notes, new check "web links show a site icon or a globe"): local icon and globe with practice notes in light and dark, globes with a library in light; a plain click places the caret, Command-click asks to open the address, typing, arrows, undo, copying the label, the line and the address, and the Markdown in the saved file. Requests to open or copy were intercepted, so no browser or clipboard was used. The app bundles the same page as the fresh editor build.
- **Other checks.** Editor lint, 86 unit tests and the eight browser suites; 171 Mac logic tests; `swift format lint`; `git diff --check`. Three browser tests fail the same way on `9c0d512`: "named choices at every scope", "a table is as wide as the text" and "spacing glides and the column cross-fades". One unit run failed a test once and passed on two reruns; the test was not identified.
- **Limits.** The library has no source of site icons, so every web link shows a globe. Links inside tables and email links have no icon. Fetching and caching icons stay separate decisions.
- **Not verified.** VoiceOver, the system clipboard and a real browser opening, Android, CI, and the rest of the Mac self-test.

## Mac window and list refinement · 2026-12-21 · Model: Claude Sonnet 5.5

Branch `mac/window-list-refinement`, from `mac/binder-books-filing` (`4455202`), in `/private/tmp/commonplace-mac-window-list-refinement`. Local only (no push, PR or merge). **The filing and Undo changes need independent review before merge.**

- **Toolbar.** The full-window material from `4455202` is gone and the title bar flags are as before it, so the sidebar, list and inspector reach the top again. The same material now sits only inside the editor's view, sized by its safe area. No private window views.
- **Focus mode strip (macOS 26).** In focus mode the page starts below the toolbar (top edge on the safe area, no obscured inset) so scrolling no longer shows the system's lighter strip across the top; outside focus mode the text still scrolls under the toolbar. The toolbar's strip area shows the flat paper, so the paper grain stops at the toolbar's bottom line. Implemented, awaiting visual verification (reading position and caret on entry and exit, full screen, Hide Interface, Reduce Motion, light and dark).
- **List counts.** The count ("5 open", "12 notes", "3 selected", "4 found") sits on the title's line at the trailing edge, small and secondary; the title shortens first. Each note-list group heading reads "Today · 3" (`HeadingCount`; VoiceOver "Today, 3 notes"). Implemented, awaiting visual verification (240 pt column, large text).
- **List.** View Options and New Note are two system accessory-bar buttons on the title's line. Title, search, headings and rows share one margin (`Metric.listInset`). Headings are shorter; the system still adds its own space above each. A row's place has a book or folder symbol, keeps both ends when truncated, and "Show in Book" opens a book as a book.
- **Filing findings, all five confirmed and fixed.** Plain text could file a note (now a private type and per-drag token, `NoteDrag.swift`, declared in `Info.plist` and `project.yml`); a multi-note drag moved one (now refused whole, with a message); the success message replaced a list-refresh failure; a source missing from the list recorded Loose Notes, so Undo went to the wrong place or did nothing (now read from the library); Book grouping stayed chosen inside a book (now shows Date there and returns outside).
- **Also fixed.** A save conflict before a move no longer moves the original or hides the warning. A failed Undo keeps its offer. Undo leaves a note that has moved since.
- **Review fix (roles file).** An independent review found that New Book could write the roles held since launch over `roles.json`, losing saved roles after a failed read or a change on disk. It now re-reads before writing and leaves a file it cannot read whole unchanged (D-110). A change between that read and the write is not locked against.
- **Checks.** 171 Mac logic tests (17 new), app build, self-test type-check, `swift format lint`, `git diff --check`. In an isolated copy on synthetic notes: real drag of one note with Undo, two-note refusal, book grouping fallback, scrolling under the toolbar, dark, list hidden, narrow window, full screen, Return from a row to the note.
- **Not verified.** VoiceOver speech; keyboard focus on the two header buttons and opening View Options by click (a menu-bar utility covered it); toolbar appearance in full screen (captures omit it); the header before macOS 26; CI.
- **Self-test.** The Pin/Delete check on several notes failed on `origin/main` too: it chose notes without an id of their own, for which the app disables Pin and which get a new id when restored. The files do come back byte for byte (now a logic test). The check now selects only pinnable notes and passes. Still failing, as on `4455202`: without a library "inspector gives the text its own space", "the Font row matches" and "a synthetic library is required"; with synthetic notes "the palette in pictures" (focus does not return to the list).

## Mac UI follow-ups · 2026-12-21 · Model: SubQ Savant 1.4 Free

Same branch and worktree as the entry below (`mac/binder-books-filing`), from the owner's screenshots and notes. Local only.

- **Style names** are drawn in each style's own typeface, in the inspector rows and the Settings grid. The page now reports each preset's body family with the preset.
- **Recently Deleted** no longer repeats its heading (the place title already says it); each row is one title with trailing Restore and a red Delete… instead of two loose buttons.
- **Note list animation:** rows are inserted and removed with a plain fade, not a slide and fade at once.
- **List header:** View Options and New Note share one square target with a hover highlight, so the symbols line up and the click area is visible.
- **Editor:** typing `[] ` at the start of a line makes a checklist item, and checking a box plays a short pop (none with Reduce Motion).
- **Toolbar strip:** it now keeps its material at the top of the page. macOS 26 draws the scroll-edge glass only once content scrolls under the bar and has no public switch, so a within-window header material is installed just above the page and below the titlebar (the titlebar is transparent). It hides in full screen when the toolbar takes no room. The page still paints its paper under the bar, so the top-edge check is unchanged. Seen in captures: subtle in light, clearly a band in dark.
- **Slash list:** it now hides while the note scrolls and comes back at the caret when scrolling stops (`motion.scrollSettleMs`), like the selection bar. The Mac no longer turns a scroll into Escape, which closed it for good.
- **Checks:** editor lint and 86 tests; 154 Mac logic tests; the app build; the self-test type-checks. Not verified on screen: the style typefaces, how the list animation feels, the header targets, the checkbox pop, and the slash list returning after a scroll.
- **Visual audit of captured screens** (main window at normal and minimum width, Appearance top and bottom, Quick Appearance, font list, search, slash list, format popover, high contrast, message capsule, style rows): the style names do take their typefaces (Editorial serif, Technical mono), and the panels read cleanly. Two apparent defects were checked: dark popovers in the pictures are a capture artifact of their translucent material, not a real appearance (the popover's effective appearance is Aqua), so nothing was changed for them. One real defect was fixed: **Move To…** used ⇧⌘M, which is Inline Code, and is now ⌥⌘M. The style rows' "Aa" previews still fall back to plain text in the self-test because the page's preset images are absent there.

## Mac books, note filing and appearance fixes · 2026-12-21 · Model: SubQ Savant 1.4 Free

Branch `mac/binder-books-filing`, from `mac/list-presentation` (`aecbc31`), in its own worktree under `opencode/`. Local only (no PR or push). Core, Mac app and its embedded editor. The owner chose option A for the two open decisions, recorded as [D-110](DECISIONS.md#d-110--explicit-book-roles-and-the-first-note-move-2026-12-21-owner-decision).

- **Font search placeholder (done).** Reproduced from a capture first: the field drew "Find a Font" under the text being typed, leaving "a Font" beside it. The placeholder is now hidden while there is text and put back when the field is empty, and the field keeps focus through filtering, a no-match result and Escape. The prompt is sentence case ("Find a font", "Find a style").
- **Column Width glides (done).** `--column` is a registered custom property with a CSS transition (`motion.columnMs`, 150 ms), and the class that enables it is added only for a change, so opening a note does not animate. The reading place is restored again when the glide ends. Reduce Motion skips it. Rapid slider changes retarget the same transition instead of jumping.
- **Slider reset (done).** The appearance snapshot now reports each setting's `preset` default. Moving Column Width or Line Spacing back to it clears the override (the reset arrow hides) instead of storing a choice equal to the default. Loading a note or switching styles still keeps explicit choices, including one equal to a preset. One additive field in the page report, documented in [EDITOR_HOST](specs/EDITOR_HOST.md).
- **Books and binders (done).** Explicit roles live in `.commonplace/roles.json` (D-110). The sidebar shows a role-backed book with an open-book icon even while empty, opens it to its own notes, and offers **New Book…** from a binder's context menu, the sidebar's New Book button and File › New Book (⇧⌘B). Book grouping joins Date, Binder and None, and is left out while one book is open. Existing notes and paths are untouched; depth never makes a book.
- **Filing one note (done).** The core has `move_note(id, destination)`, shared by **Move To…** (row menu and File menu, ⇧⌘M) and dragging a list row onto a binder, book or Loose Notes. It keeps the note's identity and the open editor, never replaces a same-named note, and Undo moves it back. A cancelled drop or a drop elsewhere does nothing. The row drag is local to the app and carries only the note id.
- **Checks:** core fmt, clippy and all tests (3 new move tests); editor lint and 85 tests (one new scope test); 154 Mac logic tests (8 new filing tests); both app builds; the self-test type-checks. `git diff --check` clean. Focused self-tests, each run alone: the real font list ✓, the three-stop sliders ✓, a style change keeps the reading place ✓ (sampled 8 distinct column paddings). No GUI run after the owner asked not to bring the test app to the front.
- **Not verified:** the book, move and drag interactions in the real window (the logic tests cover the model, not the sidebar drop or the sheet), VoiceOver, Reduce Motion on screen, CI. A note with a plain relative Markdown link keeps that link as written when it moves.

## Mac list presentation implementation · 2026-12-21 · Model: GPT-6 (version not exposed)

Branch `mac/list-presentation` in `/private/tmp/commonplace-mac-list-presentation`, local only; builds and notes are isolated. This continues the incomplete entry below and retains the Saved inset report.

- **Implemented:** View Options beside New Note and Group By/Sort By in View. Date, Binder and None use the existing note list and modified times; Title and Last Edited order within the selected groups. Paths stay on rows with a full-path tooltip and accessibility label. Info shows Last Edited. Single-note menus offer Show in Binder when the path identifies one and Note Info, with menu-bar equivalents. Row updates retain selection by note ID and suppress accidental selection callbacks. No role, move, sync, or recovery contract changed.
- **Toolbar:** Fixed automatic list collapse not adding New Note and the word-count preference not refreshing the toolbar immediately. The synthetic window run before the strengthened walkthrough passed with these fixes, showing New Note in the collapsed layout and count on/off; its wide screenshot had a collapsed list, so it does not verify the requested wide layout. Earlier wide list-visible capture showed the Saved inset at about 14–15 pt. The original natural-width Saved/Edited check passed in the earlier focused run.
- **Checks:** Mac logic suite: 146 tests passed, including a new duplicate-title grouping/sorting test. `swift format lint --strict --recursive Sources/Notes Tests UITests` and `git diff --check` passed. The native self-test compiled with the current sources.
- **Blocking verification:** The strengthened window walkthrough could not begin: the editor reported `ready true, states 0, colors false` and timed out. The same failure repeated with a fresh synthetic library and with practice notes, so it is not specific to the fixture; the cause remains unconfirmed. The prior walkthrough did not require a nonempty selected row, so do not treat it as proof of selection retention. Re-run the strengthened walkthrough in light and dark, including Saved/Edited and count in both layouts, and verify row right-click actions, keyboard navigation and VoiceOver before considering the batch complete. CI was not run. Earlier practice-note failures in inspector resize, floating-panel click-through and slider/font controls remain separately uninvestigated.
- **Next:** Resolve the editor test startup issue, complete the focused walkthrough and inspect the actual status glyph-to-divider measurements. Do not start the separate binder filing proposal as part of this batch.

## Mac list presentation — incomplete · 2026-12-21 · Model: GPT-6 (version not exposed)

Worktree `/private/tmp/commonplace-mac-list-presentation`, branch `mac/list-presentation`, based on `e33d771` (contains `289e16c`). The Saved inset code and its earlier report from `26fa903` are included below; the owner's uncommitted research in the main checkout was left intact.

- **Done:** Built the editor and core with offline dependencies and separate output. In a synthetic library, the wide list-visible image showed approximately 14–15 pt from divider to Saved glyph. The old Saved/Edited equal-frame assertion failed on natural-width labels; it now checks their leading positions in window coordinates. The focused native title/status check passes.
- **Next:** Reproduce the narrow list-hidden layout with New Note in the toolbar, compare Saved and Edited and word count on and off at both sizes, and measure divider-to-glyph distances. Then implement the approved View Options, sorting, grouping, Note Info and single-note commands, and verify duplicate titles, selection, search, editor and accessibility. This batch is not complete.
- **Verification limits:** The practice-note self-test was interrupted after failures in inspector resize, floating-panel click-through and slider/font controls; its title/status library check was skipped in that run. The focused library check passed separately. No full native regression, VoiceOver, dark appearance, or CI result is claimed. The follow-up binder/book design review has not started.

## Mac F7 toolbar status inset · 2026-12-21 · Model: SubQ Savant 1.4 Free

Branch `mac/toolbar-status-inset`, from `main` (`e33d771`), local only (no PR). Mac app only: `WindowController.swift`.

- **Cause.** Commit `c27338b` replaced the old fixed-width, centred state label (the widest state word plus 2 × 8 pt) with a natural-width attributed label whose first glyph is the status symbol. Nothing sat between the list-tracking divider and that glyph, so the visible gap fell to about 4–5 pt.
- **Fix.** A standard toolbar space item (`.space`) now sits between the divider and the status group, so the inset uses the toolbar's own spacing convention instead of a magic number. The symbol–text spacing stays as designed, and the count with its dot still comes and goes as one.
- **Measured** in the evaluation app on synthetic notes at 1280 pt: divider → check glyph about 4–5 pt before and about 16 pt after. Checked with the note list shown and hidden, word count on and off, in light and dark appearance. Save states and their symbols are untouched, and each value keeps one VoiceOver label.
- **Not done.** No check was added to `Checks.swift`, which the list session owns; the real-app measurement covers it for now. That harness could measure `stateSlot` against the divider if the session wants a regression check.

## Mac List trial research · Model: GPT-6.3 Astra

Model: GPT-6 · [Hybrid storage C](DECISIONS.md#d-010-addendum--hybrid-storage-for-list) approved for Batch 2. [Sequencing](DEVELOPMENT_PLAN.md#batch-2-storage-and-sequencing) records the remaining format and safety review. Batch 1 was at local a1b681b when checked. Recheck before branching. No build or dispatch in this pass.

Model: GPT-6 · [T11](DESIGN_DIRECTION.md#task-and-reminder-trial) covers approved daily, weekly, monthly and yearly recurrence. Late completion, month-end and end-date behavior remain proposals.

Model: GPT-6 · [Notification actions B](DESIGN_DIRECTION.md#task-and-reminder-trial) approved. Open Note, Complete and Snooze are covered by T9b. Device scope and snooze presets remain proposals. Direct completion needs independent safety review.

Model: GPT-6 · [Per-device reminder preferences](DESIGN_DIRECTION.md#task-and-reminder-trial) approved with local exceptions. T9a covers phone-only delivery and offline sync. Initial defaults, portable storage and PSC reconciliation remain open.

Model: GPT-6 · [Schedule option C](DESIGN_DIRECTION.md#task-and-reminder-trial) approved. One popover with quick dates and independent sections. T2b checks that changing one date preserves the other.

Model: GPT-6 · [Task layout C](DESIGN_DIRECTION.md#task-and-reminder-trial) approved for notes. T2a covers adaptive placement. Reminder delivery, storage and PSC remain separate decisions.

Model: GPT-6 · [Quick Sticky option A](LIST_AND_CANVAS.md#quick-sticky-on-mac) approved. The control map supersedes the earlier More menu suggestion. Q2a covers compact layout and tint continuity. Independent draft safety review still required.

Model: GPT-6 · Batch 2 [sticky editor](LIST_AND_CANVAS.md#sticky-notes-in-list) approved for subtle Wada paper tint. S5a covers the proposed inheritance and Automatic behavior. No build or implementation.

Model: GPT-6 · Batch 2 [book personalization](LIST_AND_CANVAS.md#book-symbol-and-color) approved for curated symbols and independent Wada colors. Picker details and small-size treatment are proposals. Storage remains open. No coding or builds.

Model: GPT-6 · [Batch 1](DEVELOPMENT_PLAN.md#assignment-briefs-for-the-coordinator) approved for local work. Opus coordinates, Sonnet codes. [E15–E18](WRITING_EXPERIENCE_RESEARCH.md#link-display-and-offline-icons) now cover bundled monochrome icons, with GitHub first. No favicon downloads or persistent cache. Carry this change into the separate Batch 1 worktree. Build and live checks deferred until explicit owner request after both batches.

Model: GPT-6 · [L21–L36 design approved](DECISIONS.md#d-032-addendum--mac-list-presentation-and-selection). [Control placement approved](DECISIONS.md#d-032-addendum--mac-list-controls). The [first Mac trial batch](DEVELOPMENT_PLAN.md#first-mac-trial-batch) is approved for local work. Reconcile the local research with integrated app changes before splitting work. No live layout checks or implementation in this pass. Recovery remains paused.

[L28–L36](LIST_AND_CANVAS.md#selection-and-keyboard-on-mac) review Mac command targets at local origin/main `08ed61b`. Include Move To alongside Pin and Delete when checking an empty list. The editor ellipsis also shares File actions. Verify focus and stale targets live before implementation. MR1–MR3 remain paused. Model: GPT-6.3 Astra.

Owner approved [Mac book browsing](DECISIONS.md#d-032-addendum--browsing-books-on-mac), including book-first search with an All Notes switch. Updated the library contract. [L21–L27](LIST_AND_CANVAS.md#density-previews-and-sorting-on-mac) record approved density, preview and sorting choices from the `111003a` source review. Visual comparison remains pending. Model: GPT-6.3 Astra.

Owner approved [standalone stickies](DECISIONS.md#d-032-addendum--standalone-stickies-in-list) and [Quick Sticky on Mac](DECISIONS.md#d-032-addendum--quick-sticky-on-mac) while the app is running. [Q1–Q7](LIST_AND_CANVAS.md#quick-sticky-on-mac) await batch release. Settle persistence and independently review saving and recovery with both windows open. Model: GPT-6.3 Astra.

Recorded the [owner’s link decisions](DECISIONS.md#d-039-addendum--link-labels-and-offline-site-icons) and [unified Tasks view](DECISIONS.md#d-011-addendum--optional-task-due-dates). The [pending plan](DEVELOPMENT_PLAN.md#pending-editor-and-task-work) includes E19 for global link display and T5 for integrated reminders. Storage and icon retrieval details remain open. Model: GPT-6.3 Astra.

Link follow-up · Model: GPT-6.3 Astra. Reviewed `47f79b0` and the owner’s link popover screenshot. [E4 and E7–E10](WRITING_EXPERIENCE_RESEARCH.md#link-actions-and-selection-priorities) refine existing actions and prevent overlapping menus. The app still lacks a production site icon source. Pending batch authorization.

Owner follow-up · Model: GPT-6.3 Astra. Book color choices reuse Wada. [Editor and task queue](DEVELOPMENT_PLAN.md#pending-editor-and-task-work) records the inline menu overlap, scroll behavior, paste and unlink, checkbox motion and reminders. Slash re-entry and the exact checkbox transition are proposals. No live motion check in this pass.

Compared the owner’s Find and Appearance screenshots with local Mac integration `641b39c`. [L1–L10](LIST_AND_CANVAS.md#mac-list-daily-use-trial) cover inspector spacing, list layout, drag feedback and a multi-day book workflow. Pending owner go-ahead. Confirm motion on a synthetic build, book color persistence and sticky identity. The existing filing walkthrough verifies outcomes only. Recovery remains paused.

## Experience review · Model: GPT-6

- [List presentation review](LIST_AND_CANVAS.md#grouping-notebook-rows-and-dates) · Model: GPT-6.2 Sol. Proposes scoped browsing with Date, Binder and Book grouping, location lines, Created and Last Edited in Note Info, and object-specific context menus. Durable dates and move safeguards await decisions.
- [List control placement](LIST_AND_CANVAS.md#where-the-list-controls-go) · Model: GPT-6.2 Sol. Owner approved View Options next to New Note, Dates in Note Info, and row menus for item actions.
- [Binder and book roles](DECISIONS.md#d-010-addendum--explicit-binders-and-books) · Model: GPT-6.2 Sol. Owner approved explicit roles backed by ordinary folders and a single-note move as the first filing workflow. Role storage, compatibility and PSC behavior need a contract.
- [Single-note move review](LIST_AND_CANVAS.md#what-happens-when-you-move-one-note) · Model: GPT-6.2 Sol. Proposes destination paths, collision handling, retaining the open note and safe Undo. Relative and incoming links and the connected-library route need verification. Next list design question is creating and finding standalone stickies.

- [List before canvas](LIST_AND_CANVAS.md#what-the-list-needs-before-the-canvas) · Model: GPT-6.2 Sol. Mac has Loose Notes and folder-based binder navigation. Book identity, safe filing and stickies remain open. Settle the hierarchy against D-010 before a new implementation batch. Due dates with optional times are now approved for the initial reminders design.

- [Device labels](DECISIONS.md#d-026-addendum--device-labels-in-recovery-and-note-details) approved for version review and note details. [Board history review](DESIGN_DIRECTION.md#how-much-space-should-history-use) proposes local layout snapshots with a measured storage budget. Device attribution via PSC and board retention still need validation.

- [Personalization direction](DECISIONS.md#d-040-addendum--personalization-across-devices) approved. Saved-style updates and the appearance sync expansion remain open.
- [Trust and recovery review](DESIGN_DIRECTION.md#finding-and-restoring-work) · Model: GPT-6.2 Sol. Defines proposed entry points for drafts, history, conflicts and deletion. Receiving-device recovery and history presentation remain open.
- [Tasks and reminders review](DESIGN_DIRECTION.md#tasks-and-reminders-in-context) · Model: GPT-6.2 Sol. Optional due dates are approved alongside timed reminders. Calendar rules, portable representation and platform delivery need validation. Next research area is the cross-platform accessibility and input comparison.

- [Research rules](../rules.md#reuse-design-research) and `AGENTS.md` now require checking existing design work first. Identify any gap before researching further and consolidate findings in the existing study.

- [Board comparison](LIST_AND_CANVAS.md#one-json-file-per-board) · Model: GPT-6. Owner approved [extended JSON Canvas for Home and standard for moodboards](DECISIONS.md#d-032-addendum--home-and-moodboard-formats). External editing and PSC scope need verification. [Attachment research](WRITING_EXPERIENCE_RESEARCH.md#rich-content-and-attachments) proposes images first, PDFs next. Check attached Markdown against sync exclusions. No app or sync changes. Next [review area](DESIGN_DIRECTION.md#experience-research-checklist) is personalization. Hold further coding prompts until the review finishes.
- [List and Canvas](LIST_AND_CANVAS.md#home-across-devices) consolidates shared desk proposals and links the desktop and Android studies. The [whole-library decision](DECISIONS.md#d-014-addendum--whole-library-sync-owner-decision) covers Markdown notes. Layout sync, durable placement and the experiment remain open. The names are settled as [sections and notebooks](DECISIONS.md#names-under-review); the app does not use them yet.
- [Writing review](WRITING_EXPERIENCE_RESEARCH.md#cross-platform-writing-review) flags possible stale clipboard formatting. [F7](F7.md#word-count-and-style-picker) records the approved toolbar and style choices. Recheck against the functional and binder work before visual follow-up. Defer that follow-up until current visual refinement and experience research finish.
- Design consistency pass · Model: GPT-6. Start with [Design Direction](DESIGN_DIRECTION.md#platform-design-docs). Cross-checked the library controls, Mac toolbar and Focus, Android preview order and literal slash, and writing shortcuts. Earlier briefs and results retain their historical context. Documentation only. No app tests, prototype or recovery work.

## Mac F7 style picker refinement · 2026-12-20 · Model: SubQ Savant 1.4 Free

Branch `mac/style-picker-refinement`, from `mac/f7-visual-polish` (`b735bb1`), in its own worktree. Local only (no PR or push). Mac app only: `AppearanceViews.swift`, `SettingsWindow.swift`, `Tokens.swift`.

- **Inspector.** The oversized style cards are now compact rows: the page's real "Aa" preview on the left, the style name beside it and a checkmark at the trailing edge. Light separators sit between rows, the selected row gets a subtle accent tint, and the whole row is the button. All four built-in styles plus Font and Text Size fit without scrolling at the evaluation window size; custom styles continue below.
- **Settings.** The same choices use a balanced 2×2 grid, with the same names, order, previews and checkmark. Saved style names may take two lines, and custom styles flow below the built-ins.
- **Kept as they were.** Only the arrangement changed: selection still calls the same `model.style` action, so scope, inheritance, manual width and line-spacing overrides, palette choice, reset behavior and the writing position are untouched. No preset default changed. No dependency, editor bridge or storage change.
- **Accessibility.** Each choice is one labelled element ("Everyday style") with a selected trait, and the checkmark and preview are hidden from VoiceOver, so selection never depends on colour.
- **Verified.** App build; 145 Mac logic tests; the Appearance panel and the Settings Appearance pane captured in light and dark; "a style change keeps the reading place"; one accessibility element found per style in Settings.
- **Not verified.** Large-text scaling was reasoned from content-sized rows and semantic fonts, not simulated. In the self-test run every "Aa" drew the fallback because the page's preset preview images were absent from that run (the same path the earlier cards used); the real typeface previews still need a check in the app. The pre-existing check "the Font row matches the pop-up rows beside it" fails because it still expects the Style pop-up this branch replaced with cards, and the "pictures" check crashes on the old `NSTabViewController` Settings assumption; both were already stale at `b735bb1` and are untouched. Long suites and CI were skipped as asked.

## Mac F7 toolbar and palette refinement · 2026-12-20 · Model: SubQ Savant 1.4 Free

Branch `mac/toolbar-palette-refinement`, stacked on `mac/f7-visual-polish` (`b735bb1`), local only (no PR). Mac app only. Read the uncommitted F7 “Word count and style picker” and D-109 addendum in the main checkout without modifying them; one owner screenshot was supplied.

- **Toolbar status.** “✓ Saved · ≡ 34 words” is plain, noninteractive text at the left of the writing toolbar, each value with a small symbol; the symbol follows the message and only a confirmed save gets the check. The count and its dot are separate low-priority items and go away when the preference is off, no note is open or the window is narrower than 900 pt, while the save word stays. Writing controls stay grouped at the right.
- **New Note.** It moved from the toolbar to the note list's top right, above Search Notes. When the list column is hidden it returns to the toolbar beside the sidebar button. ⌘N, File › New Note and Focus mode are unchanged.
- **Note list.** It now always starts visible: its stored hidden state is cleared at launch, while the sidebar keeps its remembered choice. Hiding it during a run still behaves as before (checked by launch with the key set to true).
- **⌘K palette.** The rectangular edge was the glass's rounded shadow clipped by the panel's rectangular bounds: the window was exactly the size of the glass. The panel keeps a 28 pt transparent margin now, measured so the shadow fades to within 2 levels of the page before the window edge (it was still 14 levels dark at 12 pt). The tint was also resolving `windowBackgroundColor` against the system's appearance, which left the palette gray (~142) over a white page even in a Light app; it is resolved for the app window's appearance on open, and the glass is now ~255 there. The native glass, adaptive sizing, keyboard navigation and focus restoration are untouched; the audit found no reason to rewrite it.
- **Checks:** editor lint and 84 tests, 145 Mac logic tests, the app build, and one pass in an isolated synthetic library at 1280 and 811 pt, in dark and light app appearance; the palette corner was sampled at native resolution.
- **Overlap:** `mac/binder-appearance` also touches `CommandSearch.swift`, `Sidebar.swift` and `Tokens.swift`; nothing was shared or modified there and merges need coordination with that session.

Remaining: a fresh profile follows the System appearance in this build, so the light app in the screenshot held a stored Light choice; the toolbar status was checked at both appearances and at a narrow width, but “1 word”, “999 words” and “1,000 words” were not captured. No full walkthrough, CI or PR was run, as asked.

## Mac F7 visual polish · 2026-12-20 · Model: SubQ Savant 1.4 Free

Branch `mac/f7-visual-polish`, stacked on `mac/f7-functional-fixes` (`a15f87c`), local only (no PR). Mac app and its embedded editor. No screenshots were supplied in this session, so the changes follow the written list and F7/D-109.

- **Editor typography.** Title 2.2 → 1.9 em with slightly tighter tracking; each heading's space is split 60% above and 30% below instead of all above, so a heading no longer opens a wide gap above it and crowds the line below. Preset faces and D-109 layout defaults are untouched, and manual spacing still scales.
- **Appearance controls.** Style cards are an even two-column grid, Text Size sits with Font under Typography, Column reads Column Width, the three slider stops are named under the slider, the reset arrow is filled and tinted with clearer help, and Reset is named for its scope (All Notes / This Notebook / This Note) with a footer saying other scopes keep theirs.
- **Info inspector.** "Saved" is now "Status", so it no longer reads "Saved  Saved"; the library and practice explanations are shorter.
- **Find.** The options menu shows its indicator and Previous/Next are disabled when there are no matches. Done and the keyboard behavior stay.
- **Settings.** The General selector is "App Appearance", the Focus copy is shorter, a footer says Paragraph and Sentence are alternatives, and every pane gets the same bottom margin. Appearance copy no longer describes the hidden Section and Paragraph scopes.
- **Colors.** The chosen row gets an accent background and a filled check, its name is semibold, color names use a middle dot, and make-palette is a labeled "New". Favorites, search and attribution stay.
- **Command palette.** The opaque scroll-view rectangle inside the glass is turned off at the AppKit level (the artifact in the owner's capture); the field is 20 pt with a matching magnifier, and section titles are centred in their band so they no longer crowd the first row. Native material, resizing, keyboard behavior and command targeting are unchanged.
- **Main window.** Folder lines in the note list are readable in dark mode, and a long title gives way last to the preview and folders.
- **Binder wording.** The appearance "notebook" scope is a window-wide scope, not a binder (F7), so it kept its name and no binder override is claimed in its copy.

Verified: editor lint and 84 tests, the app build, and one visual pass in an isolated synthetic library (main window, Appearance in the inspector and Settings, Writing, Find, ⌘K, Shortcuts). The palette now draws directly on the glass with no rectangular band.

Not verified: the palette picker's selected row and "New" button were not seen in a capture (that row sits below the fixed Settings window); those changes are structural. Without the owner's screenshots, finer comparisons with the references remain open. Full walkthrough, CI and PR work were skipped as asked.

## Mac F7 functional fixes · 2026-12-20 · Model: SubQ Savant 1.4 Free

Branch `mac/f7-functional-fixes`, from `origin/main` (`c573c4a`), local only (no PR). Mac app and its embedded editor.

- **Toolbar word count.** It is its own low-priority toolbar item beside the save state, shown only with a library open and "Show word count" on, and refreshed while typing and when another note opens. In an isolated synthetic library it showed 91 words, became 92 while typing, 34 after switching notes, disappeared at once when the preference was turned off, and came back after relaunch.
- **Remembered preferences.** "Show word count" (`toolbar.wordCount`) and custom shortcuts (`shortcuts.custom`) are kept in UserDefaults. Shortcuts are replayed through the page's own assignment commands, so conflicts and reserved keys are still checked, and Reset All clears the stored set. ⌥⌘B for Bold survived quitting and reopening, and Reset All returned it to ⌘B. The Settings footer now says these choices are remembered.
- **Palette.** Rows compare against the selected scope's resolved palette, so the button, checkmark and accessibility selection agree with what is applied. Choose Another appears only while the automatic palette is in use, and now only advances the note's automatic palette instead of deleting a chosen one. Explicit "Use Automatic Color" (All Notes) and "Use Inherited Color" (This Note and narrower) restore color without resetting anything else. Checked at both scopes: inherited display, a manual choice at each, restoring inheritance, regenerating (281 → 280, application unchanged), and making a palette from each scope.
- **Saved styles.** Save as Style stores the resolved layout with the typography, so applying it later cannot quietly change width, line spacing or paragraph spacing; the note's own width and line spacing stay explicit (D-109). The alert no longer says styles last only until quitting. One editor test was added and a saved style was still listed after relaunch.
- **Scope consistency.** Resetting This Note cleared only the note's look and resetting All Notes left the note's own values alone. Switching inspector tabs kept the editor's selection (`AXSelectedTextRange` 90,91 unchanged through Info, Outline, Appearance and back).
- **Checks:** editor lint and 83 editor tests (1 new in `f7-scopes.test.mjs`), 145 Mac logic tests, Swift format on its documented scope, the Command Line Tools app build, and the focused runs above.
- **Overlap:** `mac/binder-appearance` (`d6e599f`) also reworks palette resolution (`paletteId(note, scopes)`, `paletteSetting`) and the scope controls. It was inspected only; nothing was merged or changed there, and a merge needs coordination.
- **Not verified:** the "Use Automatic Color" button in the Settings pane instance was built but not pressed (its palette row sits below the fixed window and could not be scrolled into view); the same automatic action was checked at This Note. Window widths below the app's minimum were not tried. Full walkthrough, CI and PR work were skipped as asked.

## Mac F7 appearance scope pass · 2026-12-20 · Model: DeepSeek V4.1 Flash 1214 Free

Continues `mac/f7-appearance` from `2b4095c`, local only. The approved preset table is in the main workspace's D-109.
- **Manual layout choices survive a style switch.** A Width or Line Spacing choice equal to the current style is now kept instead of discarded. The check accepts the style from the edited scope or any wider scope. Reset clears it and the current style supplies the value.
- **Scoped actions.** Save as Style is offered only at This Note, since it applies to the open note. Making a palette now applies it to the scope the palette sheet was opened from, not always This Note.
- **Verified in the evaluation app on synthetic notes:** chose Regular line spacing under Everyday, switched to Editorial, saw Regular stay with its reset arrow, reset and saw Loose. Also set Text Size 110 and a palette, switched styles, and saw both unchanged. At All Notes, Save as Style is gone.
- **Known gap (needs a bridge change):** Settings and the inspector still show the open note's effective values at wider scopes. At All Notes the pane showed Journal, IBM Plex Sans, Wide and Regular from the note while the application defaults are Everyday, System and Regular. Showing true per-scope values needs the page to describe a requested scope.
- **Regression test added, not run locally:** `refine.cjs` has "a layout choice equal to the style survives a style switch"; the browser harness needs Playwright, which is not installed here.
- **Not verified:** making a palette through the sheet (the popover closed before the sheet appeared). Full suite, CI and PR skipped as asked.

## Mac F7 appearance controls and compact palette · 2026-12-20 · Model: DeepSeek V4.1 Flash 1214 Free

Branch `mac/f7-appearance`, local only (no PR). Mac app and its embedded editor.
- **Appearance controls:** the inspector and Settings now show the styles as a card grid with a checkmark, keep the font row, overall Text Size, Column and Line Spacing, color use and palette, Save as Style and Reset to Default. The text-role picker and per-role size, weight, letter spacing, heading space and paragraph space controls are gone. Paragraph spacing is no longer drawn, and the Section and Paragraph scopes are hidden; their stored looks are left untouched.
- **Preset layouts:** the four editor presets carry the approved Width / Line Spacing / Paragraph Spacing defaults. A preset supplies a layout value where the edited scope has no explicit choice, an explicit Width or Line Spacing wins through a style switch, and resetting a control returns the current preset's value. Values supplied by a preset are shown without a reset arrow. Application defaults no longer pre-store layout values, so fresh profiles follow the style; existing stored values stay explicit.
- **Compact ⌘K:** an empty query shows three Recent notes and three Suggested commands. The panel width and height fit the window, results expand up to eight rows, the search field stays at the top, the selected row stays visible, and a no-results state stays inside the window.
- **Verified:** the app built with the Command Line Tools; editor lint, editor build and `appearance.test.mjs` passed; a cascade check confirmed preset defaults, explicit overrides and reset. In one synthetic isolated profile: Editorial showed Loose line spacing; a manual Wide width survived the switch to Journal while line spacing became Regular; resetting Width gave Journal's Narrow; `looks.json` held only the Journal preset for the note (no layout values) and no layout in application defaults. The palette measured 640×352 compact on the full window, 547×312 in a 571×400 window, 310 with no results, and returned to 312 after clearing; Escape returned focus to the editor.
- **Remaining / needs approval:** the four style cards do not yet preview their actual typefaces: the editor catalogue sends only preset names, so that needs an additive editor/bridge change. Binder inheritance, a Find dismissal control, and any storage or editor contract change are left for separate approval. A live window resize while ⌘K is open does not refit it (opening or changing results does). The full suite, CI and PR work were skipped as requested. `docs/F7.md` and `docs/DECISIONS.md` updates are in the main workspace, not this branch.

## Mac F7 trust labels and Shortcuts title · 2026-12-20 · Model: DeepSeek V4.1 Flash 1214 Free

Branch `mac/f7-trust-shortcuts`. Mac app only.
- **Shortcuts pane:** the pane name was drawn twice, once in the sidebar and once as the window's navigation title over the search field. The navigation title is gone (the window is called "Settings" for the Window menu and VoiceOver). Checked opening Shortcuts directly and after scrolling Appearance: the search field, focus ring and Reset All are fully visible and clickable.
- **Info pane (UI1):** with a real library it shows the note's folders under "Evaluation Library", the same save words as the toolbar (`Saved`, `Edited`, `Not saved`, `Conflict: saved as a copy`), and "Sync: Off" with "Notes are saved on this Mac in the evaluation library. Nothing is synced or sent anywhere." Without a library it says "Practice Note", "This window only", "Not saved", and that the made-up note disappears when you quit.
- **Settings and sidebar wording:** the General footer now says what is actually remembered (appearance, focus, swipe choices) and what resets (word count, custom shortcuts), plus whether notes are saved. The sidebar notice adds that the evaluation library is kept on this Mac.
- **Verified:** 145 logic tests passed; the Command Line Tools app build; in an isolated synthetic profile `Saved` → `Edited` while typing → `Saved` after autosave, `Not saved` with the error notice when the library folder was read-only, and back to `Saved` after ⌘S when it was writable again; practice-mode Info in the self-test app. The owner's library and preferences were not touched.
- **Not verified:** VoiceOver pass and very small window sizes beyond the fixed Settings size. No save or recovery behavior was changed.

## Mac F7 dark list headings · 2026-12-20 · Model: DeepSeek V4.1 Flash 1214 Free

Branch `mac/f7-dark-headings`. Mac app only.
- **Fix:** `NoteListCoordinator.apply` now sets `headingPaper` on existing section-heading rows to the current paper during list updates, so switching appearance or paper no longer leaves an old white strip in dark mode.
- **Verified:** focused check with synthetic notes in an isolated evaluation profile: Light launch → scroll to a section heading → switch to Dark in place, plus fresh Dark launch, ⌘K and search with no bright heading bands. System appearance restored; owner library left untouched.
- **Not verified:** full logic suite not rerun for this one-file UI fix; CI will run the Mac checks. See F7-B for the remaining launch and palette checks.

## Mac list review · 2026-12-20 · Model: GPT-6

[F7 screenshot review](F7.md#f7-d--screenshot-review) covers all 16 captures. Use the [research checklist](F7.md#f7-e--research-needed-before-implementation) to avoid duplicate investigation. Start with dark list headings,
conflicting save labels and the Shortcuts title collision. D-109 records approved appearance and adaptive ⌘K choices.
System is the declared default. Verify launch behavior and binder scope in the evaluation build.

[Mac session tasks](DEVELOPMENT_PLAN.md#mac-review-follow-up) follow merged #41 and #42.
The recovery session owns MR1–MR3 and Pin/Delete targeting. Sol should coordinate the ⌘K integration
and cover UI1–UI8 using the [F7 handoff](F7.md#sol-handoff). Safety fixes need independent review.
Documentation only on `docs/mac-list-review`. No runtime checks in this review.

## Mac multi-select in the note list · 2026-12-19 · Model: SubQ Savant 1.4 Free

Branch `mac/list-multi-select`. Mac app only.
- **Multi-select** in the note list (⌘-click, ⇧-click, Select All): the open note stays open while it is part of the selection, and the row just clicked opens.
- **Batch actions:** the right-click menu acts on the whole selection when the clicked row is in it (Pin/Unpin, Delete); Delete Note and Pin Note in the menu bar act on the selection while the keyboard is in the list. One Undo restores a deleted batch.
- **Errors:** a partial failure still offers Undo for the notes that were deleted; the rest stay.
- **Verified:** 145 logic tests (4 new in `ModelSelectionTests`), strict Swift format, the Command Line Tools app build, and the new self-test check “the list takes several rows” passed on this Mac with a throwaway library: two notes selected, pinned, unpinned, deleted and restored by one Undo, with the selection kept while rows moved. The owner waived CI for this branch, so these local runs are its verification.

## Mac binders and inspector · 2026-12-19 · Model: SubQ Savant 1.4 Free

Branch `mac/library-binders` (pushed; no PR yet). Mac app only; the editor stays with its own session.
- **Binders and Loose Notes** in the sidebar, with scoped lists (a binder holds its notes and everything under it; search stays in the scope; a new note returns to All Notes). `NotesModel.Scope`, `NotesModel.binders`, `Sidebar.swift`. 5 new tests in `ModelScopeTests`; 141 in all passed.
- **Toolbar material:** forcing the titlebar transparent had switched the material off. The page now draws under the toolbar (obscured content insets) and the web view is non-opaque, so the strip is a translucent tint of the page and text under it is softened.
- **Inspector picker:** search is its fourth segment (magnifier, at the right), sharing one background with info, outline and appearance. The owner's choice of place.
- **Sidebar width:** a restored column width below the minimum is set back to the ideal (the "Recently Deleted" label had truncated again).
- **Left alone by the owner's instruction:** the steppers.
- **Not verified:** a very long font name on the Font row ("IBM Plex Sans" was seen); the app self-test still does not start on `main`; no PR opened for this branch yet.
- **Session note:** several tool calls in this session were emitted malformed and did not run. Nothing half-applied was left in the tree, but the next session should re-read the diff before continuing.

## Android formatting bar sits on the keyboard · 2026-12-19 · Model: SubQ Savant 1.4 Free

The docked formatting bar keeps Material's 64 dp floating-toolbar height but is
now rounded only on top (the large shape token) and flush at the bottom, so it
reads as part of the keyboard. The floating placement keeps the standard pill.

## Android toolbar icons and host audit · 2026-12-19 · Model: SubQ Savant 1.4 Free

The writing toolbar is icons only (Material Symbols bold, italic, checklist,
undo, redo), full width, and shorter: the five commands fit a phone, so the old
width branch and its magic threshold are gone. The floating bar tries Haze over
the page with its fallback tint; the docked bar stays on the standard surface.
Audit of the host files: no fully qualified names left in code, no hardcoded
text, no TODO, no spacing arithmetic, and the one remaining dp constant is
documented. Not yet seen on a device.

## Android formatting bar follows the keyboard · 2026-12-19 · Model: SubQ Savant 1.4 Free

The writing page's formatting toolbar now shows only while the keyboard is up
(WindowInsets.isImeVisible), in both the docked and the floating placement. With
the keyboard closed the page keeps the whole area.

## Android writing page in the app · 2026-12-19 · Model: SubQ Savant 1.4 Free

The main Android app now opens notes in the shared writing page: WritingHost and
EditorPage moved from the A2 preview source set to main, the writing screen is a
shared ui/WritingScreen, every variant packages the editor assets, WebKit is a
normal dependency and a PAGE_EDITOR build flag decides the page. The instrumented
test build keeps PAGE_EDITOR=false, because Compose tests drive the plain source
box while the WebView page gets its device checks (docs/testing/ANDROID_A2.md).
The A2 preview keeps its launcher activity. Not yet run on a device in this
session; the editor/ sources were not touched.

## Android M3E audit · 2026-12-19 · Model: SubQ Savant 1.4 Free

Audited the Android interface on main against Material 3 Expressive: every type
role mapped to Roboto Flex, one spacing scale, theme roles for shape, colour and
motion, and Haze preview-only on a stationary header with the list as its source.
Two deliberate deviations (inline search field, baseline ListItem) and minor notes
are in [the audit](testing/ANDROID_M3E_AUDIT.md). The Android plan's "Maintain API
26" line now follows D-108's Android 12 minimum.

## Android list swipe and row polish · 2026-12-19 · Model: SubQ Savant 1.4 Free

Note rows swipe with Material's SwipeToDismissBox: right pins or unpins, left
deletes with Undo; the note menu remains the accessible alternative. A row shows
the folder only when two results share a title, otherwise one preview line. One
EmptyState serves the library, an empty search and Recently Deleted. Covered by
a new screen test; not yet checked on a phone.
## Session handoff · 2026-12-19 · Model: SubQ Savant 1.4 Free

**Done today.** Merged PRs #13 (AL-4 sync through PSC), #18 (Android product plan), #25 (.gitattributes), #28 (editor F7), #29 (M3 Expressive interface pass, Android 12 minimum as D-108) and #30 (Pin/Unpin in the note menu). AL-4's independent safety review found a real hold-release bug (D-030 and D-027 released on a stale full reconcile); it is fixed with one `SawEverything`/`sawEverything` predicate on Windows and Android and covered by the extended incomplete-sync test. The owner did the A4 device step and chose to skip the remaining physical checks (A5, A8, Windows Part B): the Windows checklist stays a beta gate, the returning-note issue stays an AL-5 blocker and D-024 stays an AL-5 blocker.

**Open next.**
- PR #31 (List): swipe right pins, swipe left deletes with Undo, shared EmptyState. Its last watched run reported every job green, but the final verdict could not be read because the GitHub API rate limit was exhausted (it resets within an hour). Next: confirm that run, merge current `main` (which now has AL-4) into `android/list-swipe`, resolve the conflicts in `NotesScreen.kt`, `Components.kt` and `strings.xml`, rerun CI, merge and delete the branch and worktree.
- M3E audit, after the List batch: contained search bar versus the inline field, expressive list item, theme/edge-to-edge polish, and an accessibility pass (TalkBack, large text, contrast).
- AL-5 (`claude/al-5-beta-prep`): holds real unique work on an old AL-4 base. A merge conflicts in 27 files and a cherry-pick attempt conflicted on the first commit, because AL-4 reached `main` as one squashed commit. It needs a dedicated session to bring it onto `main` carefully, rebuild and verify (it contains a .NET 10 upgrade), then open a PR.
- PR #24 (editor J16) and #27 (Mac F7) belong to other active sessions; #27 had uncommitted edits in `SettingsWindow.swift`, so both were left alone.

**Device state.** The Pixel 7 runs the AL-4 build (only commonplace package; the A1 and W1 previews were removed). Its pre-reinstall data is backed up at `/private/var/folders/sl/m8fllddx56ggx385w2tggzt80000gn/T/opencode/pixel-main-data-2026-12-19.tar`, and the installed app holds the synced test library (28 notes, repository `infothroaway-source/commonplace-sync-test`, branch `commonplace-al4`).

**Environment.** This Mac has no Java or Node, so Android and editor checks run only in CI. The GitHub API rate limit was exhausted around 22:33 UTC on 2026-12-19.

## Android pin actions · 2026-12-19 · Model: SubQ Savant 1.4 Free

The note menu in the Android library and the open editor now offers Pin/Unpin,
using the core's existing pin API. The list refreshes after the change, so a
pinned note moves under Pinned and returns to its date when unpinned, and a
failed pin has its own message. Covered by a new instrumented test; not yet seen
on a phone.
## Android interface and minimum SDK · 2026-12-19 · Model: SubQ Savant 1.4 Free

The owner raised the Android minimum to Android 12 (API 31, D-108) and asked for
an M3 Expressive pass over the interface without touching the editor. CI now
tests API 31 and API 37 emulators. The theme maps every Material type role,
including the emphasized ones, to Roboto Flex, and the 4 dp spacing scale has
named steps instead of arithmetic. Navigation uses Material Symbols icons.
Details fill in as the batch is verified; see the open PR.

## Mac F7 small fixes · 2026-12-19 · Model: SubQ Savant 1.4 Free

Branch `mac/f7-small-fixes`, Mac app only (the editor is another session's).
- **J19 (owner):** the reset is now a "Use Inherited Value" item inside each menu (and the top of the font list), as the owner chose. Every menu ends at the row's right edge and nothing moves. Stepper rows keep their arrow (no menu). HIG Layout checked; no HIG pattern exists for a revert control beside a menu.
- **J10 (owner):** Settings › General has an Appearance menu (Light, Dark, System), sharing one list with View › Appearance Mode. Seen: Dark turns the window, the note page and Settings dark; Light restores them.
- **J11 (owner):** long font names stay on one line with an ellipsis on the Font row and in the list. The hard-coded 130-point cap and the hidden-text trick are gone.
- **J18:** the sidebar minimum is 170 (was 150), so "Recently Deleted" is not truncated.
- **Settings (J22):** now a sidebar window (`NavigationSplitView`) with General, Writing, Appearance and Shortcuts, the shape System Settings and Craft use, so future panes fit; the sidebar runs into the titlebar so the traffic lights sit on it. General keeps the Appearance mode and word count; Writing has Focus and swipe. The duplicate "Appearance" header is gone and "Window Title" is "Toolbar". Seen in the running app: all four panes.
- **J17 checked, no change:** the blue checklist button is the standard on-state of a toolbar toggle (monochrome in a paragraph, blue inside a checklist line); the HIG allows it.
- **J7:** the editor's `{ type: "leave" }` message (Escape with nothing left to close) now focuses the note list. A host-side handler on the raw key was tried and dropped: WebKit sends the native cancel command even when the page consumes the key. Seen: a selection keeps the first Escape in the note, the second goes to the list.
- **J20:** the page now stays below the toolbar, so the strip shows the paper colour through the toolbar instead of a white bar; the unused paper edge fade and its token are removed. Seen: the strip matches the page colour.
- **Verified:** 136 logic tests passed, Swift format clean, and each change seen in the built app on a throwaway library (alignment frames read from the accessibility tree: all pop-ups end at the same x).
- **Not verified:** a very long font name on the Font row was not pictured (IBM Plex Sans was), and the app self-test does not start on `main` (the page reports ready but sends no states or colors), so a second model should re-check the Mac fixes.

## Agent rules tightened · 2026-12-19 · Model: SubQ Savant 1.4 Free

Rewrote `AGENTS.md` for shorter, higher-signal AI coding: read-first list with document precedence, workflow rules (real product, no vibe coding, bounded research, no hard-coding, risk-proportional verification, approved batches, ask-before rules), non-negotiables, design rules and definition of done. No policy change; same constraints, less prose.

## Design consolidation · 2026-12-19 · Model: SubQ Savant 1.4 Free

Consolidated the UI/UX research into [design direction](DESIGN_DIRECTION.md) (principles, typography, motion, research index), [desktop](DESIGN_DESKTOP.md) and [mobile](DESIGN_MOBILE.md) design docs. Catalogued the owner's 39-pin Notes App Design Pinterest board in `docs/design/inspiration/` as compressed reference copies; full-size originals can stay in Drive. Added a Design rules section to `AGENTS.md` and an Android design pointer in `apps/android/AGENTS.md`. Archived `PREPLAN.md` as not in active use. Documentation only: no product, format, dependency or code change.

## J16 block drag spec · 2026-12-19 · Model: SubQ Savant 1.4 Free

Prepared [the block drag and drop spec](specs/EDITOR_BLOCK_DRAG.md) for the owner's F7 item J16: expected behavior, an 89-case matrix with priorities and what is already covered, the open decisions and a development brief. Documentation only: no editor, product, format, dependency or bridge change. The owner decided the move shortcut is `⌘⇧↑↓` and that reordering and nesting run in one batch; five smaller questions remain in the spec. Nothing has been sent to Sonnet.

## Android List L1 · 2026-12-19 · Model: GPT-6 (version not exposed)

Ready for coordinator review on `codex/android-list-l1` at implementation
`00083342e13297b80ef869cfd4bb5e63cde7777e`. Native sticky headings keep date groups
and Results visible. The List restores the scroll position or retains a nearby
match after editing. Both lint targets and all 23 app tests passed on Android 17.
Android 16 passed a launch and scroll smoke check. The measured viewport trades
A1's scroll-through blur for native heading placement. See the
[preview checks and limitations](testing/ANDROID_LIST_L1.md). Next are independent
review and physical-device accessibility. Use the A1 preview with synthetic notes.

## Android A1 · 2026-12-18 · Model: GPT-6

Owner update, 2026-12-18. Prioritize roughly Android 15–18 for evaluation. The
revised APK passed launch and search on Android 16. Android 17 has Pixel and emulator
evidence. CI still runs API 26 and 37. Keep both until a separate coverage decision.
The priority does not set a minimum or maximum SDK.

Ready for independent review on `codex/android-a1`. Initial implementation `80af770a458338bc2bde1708da74391266ee1b84`
from M2 `042dc66`. [Install the separate preview](../apps/android/README.md#a1-evaluation-preview)
and see [verification and limits](testing/ANDROID_A1.md). On Pixel 7 the two Trip results
are identifiable by folder and Back restores the exact view. Both lint targets, 21 app
and 96 device core tests passed. The API 37 emulator retained the edit after restart.
The owner confirmed search on the Pixel. API 26 passed four screen tests. The launch
keyboard fix was checked on API 26 and installed on the Pixel. API 37 backup and
simulated transfer checks passed. TalkBack speech, x86_64 CI and independent review
remain open. Local checkpoint only under the owner's no-publication
instruction. Keep W1, PSC, real data, merging and release separate.

Updated 2026-12-14. Plan: parallel reliability (AL-1–AL-5) and product delivery in [development plan](DEVELOPMENT_PLAN.md) (D-014, D-036), not the old Mac-first sequence. Confirmed design directions and unresolved proposals are in [desktop](DESKTOP_DESIGN_RESEARCH.md) and [writing](WRITING_EXPERIENCE_RESEARCH.md) research. D-037–D-044 govern the current W1 writing scope.

**M1, 2026-12-14 · `claude/m1-macos-foundation` · Model: GPT-6.**
The native [Mac app](../apps/macos/README.md) is ready for [owner checks](testing/MAC_M1_CHECKLIST.md)
with synthetic notes. Local Apple Silicon build using Swift 6.4.2, SDK 26.5 and the
universal Rust core. Core fmt, Clippy and 60 tests passed on macOS. Strict Swift
formatting and direct Swift compilation passed. Isolated native probes exercised
editing, undo/redo, switching, recovery, conflicts, delete/restore, large notes and
mixed breaks. [PR #16 CI on 1fc25ae](https://github.com/INFORMATION89/Commonplace/actions/runs/49352903663)
passed the five non-Mac jobs and Mac core tests. Xcode could not link the
test bundle. Added the missing library search path to project.yml. Verified
Debug and Release paths in the generated project and reproduced the failure
then linked both architectures locally. Full Xcode and XCTest on the corrected
head still need CI. Check the PR before merge. Independent safety
review and owner acceptance remain required. The preview is ad-hoc signed and
unsandboxed. Very large edits still run on the main thread.


**M2, 2026-12-17 · `claude/m2-mac-writing-app` · Model: Claude Sonnet 5.5.**
One native Mac app for everyday writing on an isolated evaluation library ([README](../apps/macos/README.md),
contract [EDITOR_HOST.md](specs/EDITOR_HOST.md), D-053). Core adds looks and attachment files; the editor
implements the contract (sessions, revisions, `take`/`saved`, looks, pictures); the Mac app has the W1 window plus
a native sidebar with date groups, search and Recently Deleted, and one asynchronous notes queue.
- **Deleted:** the NSTextView editor, `LineEndings.swift`, the separate `editor/mac` app, the old XCTest model tests.
- **Checked here (Command Line Tools):** core fmt, clippy, tests; editor lint, build, 82 unit tests and the browser suites
  (27 library tests); 87 logic tests; the self-test app (34 window checks, simulated input and real mouse clicks);
  the built app run on a throwaway library by hand through the accessibility tools: browse, open, type, quit from the menu,
  relaunch, text and last note return; a probe drives the real window, page and library through the review's cases (all pass).
  Second review (looks base kept when the file changed elsewhere, autosave never renames, quit asks once for an unwritten title or looks, refresh closes with `leaving`, recovery copy keyed by session, message card at the bottom centre; 97 logic tests, 27 library browser tests). The self-test's message and full-screen checks run with `COMMONPLACE_DATA_DIR=<throwaway folder>` (and `SELF_TEST_SIDEBAR=hidden`); without a library the message check prints NOT RUN.
  Measured on 1,000 notes with the probe: one save 100 → 40 ms (main thread stalled 63 → 25 ms); 100 switches 2.5 → 2.8 s; the real app idles at 0% CPU
  (the probe's own 3–4% reading is the probe, as in the old build).
- **Not checked here:** Xcode project, XCUITest (`UITests/SmokeTests.swift`, the M1 CI failure is fixed by using identifiers
  instead of the combined row text) and the Release build run only in CI.
- **Contract gaps found:** `take` also returns `place` (needed to restore the reading place); the looks-file `Changed` result is
  handled by adopting the new base and warning, so `saved` needs no `looksFile`; a note without an id whose line endings are mixed
  loses its per-line endings on history restore (uniform endings are safe).
- **Decision numbers:** D-050 appears twice in `docs/DECISIONS.md` (W1 refinement choices 2026-12-16, and E1 "Note list
  previews and local search" 2026-12-13). Fixed in M2-F1: the E1 entry is D-054 (other branches that reuse D-045 to D-052 reconcile at merge).
- **Review corrections (same day):** leaving, quitting and reloading always ask the page for text, title and place (`take`);
  `open`/`close` carry `leaving` and the page answers `behind` if it holds anything newer; queued steps check their session when
  they run; Undo is never replaced by a later open; text kept from a failed save is written to a recovery copy before the page
  restarts; quitting with a silent page is cancelled once; no looks are written after a failed read, and text goes before looks;
  messages and Undo show over the writing area; the sidebar has the standard toggle; the search words live in the model; a save
  updates one list row (its preview is read again when the app becomes active, on search or on a new note). Each fix has a test
  that failed before (`Tests/ModelReviewTests.swift`).
- **Next:** owner tries the evaluation build; independent safety review; Windows must supply what EDITOR_HOST.md lists.

## M2 editor batch 8 (Claude Sonnet 5.5) · branch `claude/m2-editor-batch4`

Handle appears only near the left margin, focus mode dims the title, scrolling up past pictures no longer jumps (D-073). Next: Opus checks all three in the real window, especially the owner's scrolling video case. Still open: emphasis while editing a table cell.

## M2 editor batch 6 (Claude Sonnet 5.5) · branch `claude/m2-editor-batch4`

H3 focus fade and typewriter glide, table command titles, the bullet's caret position, hint toast and Tab checked (D-072). Next: Opus checks the focus motion and the bullet in the real window.

## M2 editor batch 5 (Claude Sonnet 5.5) · branch `claude/m2-editor-batch4`

G2 table row and column grips (select, Delete, drag; `context` gains `tableLine`), G3 thin picture ring, G6 fades for "+", grips and the ring, G4 measured: empty and text lines have equal height, the one-line shift under a table is the required separator (D-071). Next: Opus checks grips, the ring and hover fades in the real Mac window; the Mac session maps `tableLine` to its menu.

## M2 editor batch 4 (Claude Sonnet 5.5) · branch `claude/m2-editor-batch4`

E1 top drop and no fade on cancel, E2 smaller see-through card with no caret and one measured landing, E3 tables (thin outline, no caret or bar outside, "+" for column and row, handle while editing, right-click opens the cell so `table.*` apply), C6 marker height (D-070). C5 and C8 guards pass and could not be made to fail; C9 and C10 still open. Next: Opus checks the drag, tables and list selection in the real Mac window.

## M2 Batch 9, Mac shell (Claude Sonnet 5.5, branch `claude/m2-mac-shell-339c6e`; D-104, D-105)
Done: focus mode keeps the page width; system-only column motion; cross-fade removed.
Open: not seen running (lint, logic tests and build only). To check: the motion, clicks and scroll in the side bands, the self-test (not run or updated).

## M2 Batch 8, Mac shell (Claude Sonnet 5.5, branch `claude/m2-mac-shell-339c6e`; D-100 to D-103)
Done: native swipe restored; new swipe settings form; slash list closes on scroll, inset highlight; full screen no longer shows a white bar over a tinted page.
Open: the slash list's close on scroll was not driven by a real scroll; the settings form was not pictured; focus mode's transition is unchanged (investigated only: the web page relayouts while the columns resize, so the text jumps. Proposed: hold the web view at its final width for the length of the animation, with an ease-in-out curve).

## M2 Batch 7, Mac shell (Claude Sonnet 5.5, branch `claude/m2-mac-shell-339c6e`; D-096 to D-098)
Done: own swipe on the note list (rubber band, spring open and close, fade-in of the buttons, full swipe runs the first action, click or scroll closes, VoiceOver custom actions, Reduce Motion slide); slash list as a standard popover; the floating bar's tooltip ("Bold ⌘B") removed.
Open: the swipe was driven only by the self-test (a row opened and closed in code), never by real fingers, so its feel, speed reading and sign of the scroll deltas need the owner's trackpad; the pin ghost line is still only mitigated (not reproduced).

## M2 Batch 6, Mac shell (Claude Sonnet 5.5, branch `claude/m2-mac-shell-339c6e`; D-089 to D-092)
Done: H4 and H3 (focus mode keeps one toolbar button; columns fade with the slide; the page cross-fades), H2 a and e (swipe actions in Settings, click away returns the row), H1 (one Color Use slider; chrome stays plain), font preview revert (coalesced style calls), inspector percentage width fixed, table menu puts Delete Row or Delete Column first when `tableLine` is set.
Open: H2 b to d (blur, springier swipe, bounce back) need our own swipe tracking; the shortcuts, colour palette and glass menus are not unified to one material (needs a side-by-side look at a real window); the ghost line above "Today" is mitigated, not confirmed; the focus transition was not seen on a real screen.

## M2 Batch 5, Mac shell (Claude Sonnet 5.5, branch `claude/m2-mac-shell-339c6e`; D-084 to D-088)
Done: G1 palette with no results (room, suggestions, regular tinted glass); G5 one `MessageCenter` for every message (the page's brief words included; the old toast is gone); G6 motion (palette, capsule, focus slide; timings in `Timing`); G7 focus exit button in the top corner; G2 flat grouped table menu from `AppConfig.tableMenu`.
Open: the ghost line above "Today" while Pin animates is only mitigated (no separator above a heading), not seen fixed on screen. Making Delete Row or Delete Column first for a selected row or column needs the editor to report it in the `context` message; not built. The table menu shows the page's titles ("Add Row Above"), not "Insert Row Above".
Not checked: real-hardware motion, Reduce Motion, pre-macOS-26 fallbacks.

## M2 Batch 4, Mac shell (Claude Sonnet 5.5, branch `claude/m2-mac-shell-339c6e`; D-080 to D-083)

- **A (message):** one-line glass capsule (`NSGlassEffectView`, material before macOS 26) with a plain Undo and a ×; goes by itself after `AppConfig.undoMessage`, held while the pointer is over it; VoiceOver announces it; visible with columns hidden and in focus mode.
- **B (⌘K):** Spotlight-style glass panel; Recent / Suggested when empty; Notes then Commands when typing, best match first; commands are the menu bar's own items with their own validation (new: Pin/Unpin Note ⇧⌘P, Show in Finder, View › Focus, View › Appearance Mode). Recent notes are in memory only (no new storage). Closing ends the field's typing and hands the keyboard back (and tells the page to focus).
- **C (focus):** View › Focus: Enter/Leave (⇧⌘F), Hide Interface, Emphasize Paragraph, Typewriter Scrolling; remembered; exit capsule at the top edge; exact restore; Reduce Motion respected. `editor/` untouched.
- **D (list):** window-coloured list, header (place, count, search) at the top of the column (not an accessory) with the list below it, bold sticky headings, inset separators, rounded selection (accent/grey).
- **Tested:** `PaletteTests` (ranking, disabled commands vanish, recent order) and a hold-the-Undo model test; self-test checks for A, C, D and B pictures (light and dark, library mode on a synthetic library, and no-library mode).
- **Not verified:** a real ⌘K press and real Escape after the palette on hardware (in the self-test the app is not truly in front, and Escape in the page stops working after the palette opens; the palette check therefore runs last and does not assert Escape in the page); real pointer hover on the capsule and the top edge (simulated); Reduce Motion on screen; the pre-macOS 26 fallbacks (material instead of glass, header inside the column).
- **For the editor session:** with hide interface off, the page has no Escape to leave focus mode (it only handles Escape while its `chrome` flag is on). Nothing else was needed from `editor/`.
- **Note:** `editor/dist` was copied from the owner's M2 F2 build (no Node on this machine), so the self-test ran against that page.

## M2 Batch 3 (Claude Sonnet 5.5)

- **Done:** Escape never moves focus (closes what is open, then collapses a selection; the editor's own keymap; the Escape key monitor is gone); ⌘Return ("Go to Note List" in the Note menu) focuses the open note's row. The title is as Apple Notes (D-061): list header with place and count, Saved/Edited in a fixed-width toolbar slot, window title hidden; breadcrumb, its tokens and the `titleVisible` event removed. The list is an AppKit `NSTableView` with native swipe (Delete first, then Pin/Unpin) and animated row moves from a diff (`ListRow`, `ListChange`); no whole reload after Pin, Unpin, Delete, Undo or search.
- **Tested:** editor keyboard test (selection collapse, no focus move); 121 logic tests (diff cases, 300 random list pairs, place/count); self-test: row actions order, pin without reload, search; Escape and ⌘Return in the three-columns check; light and dark self-tests 0 failures.
- **Pictures (C11–C14, D-062):** widget identity by address with remembered proportions (no resize on redraw), drag a picture to move it (document-level pointer tracking, because the picture's element is replaced while lifted), no caret on a picture line (`on-picture`), no bars, width only while resizing, two quick edge presses open sizes. Browser test in `editing.cjs`; existing size tests moved from the badge to the edge. **C5, C6, C8 not reproduced** (guard tests for C5 and C8 pass in Chromium; C6's selection box is shorter than the line in every list, not extra lines above); C9, C10 no repeatable case. Real-window check needed for C5/C6/C8 and the picture drag.
- **Not verified:** a real two-finger swipe and its button colours on macOS 26 (the actions set their own colours; not captured), real-hardware ⌘Return/Tab loop, a faint ghost above the first group heading seen once in a frame during a move.
- **Test-order note:** the palette check leaves the app swallowing Escape until the next window activation in the test harness; it now runs after the Escape check. Not seen outside the harness, unverified on hardware.

## M2-F1.1 and Batch 2 progress (Claude Sonnet 5.5)

- **F1.1 done:** breadcrumb hand-over animated (width, opacity, rise; Reduce Motion: opacity only), state label at the width of the wider of Saved/Edited, 150 ms cooldown in the page.
- **Batch 2, done so far:** D (⌘K command palette: commands then notes; Add Link is ⇧⌘K; ⌘/ removed so there is one shortcut) and E (C7 paste of bullet-glyph and rich-text lists, with tests; C5, C8 not reproducible in the real window; C6 only partly; C9, C10 no repeatable case).
- **Batch 2, also done:** A (sidebar | note list | note; hide states for the sidebar and the note list, remembered; View › Show or Hide Note List ⌥⌘L; Search Notes brings the list back) and B without pins (right-click: Open, Rename, Show in Finder, Delete; swipe left: Delete, a full swipe deletes with Undo).
- **Batch 2 finished:** ⌘F follows focus (list or note); Esc is two-step (note, then list); the "…" menu keeps only note commands (library commands live in the sidebar); the Find-in-note "×" is gone; columns collapse by themselves when narrow (sidebar first, then list; the person's own hide choice is not overwritten) and column widths are remembered; the toolbar's sidebar button and breadcrumb sit over the note column. **C done (🔒 needs independent review):** pins and date grouping are in the Rust core (`vault/pins.rs`, `.commonplace/pins.txt`, tests in `core/crates/commonplace-core/tests/pins.rs`, CORE_API updated); the Swift date-grouping code is removed (its tests now run against the core); Pinned group at the top, Pin/Unpin in the right-click menu and on a left swipe. A note that has never been edited cannot be pinned (it has no id in its file; the core never rewrites a note for a pin) and its Pin item is greyed.
- **Review round (Opus):** Escape with the command list, selection tools, palette or a popover open now only closes it (decided before the key; self-test added); the swipe is Delete then Pin on the trailing side, a full swipe deletes (A9/D-055); the pins file is never read past `MAX_PINS_BYTES`; the list's groups are stored, not worked out at every redraw (refreshed when the list or pins change, so also when the app becomes active; a window left open across midnight regroups at the next refresh); the autosave name and the note-menu items are named in one place. A flaky Android API 26 step (`test-core-on-device.ps1` read an empty processor type just after boot) now asks again up to 10 times.
- **Also:** `AppConfig.pageLoad` (20 s) only bounds how long opening a note waits for the page; quit and saving keep the 5 s bound, with a self-test that proves it.
- **Unverified:** a real ⌘K key press (self-test proves menu ownership and runs the item), swipe and right-click on the list by hand, Reduce Motion on screen, XCUITests (CI only), C6 (selection box 23 vs 30 px line is not fixed).

## Platform branch audit · 2026-12-18 · Model: SubQ Savant 1.4 Free

Audit of local branches and `origin` refs. `origin/main` is `badcaf2` (2026-12-12); a fetch on 2026-12-18 confirmed it and added `docs/android-product-plan`. Keep the workstreams below. The local, fully merged `claude/al-1-al-2-windows-local-notes` was deleted earlier; nine merged or patch-equivalent `origin` branches were purged after owner approval, and remote-tracking refs were pruned. 20 `origin` branches remain including `main`.

- **Android:** `codex/android-a2` is active with 22 uncommitted status entries (26 files) at `3a2eae0`; commit them in that session before any cleanup. `codex/android-list-l1` (`68e11bd`) awaits review. Keep `codex/android-a1` as the base and `codex/android-research` for planning, plus remote `docs/w1-android-trial`.
- **macOS:** keep `claude/m1-macos-foundation`, the M2 branches `claude/m2-mac-writing-app`, `claude/m2-mac-shell-339c6e`, `claude/m2-editor-batch4`, and integration `opus/m2-merge`. The local duplicate `claude/m2-editor-4e1a06` (same tip as `m2-mac-writing-app`) was deleted.
- **Windows:** AL-1/AL-2 are merged in `main`; `codex/cross-platform-line-endings` is the only unmerged Windows-specific branch.
- **Shared/reliability:** keep AL-4 (`claude/al-4-psc-sync`, `codex/al-4-acceptance-audit`, `claude/vigilant-ritchie-63vhxg`), AL-5 (`claude/al-5-beta-prep`), W1 (`codex/w1-writing`, `codex/w1-recovery`, `codex/writing-editor-proposal`), E1 (`claude/e1-everyday-notes`) and the planning branches.
- **Purged on 2026-12-18 with owner approval:** `ccr-46acdf69-sgozb9`, `chatgpt/windows-android-sync-alpha`, `claude/al-1-al-2-windows-local-notes`, `claude/al-3-1-android-storage`, `design/desktop-direction-research`, `docs/reconcile-product-plan-2026-12-08` and `planning/licensing-editor-updates` (already merged into `origin/main`), plus `docs/human-first-ai-product-philosophy` and `research/preliminary` (patch-equivalent content already in `main`, checked before deletion).

## Shared editor data-loss warning · 2026-12-18 · Model: GPT-6

A2 reported corruption after first-save ID insertion. Reserve the separator fix in
`editor/src/markdown.mjs` and its regression in `editor/test/library.cjs` for
`codex/android-a2`. Coordinate with the editor owner before parallel edits.
The affected sources match across `3a2eae0`, `aff46b4` and `49063bb`.

Independent synthetic Node check on `3a2eae0` using the installed CodeMirror
packages and unmodified editor modules. Type one character at the end, prepend
three LF-terminated ID lines using a non-history transaction and `endingsAt`,
then serialize immediately after each command. Single-line, mixed-ending and
LF bodies each matched exactly on insertion. Undo produced three literal
`undefined` strings in each case. Redo matched in this sequence. A save between
Undo and Redo could persist corrupted text. This check did not write a note.

History restores the pre-insertion array of separators after the document has
gained lines. Existing tests check an ID prefix after Undo and CRLF before Undo.
Require complete byte comparisons after each history step, including a mixed
body, delayed save and another edit. Recheck the fix independently before merge.
Never mask the mismatch by defaulting all missing separators to LF.

## List and Canvas · 2026-12-18 · Model: GPT-6

The owner confirmed both experiences on Android and desktop. The [L1 brief](ANDROID_LIST_L1.md) reserves the list screen and a dedicated test for a separate Android session based on A1. A2 retains the navigation shell, session and store. The
[comparison and list brief](LIST_AND_CANVAS.md) identifies a list-only improvement
for separate ownership while A2 proceeds. Pin actions touch the active A2 session
and store files. Coordinate before editing them. No Home rollout or new coding
session started.

## Android Home · 2026-12-18 · Model: GPT-6

[Mobile Home comparison](ANDROID_HOME.md) proposes a readable view into a shared
arrangement, named jumps and explicit placement. No implementation approval.
Next design questions are direct opening versus selection and where quick capture lands.
Keep this work separate from A2.

## Android writing research · 2026-12-18 · Model: GPT-6

[A2 brief](ANDROID_A2.md) compares the A1 checkpoint `3a2eae0` with M2 `49063bb`.
A1 reports local verification and awaits independent review. This branch contains
research only. The owner approved A2 and AndroidX WebKit for the existing A1 session. A2 has started from `3a2eae0`.
For `codex/android-a2`, reserve `editor/src/main.mjs`, `editor/src/host.mjs` and
`editor/build.mjs` for the minimal Android transport and packaging changes.
All three match `aff46b4` and `49063bb` at coordination time. No pending changes
in the editor or integration worktrees at this check. Keep the existing behavior,
avoid importing unrelated batches and seek approval for any new bridge calls. Test late saves, renderer loss, keyboard insets
and native slash dismissal. The [modern Android follow-up](ANDROID_A2_MODERN.md)
prioritizes Android 15–18 without changing the minimum SDK or CI. An isolated
editor check found Enter can invoke a command after a native-only dismissal.
Verify title focus and dismissal on device. No API, app, editor or PSC changes here.

## Android research · 2026-12-18 · Model: GPT-6

[Mobile comparisons and Android proposals](ANDROID_RESEARCH.md) reconcile M2 through
`042dc66` with the older main checkout. The [A1 coding brief](ANDROID_A1.md) uses that M2 base for a separate
Android worktree. The owner approved A1 including dependency upgrades. The A1 session records build verification in its own branch.
The phone swipe interaction and blur over the editor remain unverified.
The [workflow proposals](ANDROID_RESEARCH.md#where-commonplace-can-improve-the-mobile-workflow)
start with distinguishing duplicate titles and keeping search context as results change.
This branch contains documentation only. Existing safety and review gates remain in force.

## Done

**M2-F1 fix batch (2026-12-17, Claude Sonnet 5.5, PR #17).** From the owner's M2 feedback (sections B–E). Done:
- **Look:** font and palette lists show the panel's own surface; the card and the brief message use the toolbar's glass, from named surface tokens (`Surface`: glass bar, popover, card, menu; own corner sizes); Keyboard Shortcuts is a standard grouped Settings form; the reset arrow has a fixed slot and fades in; the Font popover is anchored to the whole row.
- **Window:** title is the note's name, subtitle is Saved or Edited (also when scrolled); double-clicking the title puts the caret, with the text selected, in the note's own title.
- **Focus and toolbar:** Focus is one on/off item in "…"; its options are in Settings. The selection bar fades out (none with Reduce Motion) and hides only after 24 px of scrolling (`motion.toolsHideScroll`). The click hint toast and its setting are gone (D-058).
- **Editor (each with a browser test):** Tab in a plain paragraph keeps focus (Escape then Tab leaves); sliders compare with the last chosen stop (`StopTracker`, 5 unit tests); font preview restores when the pointer leaves the list; a lone "-" marker never jumps; the "/" menu highlight follows the pointer.
- **Spelling (D2):** underlines never showed because WebKit reads the app default `WebContinuousSpellCheckingEnabled`, which was unset; the app now registers it as on. Seen in a real window.
- **Transitions (D3):** line and paragraph spacing glide 180 ms keeping the reading place; the column cross-fades 150 ms; none with Reduce Motion; a new change interrupts the old (`motion.spacingMs`, `motion.columnFadeMs`). Layout cost measured about 3–5 ms.
- **Breadcrumb title (B8 amendment, D-060):** the window title is folders › name (library-relative only), Saved/Edited subtitle; the name fades in when the page's own title scrolls out (new `titleVisible {session, visible}` event with a two-edge gap; owner-approved bridge addition). Long paths shorten in the middle; VoiceOver reads the full path; folders are display-only until Batch 2. Tested: 8 logic tests (root, nested, outside move/rename, truncation, spoken path, session/stale/note switch), 1 browser test (once per change, hysteresis, note switch, closed note). Pictures of nested and root notes, name hidden and shown, and the title at the toolbar edge are in a real window (self-test library mode with seeded notes). The page's coordinates already start at the toolbar's bottom edge, so the name appears only once the title is fully under the bar (8 px, `titleEdge.out`) and goes as soon as the title is back below the edge; never both at once. An `inset` call was proposed and withdrawn: it counted the toolbar twice. Reduce Motion not seen on screen.
- **Self-test in library mode (diagnosed):** the typing failures were the checks, not typing: they gave the page its own note with `note`, which a window with a library does not allow. Typing and editing checks now open a new library note and all pass in library mode; checks that need their own notes report NOT RUN there.
- **Docs:** [LIBRARY_UI](specs/LIBRARY_UI.md) (spec only), [KNOWN_MISTAKES](KNOWN_MISTAKES.md), D-055 to D-059, duplicate D-050 renumbered (E1 entry is now D-054), planned core additions in CORE_API. Three columns, Pin, the core move and the command palette are **not built** (Batch 2).
- **Known gap:** none open for the self-test; see the library-mode note above.

**AL-3.1, Android storage foundation and minimal app** (PR #11 merged with owner approval, commit `135e8e4`; [PR CI](https://github.com/INFORMATION89/Commonplace/actions/runs/48011223786) and [merge CI](https://github.com/INFORMATION89/Commonplace/actions/runs/48012960304) passed):

- Core: Recently Deleted and never-replace rename on Android (D-019, D-020).
- Android app: notes list, plain editor with autosave, Recently Deleted
  ([build and install](../apps/android/README.md), D-021).
- Passed on a Pixel 7 (Android 17 **beta**): the core's own tests and the app's 17
  instrumented tests. In CI the 17 tests and the backup check passed on API 26 and
  API 37 emulators.
- CI problems found and fixed on the way:
  - The runner's command-line tools (12.x) created the API 37 emulator with
    `target=android-0`, which crashed Android's own graphics process. CI now
    downloads a pinned newer version and checks the target.
  - API 26 names its local backup transport differently.
  - The backup check counted a lone `0` from a one-file search as a leak.
- [Owner checklist](testing/AL-3_OWNER_CHECKLIST.md): owner physical-device
  acceptance done on the Pixel 7, 2026-12-08, with no feedback.
- PSC Android package loads ([PSC_SDK.md](PSC_SDK.md)), which completes AL-1.

**AL-2** (Windows app and shared core) was merged into `main` with owner approval
(PR #10, merge commit `0db127b`). The owner tested its
[checklist](testing/AL-2_OWNER_CHECKLIST.md) on Windows. Decisions D-015 to D-018.

## Next: AL-4 state (read this first)

1. AL-4 (PSC sync) is in [PR #13](https://github.com/INFORMATION89/Commonplace/pull/13). Follow its sync contract, acceptance evidence and outstanding review gates on that branch; do not infer acceptance from this document.
2. The reconnect fix is in [PSC #94](https://github.com/INFORMATION89/Personal-Systems-Coordinator/pull/94). Review, merge, pin update and Pixel acceptance remain pending. See the AL-5 branch for the integration checklist. Windows physical checks are deferred.
3. W1 completion (D-047, D-048) is ready for owner evaluation on `codex/w1-writing`. See below. Do not modify PSC or overlap AL-5.

4. M2, the usable Mac app, is in [PR #17](https://github.com/INFORMATION89/Commonplace/pull/17) on `claude/m2-mac-writing-app` (D-053; see the M2 entry at the top). Keep practice notes and the evaluation library isolated; D-051's temporary Mac priority applies.

### W1 completion (2026-12-15)

[PR #15](https://github.com/INFORMATION89/Commonplace/pull/15) · `codex/w1-writing` · [results, audit and open contracts](testing/W1_COMPLETION.md) · [owner checklist](testing/W1_OWNER_CHECKLIST.md) · [how to build and test](../editor/README.md)

- Done: editor corrections, full approved Markdown set, native Mac window, search, command and shortcut system, typography, palettes and focus, updated Android preview. Synthetic notes and temporary state only.
- Next: run `bash mac/build.sh --test` on an unlocked Mac, then the owner checklist, Pixel with Gboard and TalkBack, VoiceOver, independent review and CI.
- Risks: the assembled Mac app was tested with simulated input behind a locked screen, not by hand. Storage, section anchors, pictures and the real-note bridge need owner decisions before M2. No merge or release.

Model: Claude Opus 5.5 (claude-opus-5-5)

### W1 refinement (2026-12-16)

[PR #15](https://github.com/INFORMATION89/Commonplace/pull/15) · [refinement notes](testing/W1_REFINEMENT.md)

- Done: reading place kept on style changes, portable test keys, Mac CI app and build downloads, toolbar toggles and inspector button, one Attach File action with safe names, picture/card switch and size badge, relative spacing and column sliders, font search, slash-list scroll bar.
- Reviewed and corrected at `db57b12`: the line being read holds through spacing changes, search always takes the keyboard, the picture handle keeps it. [All seven CI jobs passed](https://github.com/INFORMATION89/Commonplace/actions/runs/49972512446), with Mac, browser and Android downloads kept until 2027-03-17.
- Next: owner testing on the Mac ([checklist](testing/W1_OWNER_CHECKLIST.md)), then W1 acceptance. Risk: the last full unlocked Mac run was at `dce4521`; later ones ran behind a locked screen, where the real-click check cannot pass. No merge or release.
- Correction review: Model: Claude Opus 5.5 (claude-opus-5-5)

Model: Claude Sonnet 5.5 (claude-sonnet-5-5)

### W1 stabilization (superseded by the completion above)

December 14, 2026 · [PR #15](https://github.com/INFORMATION89/Commonplace/pull/15) · `codex/w1-writing`

- Owner passed the prior Mac checklist and flagged additional W1 issues. M1 and the prior W1 app are untouched. The new **Commonplace W1 Stabilized** uses the M1 window sizes and native SwiftUI toolbar, Writing menu and Edit history. The isolated practice note still resets on close.
- Reproduced a click landing one line low after headings. External margins were outside CodeMirror's measurements. Internal spacing fixes the offset. Cursor animation is paint-only and cancels on pointer selection and geometry changes. Controls wait for mouse or Shift release. A Shift step at a hidden prefix reaches visible text.
- The old build handled a plain Command–Delete in the native event test. The owner's intermittent no-op remains unconfirmed. Reproduced stranded bold markers after line deletion. Repaired word/line deletion across delimiters, separated larger deletions in undo, kept the standard platform bindings and added tests. Parsed selection state now drives mixed, nested and code toggles. [Behavior and reproduction](../editor/README.md).
- Reviewed [CodeMirror keymaps](https://codemirror.net/docs/ref/#commands.standardKeymap), [decoration geometry](https://codemirror.net/examples/decoration/), existing completion support and [Fuse.js](https://www.fusejs.io/). Eight commands share a bounded one-edit matcher and aliases. No dependency added. Kept the approved palette, spacing, column, responsive and motion roles. Removed dead styles and consolidated line, focus, control and layer values. No core, storage, editor bridge or Windows changes.
- Passed lint, 26 Node tests, 23 license notice checks, build and five offline Chrome suites. Verified 78 click targets over 26 displayed rows, both drag directions, keyboard extension and vertical steps, toolbar timing, light/dark, reduced motion, resizing, formatting, clipboard events and Mac shortcuts. Native test passed click and insertion in a quote, input, both delete modifiers, undo/redo, search, source and navigation rejection. Inspected WebKit content snapshots. Verified signing and launch from Downloads. API 36 WebView 133 offline instrumentation passed with the same HTML, SHA-256 `ad2da9392afffc4c417e0220647a0ed9b7f13657dad27df898804a9b87d1e473`.
- **Hold M1 integration.** The background test window could not simulate holding a mouse button. Foreground inspection timed out. Physical Mac dragging, the original shortcut path, system clipboard, context menus, native input methods, VoiceOver, Pixel, TalkBack, Gboard, API 37 and Windows remain unverified here. No additional CI dispatch. Obtain current CI, independent review, owner acceptance and separate host contract approval before M2. No merge or release.

Model: GPT-6

### W1 Batch 1 follow-up (2026-12-14)

Model: GPT-6

- The [Mac WebKit preview](../editor/README.md#mac-practice-app) and Android APK use the same synthetic HTML. Neither opens a vault. Original 7bd021e was recovered locally and backed up separately. Keep the current implementation on `codex/w1-writing`.
- Reproduced the [Android failure](https://github.com/INFORMATION89/Commonplace/actions/runs/49221157837) on API 36, WebView 133. The preview blocked its own document (ERR_INVALID_RESPONSE). Serving just the bundled main file fixed it. The existing instrumentation passed offline, including emphasis and both mode switches. Verified v2/v3 signatures, zero requested permissions and matching HTML. No API 37 rerun yet.
- Mac WebKit smoke passed including blocked navigation. Lint, 19 Node tests and three headless Chrome suites passed. Added shared vault byte checks, Mac keyboard equivalents and a file-drop guard. HTML SHA-256 `ebfe87c510db8c03af2d1896ab4206056e5977155ff88fdcb5bb28ce10c29547`. Earlier hashes below refer to previous builds.
- Next, test on Pixel with Gboard and TalkBack, check VoiceOver, input methods and native menus on Mac, and verify CI on the updated head. W1 acceptance and approval of the minimal host contract must precede M2. No real-note access, sync, merge or release approval.

### Earlier W1 Batch 1 reconstruction (2026-12-14)

Model: exact executing model identifier and variant unavailable, version not exposed

The owner authorized reconstruction of the unavailable 7bd021e baseline, then approved the five CodeMirror 6 packages and build-only esbuild subject to review. D-037–D-044 otherwise remain in force. The older reports in the 2026-12-13 checkpoint concern the former prototype.

- Recover [implementation 811f449](https://github.com/INFORMATION89/Commonplace/commit/811f44901452722cb42560e6e4f015c4e8a63873) on `codex/w1-writing`, based on PR #14 at 89c5544. The earlier cab77d4 checkpoint remains on `codex/w1-recovery`. [Build and tests](../editor/README.md) · [Android host](../apps/android/w1/README.md) · [Licenses](LICENSES.md).
- The offline browser harness and Android Activity use one synthetic CodeMirror document. Source and visual editing share history. Responsive controls, slash search, lists, desktop cursor motion and the reduced-motion fallback are implemented. No persistence, real-note access or PSC changes.
- Self-review reproduced and fixed unmatched markers across two styles, removing emphasis beyond a selection, wrapping already formatted text twice, and the toolbar disappearing on Tab. Tests now exercise both edges of a replacement, keyboard focus and Escape, plus clipboard events, undo/redo, scroll restoration in 90 paragraphs and selection through 320–1240 px resizing.
- Across the batch, 18 Node tests passed, including the two new boundary cases. Syntax checks and all three Chromium scripts passed. Browser evidence covers touch emulation, Japanese composition via DevTools, accessible names and reduced motion. Chromium loaded the HTML in memory because local file navigation was blocked. The unchanged lockfile previously passed npm audit with zero known advisories.
- A second GitHub checkout produced identical HTML and APK with the same local debug key. The build verified the 23 published license texts, APK v2/v3 signing, zero declared permissions and exact HTML payload. Java reported obsolete source/target and deprecated API warnings. Different signing keys change the APK hash.
- SHA-256 for HTML `35e36c87dc21ddba02843d6033b65ba717941fad0754162494d5928cb29054f3` and APK `3970685bf077f133b3428b79814fab2459f3e690088c145ce5e25355211f7043`.
- Android 13 (API 33 x86_64, software emulation without KVM, WebView 101.0.4951.61) installed the APK in airplane mode but failed to render the editor. Android system services also timed out. The WebView renderer exited with SIGTRAP at libwebviewchromium.so offset 0x17b026d on both editor attempts and with a separate static paragraph using the same host and no JavaScript. Root cause remains unknown. Before 811f449 the Activity crashed. After the fix it stayed alive and displayed a native recovery dialog explaining loss of the in-memory sample. This verifies failure handling only.
- Review the accelerated API 37 job on the PR head. [The first run](https://github.com/INFORMATION89/Commonplace/actions/runs/49218015356) hit Maven HTTP 429. Retrying the Android job reached both emulators. API 26 returned a null value in test-core-on-device.ps1 before core execution. API 37 passed the existing checks and launched W1 but the accessibility-tree probe timed out. The revised readiness check includes the ABI property used by the core test launcher. The W1 check now uses a separate Android instrumentation APK after the existing app, core and backup checks. It verifies visible emphasis, source markers and return to visual editing. Both APKs built and passed signature and permission checks locally. The preview hash is unchanged. Confirm CI on the latest PR head before claiming Android success. If blocked, reproduce on a current accelerated image and compare the WebView version and renderer logs.
- Engineering retains device and accessibility verification. Mac, physical Android, Gboard, TalkBack and complex nested selections remain unverified. Preserve full CI, independent review and owner acceptance gates. No merge, release or Batch 2 authorization.

### W1 — design and Android checkpoint (2026-12-13)

- Owner approved responsive Mac resizing on 2026-12-12. Codex reports an installable isolated Android sample APK at revision `7bd021e` with edits reset on close. Reported emulator checks: Gboard typing, long-press selection, toolbar above keyboard, source switching, scrolling and rotation; lint and seven editor tests passed. Local build and evidence not independently inspected; physical acceptance, TalkBack and non-Latin input not verified.
- Owner feedback: avoid paragraph-wide Markdown revelation and prominent Live Preview/Source switching. Session 01 approves continuous visual Markdown, secondary source action and exploration of a smooth animated caret. Preserve responsive layout approval.
- Session 02: owner approved contextual Markdown transformation and style continuation, smart structural editing, and smooth nearby caret movement with immediate distant repositioning (D-038).
- Session 03: owner approved desktop contextual controls with manual access, adaptive but predictable actions, both configurable mobile placements, contextual slash activation and subtle coordinated control motion (D-039).
- Session 04: owner approved editable/reusable presets, full collection/page inheritance, both section and paragraph overrides, curated/installed/imported font sources, quick plus advanced controls, and synchronization of all Commonplace appearance preferences (D-040). Font binaries, format, anchors and synchronization implementation remain undecided.
- Session 05: owner approved adaptive centered width, collapsing document title, editable density presets, automatic margins, contextual wide content and optional metadata. Explore collapsing metadata with title, breadcrumbs, last saved time and possible sync status (D-041); details remain open. Quiet added as research reference.
- Session 06: owner approved Wada plus custom palettes, all three color treatments, independent application/document colors with inheritance, derived dark appearance with manual refinement, optional decoration and composable focus. Explore automatic diverse document palette assignment based on title or another attribute (D-042); algorithm and rename behavior remain open.
- Session 07: owner approved stable document-based palette assignment with regenerate/manual override and requested inferred-title-driven color selection; exact reconciliation/algorithm remains open. Adaptive navigation and input, native appearance panels, and adaptive compact metadata approved (D-043).
- Sessions 01–07 are consolidated in [writing design](WRITING_EXPERIENCE_RESEARCH.md#consolidated-writing-design). Owner approved W1 Batch 1 on 2026-12-13 (D-044): implement the bounded editor redesign and deliver a working Mac harness and isolated Android APK with synthetic notes. Batch 2 and later work remain unauthorized. Device builds validate approved designs rather than substitute for design decisions. Keep AL-4/AL-5 and all safety/release gates unchanged.

Model: GPT-6.2

Updated 2026-12-13 by Claude Sonnet 5.5, who has finished its AL-4 work. Codex develops
Commonplace from here. Opus owns PSC architecture, security, sync safety and independent
reviews. The owner approves product decisions, merges and releases.

**AL-4 (PSC sync) is implemented but NOT accepted.** PR #13, branch
`claude/al-4-psc-sync`, is a draft. Do not merge it without the owner. Follow [the sync
contract](specs/SYNC_CONTRACT.md).

### Revision and evidence

- Tested revision `cd10eb5`: CI run [49042166147](https://github.com/INFORMATION89/Commonplace/actions/runs/49042166147), all five checks green. Windows tests and Android 74/74 on API 26 and API 37 emulators; the backup check passed on both (its positive control catches a file). Later commits change only HANDOFF.md and the evidence file (`git diff cd10eb5 <head> --stat`). Check this again before relying on it.
- The debug APK is kept as artifact `commonplace-debug-apk` (14 days, to 2026-12-26).
- Full evidence and the criterion-by-criterion review: [AL-4_EVIDENCE.md](testing/AL-4_EVIDENCE.md). Review package for Opus: [AL-4_REVIEW_PACKAGE.md](testing/AL-4_REVIEW_PACKAGE.md).
- Decisions D-022 to D-030 are AL-4; D-031 to D-034 came from PR #12 (docs reconciliation, now merged into `main`; D-035 is reserved for Codex's W1 branch; D-036 is main's methodology decision). All decisions are in [DECISIONS.md](DECISIONS.md), each once.
- No PSC change was made. PSC pin: `1107ca2` (`PSC_REVISION` in `.github/workflows/ci.yml`).
- The C# and Kotlin tests compile only in CI (no .NET or Android SDK in the cloud session).

### Remaining gates before AL-4 is accepted

1. **Owner, on the Pixel (Mac and Pixel only):** run part A of [the owner checklist](testing/AL-4_OWNER_CHECKLIST.md) on the CI build. The revocation test (A8) is optional and waits for the owner's explicit yes.
2. **Owner, on a Windows PC (pending, PC not available now):** part B of the checklist, in the order given there. A revoked or expired sign-in must be tested **before** signing in again.
3. **Opus independent review** of PR #13 from the review package. Sonnet does not approve its own safety review.
4. **Owner's approval to merge.** PR #12 is already merged into `main`; this branch has merged `main` (docs-only, no CI run needed).

### Open data-safety observations (not marked resolved)

- **Deleted note that came back (build 3996d51): cause not established.** Reproduced and now held by D-030: delete before the first sync after reconnecting. Known limit that could also explain it: "Disconnect without syncing" after a delete. Ruled out in simulation: delete, restore, rename elsewhere, delete again. The owner's step record on the new build can settle it. See the classification in [AL-4_EVIDENCE.md](testing/AL-4_EVIDENCE.md).
- D-030 on real devices, disconnect without syncing, and a revoked sign-in have **not** been tried live. Windows hardware has not run any check since D-030.
- A sync said "stopped" without Stop being pressed, three times on an old build; cause unknown. The app now says "stopped on its own after N seconds".

### Confirmed PSC dependencies and limits (Opus's court; do not modify PSC from Commonplace)

- `disconnect_route` drops `common_base` and `local_index`, so an unsent delete returns after reconnecting (worked around by D-025 and D-030).
- `HttpError::Failed` shows as a storage error instead of a network error (D-029).
- Every sync commits a status record, even with no changes.
- Conflict records are never cleared, so the apps infer which are waiting (D-026).
- Stop and the time limit do not interrupt the final upload (D-028).
- Android certificates: D-024 hands PSC the system authorities through `SSL_CERT_FILE`. It is **private-alpha only** (see AL-5 blockers).
- PSC's Android GitHub route had never made a real TLS connection before AL-4. Treat other untried PSC paths with care.
- Tests that need PSC's simulated GitHub (GitHub changing mid-sync; a removal copy of the old name on a rename receiver) belong in PSC.

### AL-5 release blockers (do not start AL-5 until the owner authorizes)

- **D-024:** replace the certificate workaround with Android's own check (`rustls-platform-verifier` or reqwest 0.13). Needs a PSC change and **the owner's approval of a new dependency**.
- Android has no killed-process test for an interrupted sync; add one.
- Revoked or expired sign-in: add a test that also proves the notes stay unchanged (needs PSC's help; the apps only show the message).
- Independent data-safety review of deletion, restore and conflict recovery on real hardware, with the returning-note cause settled or consciously accepted by the owner.
- Phone-to-phone transfer verified on real hardware (CI only simulates it, API 37).
- The checks listed under "Carried to AL-5" below.

### Next authorized tasks for Codex

Nothing beyond the gates above is authorized yet. Until the owner accepts AL-4:

1. Keep PR #13 consistent: fix anything Opus or the owner finds in review, in one consolidated batch, and ask for CI approval before any new run (the owner's rule: no CI runs just for maintenance; label a failure infrastructure or application before any rerun).
2. Record the owner's device results in the evidence file and update this file.
3. After acceptance and merge: wait for the owner to authorize AL-5 (private beta feedback and regression fixes).

Do not recreate `continue.md`. This file is the single continuation point.

## How AL-4 treats deleting

- Recently Deleted is local. Decide what deleting on one device does on the
  other, and make sure a remote deletion is recoverable.
- A restore can meet a note that sync brought back to the same name. Today that
  reports a conflict and keeps both.
- Delete, restore and purge are writes: they must be coordinated like saves.
- A permanent delete only removes the local copy; the provider may keep history.

## Carried to AL-5

Review nits:

- Keystrokes may be ignored while the session is busy. No saved text is lost.
- A crash during permanent delete can leave the bytes in State/recovered. This errs toward keeping data.
- The backup check only simulates device transfer (API 37 only). AL-4 added the positive
  control, and it has passed in CI.
- Accessibility checks are outstanding: TalkBack, large fonts, dark theme and rotation.
- Platform checks are outstanding: only beta hardware tested so far, and CRLF line breaks typed in become LF.
- Autosave has no maximum wait.
- A new note is not focused and shows its id block.
- Recovery copies are not visible in the UI.

From AL-4:

- PSC: check certificates the Android way (`rustls-platform-verifier`), then
  remove `TrustedRoots` (D-024, [PSC_SDK.md](PSC_SDK.md)).
- PSC: `disconnect_route` drops `common_base` and `local_index`, so an unsent
  delete comes back after reconnecting (D-025 works around it).
- A network lost mid-sync shows the storage message (D-029). Improve our wording,
  and fix the cause in PSC (report `HttpError::Failed` as a network error).
- A double press on "Sync now" can stop the sync, because the same button
  becomes Stop. Stopping is safe, so it is not urgent.
- The Windows app builds with .NET 8, which Microsoft stopped supporting on
  2026-11-10. Moving to a supported .NET needs its own change.
- Joining an empty repository shows a general storage error, not "set up your
  first device first".
- A corrupt sync settings file blocks delete and rename with no way to disconnect
  or forget the connection (independent review, minor).
- The Android writing screen does not stop a sync when put away, and its "Sync
  now" offer cannot work while a note is open (independent review, minor).
- Windows and Android ignore different PSC default names (`*.partial` on Android,
  `.~lock.*` on Windows); make the two lists identical (independent review, minor).
- Closing during an unstoppable final upload can ask again and write several
  recovery copies (independent review, minor).
- The conflict path reads PSC records and hashes conflict copies on the UI thread;
  could jank with many large copies (independent review, note).
- Exceptions outside `PscException` in connect, disconnect, records or abandon can
  reach `async void` handlers and crash the app (independent review, note).
- PSC: every sync commits a device status record even when nothing changed, so
  the repository history grows with each press of "Sync now".
- PSC: conflict records are never cleared (no "resolved" call), so the apps work
  out for themselves which conflicts are still waiting.
- A note removed by sync is kept only in PSC's private recovery folder, which the
  apps do not show.

AL-4 risks:

- Which conflicts still wait is worked out by the apps, because PSC never clears
  its records ([PSC_SDK.md](PSC_SDK.md)). Any doubt lists the conflict again
  (D-026), so a decided one can reappear after its copy is edited or removed.
- Phone-to-phone transfer: **unverified** unless the CI backup check shows its
  positive control catching a file. A "NOT PROVEN" warning (it names the API
  level) is not a pass. API 26 does not run that part.

## Future considerations (not current requirements)

Owner ideas from 2026-12-07, to research later. Not scheduled; do not build
without a decision.

- **In-app Trash with recovery.** Android now has Recently Deleted (D-019);
  Windows still uses the Recycle Bin. Research how other apps handle expiry and
  whether a visible trash folder is wanted.
- **User-selectable note storage location.** Today the location is fixed
  ([D-016](DECISIONS.md)). A chosen folder, including a cloud-drive one (D-005),
  needs safe handling of outside writers first.

## Known limits and risks

- Deleting or renaming a note in File Explorer after connecting, before the first
  sync, can bring it back: the apps cannot hold that (D-030).
- A note deleted while disconnected comes back after reconnecting.
- In the owner's run a deleted test note was back on the Pixel twice. The second
  time fits D-030. How it came back the first time (between 16:01 and 16:06) is
  not established; "Disconnect without syncing" is a possible explanation
  (`docs/testing/AL-4_EVIDENCE.md`).
- A PC sync has said it was stopped when nothing asked it to (three times, old
  build, nothing changed, the next try worked). Cause unknown
  (`docs/testing/AL-4_EVIDENCE.md`).
- If a restored note is then removed from GitHub by hand within
  about a day of its first deletion, every device moves its copy to PSC's
  recovery folder. Nothing is lost. Recorded as a PSC follow-up.
- If the network drops during a sync, the app may say it could not read or write
  on this device. Notes are safe; sync again (D-029).
- Deleting or renaming a new conflict copy outside the app, before the second
  sync, leaves it on the other device (D-027).
- Stop and the time limit do not interrupt the final upload; both apps say it
  will finish first (D-028).
- PSC's Android GitHub route had never made a real TLS connection before AL-4.
  Treat other untried PSC paths with the same care.
- No search, images, formatting preview or folders in the UI. Notes in
  subfolders are listed by name only.
- The editor shows the `id:` block at the top of a note.
- A small window remains against outside writers: a change made between the
  core's last check and the file replace is overwritten. Accepted for the alpha
  because the library is app-private, the app is single-instance, and AL-4 wraps
  `NoteStore.Write` in `ManagedFileCoordinator.WithAccess`.
- A note without an `id:` that is renamed outside the app gets a new identity for
  the session.
- If Windows shuts down within a second of typing, that last bit may not be
  saved.
- A failed save is retried when you type, press Ctrl+S, switch notes or return
  to the window, not on a timer.
- Files that are not UTF-8 text are listed but cannot be opened or deleted in
  the app.
- Undo history resets when the `id:` block is first added to an existing note.
- Conflict copies are named with UTC time.
- Android: uninstalling the app deletes every note. No export yet.
- Android: line breaks typed into a file that uses Windows line breaks are the
  short kind; existing ones are never changed.
- Android: autosave waits for a pause in typing. Leaving the app saves at once.
- Android: recovery copies made when a save fails are not shown in the app.
- Android: a very large note may be slow in the plain text field.
- A crash at the last step of a delete or restore can leave a note in both places;
  nothing is overwritten.

## Not verified

- Android: TalkBack, large fonts, dark theme, rotation, a real phone-to-phone
  transfer, a stable (non-beta) Android on real hardware.
- The "recovery copy failed" message when closing after a failed save. An
  automated test covers it; it still has no manual owner test (carried over from
  AL-2).

- Light theme and high-contrast mode.
- Screen reader (Narrator).
- Keyboard-only use (not recorded).
- arm64: CI compiles it, but it was not built locally or run on arm64 hardware.
- A second PC, and any device sync or provider.

## Standing notes

- See [historical plan](HISTORICAL_PLAN.md) for the archived backlog. D-022–D-030 are AL-4; D-031–D-034 come from the docs reconciliation (PR #12).
- Use synthetic notes and the existing PSC test resources. No merge, paid service
  or publication without owner approval.
- PR #5 (separate licensing/update research) remains open; relevant hypotheses are already documented. Review/resolve it separately without replacing D-014 or approving pricing. This documentation reconciliation does not merge it.

## W1 Refined 3 (Claude Sonnet 5.5)

Six items on `codex/w1-writing` (D-051; details and gaps in [W1 refinement](testing/W1_REFINEMENT.md#refined-3-2026-12-17-preview-still-needs-testing)). Not verified here: full-screen colours (the test window never reached full screen; reviewer measured it). Next: owner tries Refined 3 on a real screen; Opus review.

## W1 refinement batch (Claude Sonnet 5.5)

Done on `codex/w1-writing`: search close/Back, scroll and caret fixes, font previews, block drag, toolbar update fix. Details, causes and limits: [W1 refinement](testing/W1_REFINEMENT.md). Next: owner evaluation, then one CI run (`gh workflow run ci.yml --ref codex/w1-writing`).

## W1 Clear batch (Claude Sonnet 5.5)

Transparent Mac title bar with the note name in a toolbar capsule; larger glass selection bar; Source with styled sections; block moves keep neighbours apart and renumber in one undo; narrow touch handle; caret glide from its shown place; search reruns after a typing pause; outline sent by number. Details: [W1 refinement](testing/W1_REFINEMENT.md), [W1 completion](testing/W1_COMPLETION.md). Next: owner review. Unverified: real trackpad, phone, Windows; real-window wheel/drag/full-screen over the title bar.

W1 Polished (Claude Sonnet 5.5): panel margins and shapes, top-edge colour fade (not blur, why in W1_REFINEMENT.md), search-race fix.

W1 Final (Claude Sonnet 5.5): Move Up/Down moves a heading's section (D-049), caret-at-edge and list-renumbering fixes, a Linux "Shared editor" CI job, more Mac self-test checks. See [W1 refinement](testing/W1_REFINEMENT.md). Needs the owner: Reduce Transparency, Increase Contrast, a real trackpad, a phone. See the [PR checks](https://github.com/INFORMATION89/Commonplace/pull/15) for the CI result.

W1 review corrections (2026-12-16, Claude Sonnet 5.5, `claude-sonnet-5-5`): see the last section of [W1 refinement](testing/W1_REFINEMENT.md). Next: full Mac self-test unlocked, owner checklist, CI. No merge or release.

### F7 local continuation · GPT-6

Local changes on `mac/f7-appearance` provide separate read-only appearance snapshots for All Notes, This Notebook and This Note. The font list starts with the curated choices and offers More Fonts; Find has Done; the command palette refits as its host window resizes. New palette sheets retain their opening scope. Explicit Width and Line Spacing survive style changes even when equal to inherited or preset values; their reset controls use the current style, including at application scope. The editor host contract describes the new snapshots.

Verified: editor syntax lint and build, the focused scope/layout test, Mac evaluation app build, signature verification and diff whitespace check. The app was not walked through after these edits. Still verify scope changes, palette creation at each scope, fonts, Done and writing position, command palette query/selection/focus during resize and Escape, and layout and color preservation on synthetic notes. The full checks, CI, and independent safety review remain before merge. The binder and recovery worktrees remain untouched; recovery is paused.
