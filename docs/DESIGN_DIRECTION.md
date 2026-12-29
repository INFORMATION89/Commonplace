# Design direction

**Start here.** Use the [review checklist](#experience-research-checklist) for current proposals and the [reference map](#platform-design-docs) for details. The [decision log](DECISIONS.md) records owner choices. Follow the current contract and active plan before older research. This guide describes the intended experience, not a release checklist.

Consolidation review · Model: GPT-6

Model: SubQ Savant 1.4 Free

## How this works

- Inspiration pictures live in `docs/design/inspiration/` as small reference copies. Full-size originals can stay in the owner's Drive; the repository only needs copies that people and agents can actually read.
- Every picture has an entry here: what it is, what to borrow, and its source. An uncatalogued picture is noise.
- Entries are references, not requirements. A direction still needs its own approval record before it changes a screen or a decision.
- These images are inspiration only. Nothing here is shipped in the app, and the no-AI-generated-art rule for real assets still applies.

## Adding a picture

1. Resize so the long edge is about 2000 px and compress to under 1 MB (WebP or JPEG preferred).
2. Name it `<area>-<topic>-<nn>.<ext>`, for example `writing-paper-texture-01.webp`.
3. Put it in `docs/design/inspiration/`.
4. Add a row in the matching section below, with the source link when known.

| Field | Meaning |
|---|---|
| Picture | File name, linked to the image. |
| What to borrow | One or two sentences: color, type, spacing, texture, layout or mood. Be specific. |
| Source | Where it came from, when known. Do not commit pictures whose terms forbid reference copies. |

The owner's Pinterest board [Notes App Design](https://www.pinterest.com/infothroaway/notes-app-design/) is the source of the first set (39 pins, catalogued 19 December 2026).

## Design principles

Consolidated from the decision log and the research on 19 December 2026. They apply to every platform. A confirmed decision can override one; nothing else may do it silently.

1. **Markdown is the durable content.** A note stays readable and editable outside Commonplace. Never inject HTML font spans or proprietary markup; preserve unknown metadata, encoding and line endings.
2. **Native by platform.** Material 3 on Android, WinUI 3 on Windows, SwiftUI on macOS. Use the platform's controls, fonts, icons, menus and input model. Shared behavior, not identical pixels.
3. **One library, several arrangements.** List, Home, Section and Notebook are views of the same notes, never copies. Every note is reachable from both the desk and All Notes.
4. **Moving is not filing.** Layout, content and membership are separate operations. A drag files only when it is dropped on a section or notebook that says so first. It never duplicates, edits or deletes.
5. **Return people to their place.** Preserve search query, selection, scroll and the open editor across navigation, view switches and resizing.
6. **Keep the writing surface quiet.** Two editable views only: Live Preview and Markdown source. No separate reading mode. Formatting appears as you write; chrome stays out of the page.
7. **Content carries the color.** The interface stays neutral; notes, covers, stamps and images carry the character. Accents are rare, especially in dark mode.
8. **Paper, not glass.** Surfaces should feel like paper and card. Glass belongs to chrome at most, always with a readable fallback; text never sits on blur.
9. **Motion explains something.** Use it for feedback, hierarchy or continuity. Keep it interruptible and provide a reduced-motion behavior. No custom motion runtime is required.
10. **Tokens, not magic numbers.** Use platform standard values. App-specific values live once as design tokens per component, never scattered through screens.
11. **Accessibility is acceptance.** Every control is labeled and reachable by keyboard, screen reader, large text, contrast modes and reduced motion.
12. **Every spatial action has a list path.** Anything the canvas offers must be doable from the keyboard, the list or an explicit command.
13. **Human input first, AI optional.** The product works fully without AI; AI never silently rewrites, moves or shares a note.

## Experience research checklist

20 December 2026 · Model: GPT-6. Track research separately from design approval and implementation. A reviewed area may still have an open owner choice. Finish all areas and reconcile overlapping work before drafting independent coding prompts.

| Area | Review status and remaining question |
|---|---|
| Capture and organization | [Second review](LIST_AND_CANVAS.md#capture-search-and-placement) covers creation, scope and placement. See the navigation review for proposed filing vocabulary. |
| Writing | [Source and reference review](WRITING_EXPERIENCE_RESEARCH.md#cross-platform-writing-review) covers first input, formatting, paste, focus and return. Device comparisons remain open. |
| First run | [First five minutes](#the-first-five-minutes) covers the local folder, PSC setup, the first note, slash commands and the command palette. Whole-library sync is approved for the initial experience. |
| Navigation and retrieval | [Reference review](LIST_AND_CANVAS.md#navigation-and-retrieval) covers search, names and returning from links. [List presentation](LIST_AND_CANVAS.md#grouping-notebook-rows-and-dates) proposes grouping, notebook rows, dates and contextual actions. Existing commands are in the [library contract](specs/LIBRARY_UI.md). |
| Home and spatial organization | [Home across devices](LIST_AND_CANVAS.md#home-across-devices) compares desktop and touch. [Board format review](LIST_AND_CANVAS.md#one-json-file-per-board) compares three options for Home, moodboards and PSC. [Local desks](LIST_AND_CANVAS.md#when-notes-arrive-before-the-desk) are an earlier fallback, now partly out of date. [Home C and moodboards A](DECISIONS.md#d-032-addendum--home-and-moodboard-formats) are approved. Sync scope and the experiment remain open. |
| Rich content and portability | [Rich content review](WRITING_EXPERIENCE_RESEARCH.md#rich-content-and-attachments) covers offline availability, PSC scope, links, tables, code and portable copies. Image and PDF transfer remain proposals. |
| Personalization | [Owner-approved direction](DECISIONS.md#d-040-addendum--personalization-across-devices) covers shared looks, local controls and font fallback. Saved-style updates and appearance sync details remain open. |
| Trust and recovery | [Recovery review](#finding-and-restoring-work) covers drafts, conflicts, earlier versions and deleted notes. Receiving-device recovery and history presentation remain open. |
| Tasks and reminders | [Reminder review](#tasks-and-reminders-in-context) covers note-first tasks, approved due dates, outstanding reminders and device delivery. Calendar rules and cross-device scheduling remain open. |
| Accessibility and input | Include keyboard, touch, assistive technology, large text and reduced motion in each review. End with a cross-platform comparison of equivalent paths. |

## Experience across devices

Research proposals · 20 December 2026 · Model: GPT-6. These examples cover Android, Windows and macOS. They describe intended behavior for owner discussion. They do not authorize implementation, new sync data or changes to [existing decisions](DECISIONS.md). Start with [capture, search and placement](LIST_AND_CANVAS.md#capture-search-and-placement), then follow the same note through the situations below.

### The first five minutes

**Proposal for a personal library.** Open directly into All Notes, ready to create one note offline. The first screen should answer three questions in a glance. Where am I? How do I write? Where will it go? Keep the normal app visible so the person learns where New Note will be tomorrow. Show the welcome only for a genuinely new library.

#### Three ways to begin

| Approach | What it does well | What Commonplace should borrow |
|---|---|---|
| Open a blank editor immediately | Fastest for someone with a thought ready. An unexpected keyboard or an empty note left behind can make exploration awkward. | Use this direct path when the person explicitly asks for a new note. Ordinary launch creates nothing. |
| Start with sample notes | Shows typography, checklists and organization in context. The person may wonder which notes are theirs or have to delete the examples. | Keep the invented notes in the Mac evaluation library. For a personal library, offer an optional example outside the list. [Obsidian’s sandbox](https://obsidian.md/help/sandbox) illustrates keeping exploration separate. |
| Open an empty personal library with one clear action | Costs one deliberate tap. It gives the person a familiar place to return to and a chance to see where their work lives. | **Recommended.** Follow [Bear’s short path into writing](https://blog.bear.app/2023/07/get-started-with-bear/) and [Apple’s optional onboarding guidance](https://developer.apple.com/design/human-interface-guidelines/onboarding). Skip the introductory carousel. |

#### The first screen

Keep **All Notes** as the navigation title. In the space where the first note will appear, use the app’s own writing typography, a small accent and generous breathing room. Let one short sentence do the welcoming. Use the device name people recognize.

> **Welcome to Commonplace**
>
> **Save on this device** · Documents › Commonplace　 **Change…**
>
> **Sync this library with PSC** · Off　 **Set up…**
>
> **New Note**
>
> Already use Commonplace? **Connect an existing library**

**Owner direction.** Make local location, PSC and both command surfaces discoverable from the start. This sketch shows the intended personal product. The folder is illustrative. Show the actual location and only supported actions. Evaluation builds keep their separate-library and synthetic-use guidance. Keep examples in Help so the first screen has room for someone connecting a second device.

#### Where will my writing live?

- **Choose once.** Recommend choosing a local library folder with a ready-to-use default. Show the shortest recognizable path and make the full location available. On a phone, name the storage honestly, for example “On this phone · Commonplace”. Explain if removing the app would remove local notes. Canceling the picker keeps the prior choice. If a folder contains notes, explain whether they will open in place before proceeding. Never connect or upload a folder simply because someone selected it.
- **Choose a note’s destination separately.** A named folder inside the library is a filing choice. Show it near the title or in note details, without a Save As dialog on every capture. [Current creation limits](LIST_AND_CANVAS.md#where-does-a-new-note-go) still apply. A future location picker must distinguish filing one note from relocating an entire library.
- **One choice for the entire library.** The [owner decision](DECISIONS.md#d-014-addendum--whole-library-sync-owner-decision) puts PSC setup at the library level. Before connecting, show the library name and destination. Suggested copy for the alpha reads “Sync includes all Markdown notes in this library, including notes you add later. Attachments and local history stay on this device.” Name the private GitHub repository. After connecting, offer **Sync Now** and show the last successful sync separately. Keep note and folder menus free of sync switches.
- **Returning on another device.** [Obsidian’s sync setup](https://obsidian.md/help/sync/setup) distinguishes a first connection from joining an existing library. Offer the latter before a person creates a duplicate. Show the existing library name, local destination and whether local notes are already present. If both sides contain notes, explain the outcome before proceeding. Never silently combine libraries. If offline, allow local writing and leave connection available later.
- **Boundaries.** The [alpha plan](DEVELOPMENT_PLAN.md) currently uses fixed storage and manual sync on Windows and Android. Mac evaluation is local only. Local folder choice still needs feasibility and safety review before implementation.

- **Phone.** Keep the existing labeled New Note button in thumb reach. The sample above shows reading order. Do not add a second button in the welcome text. Keep the keyboard closed until requested. Avoid a competing sign-in, permission request or theme picker.
- **Desktop.** Put the invitation in the empty writing area. Keep the list quiet. Offer a clickable New Note action with the platform shortcut alongside it. Avoid asking people to select a note when there are none. Keep the standard toolbar command available.
- **Optional example.** Show a short, believable note such as “Saturday market” with a sentence and a two-item checklist. Mark it **Example** and provide **Back** and **New Note**. Use the same typography as the editor. Keep it out of search, recents, note counts and sync. If the preview feels editable, offer an explicit **Use as a note** before permitting changes. For a first release, omit the preview if it adds friction.
- **Bringing existing work.** [Obsidian](https://obsidian.md/help/manage-vaults) supports opening an existing folder. Commonplace’s [current plan](DEVELOPMENT_PLAN.md) defers user-selected libraries. Do not advertise import or folder access until supported. When available, distinguish opening files in place from importing a copy. A device that already has notes should go straight to its library.

#### Two ways to discover commands

Teach each action where it helps. Use real controls in context. Keep hints out of note text, exports, Undo and search. Dismissed hints remain available through Help.

| Moment | Suggested invitation | What people learn |
|---|---|---|
| First empty body paragraph | “Type / to add a checklist, heading or table.” On touch offer **Insert** next to the same choices. | Like [Notion’s slash commands](https://www.notion.com/help/keyboard-shortcuts), this changes the writing here. Show this only on platforms with a working command menu. Android A2 keeps slash literal under D-107. The Windows alpha uses plain Markdown. Disappear on typing, without intercepting normal typing, composition or dictation. Never show the hint in the title. |
| First return to All Notes | “Find notes and commands” with **⌘K** on Mac or **Ctrl+K** on Windows where supported. Provide a clickable action and a touch entry point. | The palette can find a note by name or an action like **New Note**. [Obsidian](https://obsidian.md/help/ribbon) makes its palette useful even with its toolbar hidden. Show the actual shortcut if customized. |

Keep the two invitations apart. A person who ignores both should still see familiar editing and navigation controls. Dismissing a menu should return them to the same place, with typed text intact. Check that each hint can be discovered by a screen reader without being announced on every new paragraph.

#### From the first sentence to the second visit

1. Choose **New Note**. Begin writing with no naming, filing or style dialog. Keep the [title and body comparison](LIST_AND_CANVAS.md#where-does-a-new-note-go) open. Make the way back to All Notes apparent.
2. Save quietly. After the first confirmed local save, use the normal status area to say “Saved on this device”. Let people open note details to see the location and separate sync result. Do not interrupt typing to suggest sync or show a celebration.
3. Return to All Notes. The first note should be easy to recognize by title or preview. New Note stays in its familiar place. Leave the next action to the person.
4. Reopen offline. Find the same note without repeating the welcome. An interrupted writing session follows the [return rules](#returning-to-work).

#### When an empty screen means something else

| Situation | What the person sees | Useful action |
|---|---|---|
| Last note moved to Recently Deleted | “No notes left” with the existing Undo or recovery path still visible | Open Recently Deleted |
| Section has no notes | “No notes in Work” | Show All Notes. Offer local creation only when that destination is supported. |
| Search has no matches | “No matches” with the query still visible | Clear or change the search |
| Notes exist, none selected | “Select a note to start reading” | Choose a row |
| Library still opening or unavailable | “Opening notes…” or a specific explanation of what failed | Wait or retry. Never present this as a fresh start. |

**Review basis.** At `c573c4a`, [Mac evaluation](../apps/macos/Sources/Notes/EvaluationLibrary.swift) adds examples only on creation. [Android](../apps/android/app/src/main/kotlin/org/commonplace/android/ui/NotesScreen.kt) already pairs an empty list with a labeled creation button. [Windows](../apps/windows/Commonplace.App/MainWindow.xaml) offers the same selection and shortcut hint whenever no note is open. These are source observations. The proposed welcome has not been tested.

**Try it with a first-time reader.** Hand them a phone offline and ask them to remember “Buy a charger”. Ask where it was saved and whether another device can see it yet. Have them add a checklist and find the note again without naming either command. On a second device, ask where they would connect the existing library. Repeat on desktop using only the keyboard. Check that the location and actions are announced once, and that large text leaves New Note reachable.

### Returning to work

**What should opening Commonplace reveal?** Distinguish resuming an interrupted task from deliberately starting again. [Android’s state restoration guidance](https://developer.android.com/develop/ui/compose/state-saving) distinguishes an interruption by the system from the person dismissing the task. Use that distinction on desktop too, while honoring native window restoration.

- **Resume an existing task.** Keep its note, reading position, search and return path. On a phone, opening an existing note for reading should leave the keyboard closed. Returning from an interruption during writing should preserve the edit. A narrower window may hide the list without abandoning the search.
- **Start fresh.** Use All Notes until the desk is built. After that, start on the desk, which is [the main view](LIST_AND_CANVAS.md#the-desk-is-the-main-view), with All Notes as a per-device choice (proposed). A fresh start need not expose the last private note or replay a search. Opening a specific note from a link should take priority over the start screen.
- **Switch devices.** Keep the phone’s view independent of the computer’s. Opening a different note on the phone should never move the computer’s caret. If the previous note is unavailable, retain the originating list and explain what happened. Never silently substitute a same-titled note. Keep any recoverable draft accessible before navigating away.

### Knowing where the work is safe

[OneDrive distinguishes pause, sync errors and availability](https://support.microsoft.com/en-us/onedrive/what-do-the-onedrive-icons-mean). Commonplace’s alpha uses manual sync. Separate the state of the open note from the last known transfer. A successful local save cannot establish that another device has the edit.

| Situation | Suggested words and location | Next action |
|---|---|---|
| Local save completes | “Saved on this device” in note details. A compact “Saved” can stay in the editor. | Keep writing without a notification for each save. |
| Manual sync last succeeded at 10:42 | “Last successful sync 10:42” in library status. Show “Sync off” when disconnected. | Offer Sync Now where supported. Avoid claiming everything is current or counting unsent edits without evidence. |
| Sync fails after a local save | “Saved on this device. Sync failed.” Keep the last successful time available separately. | Offer retry and details. Keep the note usable offline. |
| Local save fails | “Not saved on this device” beside the editor, even when navigation is hidden. | Keep the text accessible and expose the supported recovery action. An earlier successful sync must never obscure this warning. |
| Two versions need review | “Two versions kept” only when both copies are confirmed. | Open the existing review flow. Preserve the safeguards in D-026 and D-027. |

**When two things go wrong.** Only say “Saved on this device” for the current revision after the local save is confirmed. If both save and sync fail, keep the local error beside the draft and put the sync failure in library status. A successful sync of older content cannot clear the draft warning. Once saving succeeds, clear only the local error. If the last successful sync was on a different day, include its date. If there is no confirmed success, say so.

Use text alongside icons and announce actionable failures without repeatedly announcing autosave. The Mac evaluation library remains local only. These examples must never imply it has sync. The [alpha plan](DEVELOPMENT_PLAN.md) governs Windows and Android capabilities.

### Finding and restoring work

21 December 2026 · Model: GPT-6.2 Sol · Cross-platform proposals. Keep the current [PSC conflict and deletion rules](specs/SYNC_CONTRACT.md#4-deletion-and-restore) and the plan’s Mac recovery checks.

| What happened | Where to go | What the person should see |
|---|---|---|
| I just deleted the wrong note | **Undo** where offered, then **Recently Deleted** where supported | Say what moved and what stayed. If one item in a batch fails, keep the error and offer Undo for the items that moved. Stay in the original section even if it is now empty. |
| I want an earlier version of this note | **Version History** from the note, proposed | Show dated local snapshots in a read-only preview. Start with **Save a Copy** as the recommended action. If offering **Restore This Version**, first preserve the current version and any unsaved draft. Say “History on this device” when that is the available scope. |
| Two devices edited the same note | **Review Versions** from sync status | Show the two actual copies with device labels when known. Offer the existing Keep Both, choose-version and Decide Later actions. If a copy changes during review, refresh the preview before accepting a choice. |
| A recovered draft is waiting | Show a recovery notice when opening the affected note, proposed | Show which text was recovered and allow comparison or saving a copy. Preserve the draft until recovery succeeds. |
| A different device deleted the note | Start with the device where the delete happened under the current alpha | Explain that the receiving device may have no Recently Deleted entry. A cross-device “Removed by Sync” view would need its own recovery rules. |

[macOS document versions](https://support.apple.com/en-gb/guide/mac-help/mh40710/mac) gives people a preview and a way to save a prior version as a separate copy. [Dropbox conflicted copies](https://help.dropbox.com/en-en/organize/conflicted-copy) illustrates why people need both versions available for comparison. Keep the review usable one version at a time on a phone and side by side where space allows.

**Keep the next action beside the problem.** When saving fails, keep the warning beside the text and leave the draft open where possible. Show a Retry action only where saving can actually be retried. Only claim a recovery copy exists after confirming it. If a restore finds a new note at the old location, keep both intact and explain the name conflict. In disconnect and permanent-delete flows, explain separately what remains on the device and in provider history.

#### Which device made this change?

Model: GPT-6.2 Sol · [Owner-approved direction](DECISIONS.md#d-026-addendum--device-labels-in-recovery-and-note-details). In **Review Versions**, show a small colored badge, device name and icon, for example “Travel phone · Android.” Repeat the same treatment in Note Info. The label and icon carry the meaning even if the colors are indistinguishable. Keep conflict and save warnings visually distinct from device colors. [W3C guidance on use of color](https://www.w3.org/WAI/WCAG22/Understanding/use-of-color.html).

In **Note Info**, show “Created on Studio Mac” and “Last edited on Travel phone” when that information is known. Keep the creation device when the note is edited elsewhere. Two devices of the same type still need distinct labels. Show “Device unknown” for a version with missing origin. A file download time, filesystem modification date or receiving device is insufficient evidence of who made the edit. Use user-facing device labels and disclose that they are shared before any change to sync scope.

#### How much space should history use?

Model: GPT-6.2 Sol · Research proposal. The [current Markdown policy](specs/CORE_API.md#saving) retains up to 50 local versions per note for 30 days. The count and age limits and the storage consumed by history answer different questions. Moodboards have no equivalent history policy yet.

- **Start with board layouts.** For Home and moodboards, recommend local snapshots of the board file after meaningful finished changes. Coalesce a series of small adjustments and keep a snapshot before a restore. Panning and zooming are local view changes. Leave those out of version history.
- **Show the scope of restore.** A board snapshot keeps card positions and references. A card that links to Trip shows the current note. Recovering older note text uses the note’s own history. A missing photo stays visibly missing in the preview. Duplicating every photo at every board save would turn a layout history into a media archive.
- **Budget in bytes as well as age and count.** For illustration, 20 snapshots of a 100 KB board take around 2 MB. Keeping twenty copies of 50 MB of media would take around 1 GB. These are examples. Measure a small desk, a busy moodboard and a library of boards before choosing limits. Show local history usage in storage settings. Ordinary expired snapshots can be pruned within the agreed policy. Pending drafts, unresolved conflict copies and deleted-item recovery need their own safeguards.
- **Explain what lives on the provider.** Keep device history out of the first board sync expansion. PSC can eventually transfer the current board and any retained conflict files under an approved scope. Provider revision history is separate and can grow even when this device prunes snapshots. Check that growth with representative edits on the planned route before promising a storage limit.

**Walkthrough to verify later.** Use synthetic Trip notes on two devices. Save offline, make different edits, reconnect and defer the conflict. Return to review after one copy changes. Separately, delete two local notes with one blocked save, then Undo. Try restoring when the original path is occupied. Check the newest text, both versions, keyboard focus and where the app points for recovery at each step. Confirm available actions against each platform’s current capabilities. This review covers the experience only.

### When a font is missing

[Pages on Mac](https://support.apple.com/en-ca/guide/pages/tane4dc5cd05/mac) identifies missing fonts and distinguishes installing a typeface from deliberately replacing it. Under D-040, recommend showing “Using System here · [font name] unavailable” in Appearance. Open the note immediately in a readable local fallback. Retain the requested family so it returns when available. Only an explicit font choice should change the saved preference.

**Check the boundary.** Write on a computer using an installed font, open on a phone without it, edit one sentence, then reopen on the computer. The text edit should survive and the original font should remain selected. Different wrapping is acceptable. Keep the same passage visible where possible. This is a future cross-device check, with no font downloads or new transfer mechanism implied.

### Tasks and reminders in context

21 December 2026 · Model: GPT-6.2 Sol · Experience proposals under [D-011](DECISIONS.md). Tasks are Markdown checkboxes in an ordinary note. D-011 allows timed reminders in text or frontmatter and native notifications. The choices below leave reminder syntax and the sync contract in place.

Imagine writing “Send booking details” in Trip on a laptop. The deadline is Friday, and you set a reminder for Thursday at 9 a.m. When it arrives, you want to find the exact checkbox from your phone and see enough of the note to act.

| Moment | Recommended experience |
|---|---|
| Add a task | Keep the checkbox in the note. Offer **Set Reminder…** when the checkbox has focus or is selected. Use the system date and time picker and show the chosen time before saving. Ordinary checkboxes remain quick to add and complete. |
| Add a deadline | Offer **Set Due Date…** alongside **Set Reminder…**. Default to a date and offer **Add Time** in the picker. Show “Due Friday” or “Due Friday at 5 p.m.” beside the task. A deadline by itself leaves notifications off. |
| Schedule the alert | Ask for notification permission when the person first sets a reminder. If permission is declined, preserve the reminder and say “Notifications are off on this device” with a way to open system settings. Once scheduled, show where the alert is expected, such as “Scheduled on Travel phone.” |
| Return after the time passed | In **Tasks**, offer a **Past reminders** filter for incomplete items after their scheduled time, including when notifications were off. A past reminder alone does not make a task overdue. |
| Open a reminder | Go to the checkbox in its original note, with context visible. If its location is uncertain after an edit or move, open the note and explain. Never complete a different checkbox with similar text. |
| Complete or reopen | Checking the box completes the task and clears its pending alert on that device. Keep the checkbox in its original note. Undo restores the previous state. If its reminder time has passed, return it to Past reminders with **Reschedule…** available. |

**Due dates with optional times are approved for the initial design.** Show **Overdue** only for incomplete tasks past their deadline, including tasks with reminders disabled. A Thursday reminder can pass while the Friday deadline is still ahead. Keep both labels clear in the task view. For travel, recommend preserving a date-only deadline’s calendar date and preserving the exact instant of a timed deadline or one-time reminder. Show the original time zone for a timed deadline when it helps. The overdue cutoff for a date-only deadline and the Markdown representation remain open. [D-011 addendum](DECISIONS.md#d-011-addendum--optional-task-due-dates) · [Apple Reminders date and time](https://support.apple.com/en-ca/guide/reminders/remnd4b206fb/mac) · [Todoist deadlines](https://www.todoist.com/help/todoist/features/introduction-to-deadlines-in-todoist-uMqbSLM6U).

**A synced note and a scheduled alert are separate states.** PSC can carry reminder text through a synced Markdown note. Each device schedules its own alerts after it receives and understands the reminder. Apply the local device default and any individual override. If several devices are enabled, explain that more than one can alert. If the phone has an older note, it may still show the old reminder until its next successful sync. When accounts, devices or reminders conflict, keep both source versions reviewable and avoid scheduling a conflicting copy automatically. For lock screens, use a generic alert by default, with task text shown only when the person chooses previews. [Android notification permission](https://developer.android.com/develop/ui/compose/notifications/notification-permission) supports asking in context.

**Walkthrough to verify later.** Use a synthetic travel note with two identically named tasks and one timed reminder. Try permission denial, a phone that has not synced, a phone in another time zone, completion and Undo, and opening an alert after a task moves. Confirm that the original checkbox is still findable with touch, keyboard and a screen reader. Check actual platform delivery with an app closed and after a restart before promising alert timing.

#### Tasks redesign for 1.1

28 December 2026 · Owner's design, recorded by Claude Opus 5.6 · Decided in [D-146](DECISIONS.md#d-146--tasks-redesign-for-11-2026-12-28-owner-decision). Not built. Where the older notes in this section differ, this wins.

| Screen | Shows |
|---|---|
| Today* | Late tasks, then today's |
| Upcoming* | Later tasks, day by day |
| All | Tasks without a note, then one group per note |
| Completed* | Finished tasks, newest first |
| Open task | Name, notes, date, reminder, repeat, link to its note |
| Small box | Name, then Date, Reminder and Repeat |
| Task in a note | Circle, name, pills, and its notes indented below |

New Task on the page types into the list*. In Today the task gets today's date, and under a note's name in All it goes into that note.

\* Proposed in the session. The owner did not object, and did not pick it from options either.

| Action | Keys | Menu |
|---|---|---|
| Switch views | Cmd-1 to Cmd-4 | View |
| New task | Option-Cmd-N | File |
| Open, move through, close | Return, Tab, Escape | Task |
| Date, reminder, repeat in a note | "/" on the task's line | Task |
| Move | Option-Cmd-M | Task, Move To… |
| Complete | Space, as today | Task |
| Change date, reminder | D, R, as today | Task |
| Skip | None yet | Task |
| Delete | Delete, as today | Task |
| Undo | Cmd-Z | Edit |

**The owner's open questions**

1. The task file's exact format, and the Tasks folder's name and place (D-142).
2. Whether a repeating task keeps a record of each finished day. Without one, Completed cannot list them.
3. What a device still on 1.0 shows when it syncs a Tasks folder it does not know.
4. Whether the small box also opens from other apps, like Quick Sticky.
5. Where a moved task lands in a note. Suggested: at the end.
6. Whether a task can have steps (checkboxes indented under it).
7. Return renames a task in the list today, so opening with Return needs a new way to rename. Option-Cmd-M moves notes today, so it must act on a task only when one is selected.
8. Windows.

**Found when checking the design against saving and sync** (Claude Opus 5.6, from the code and specs; nothing was run)

- **Completed cannot be "newest first" yet, for any task.** The app reads a completion date (`✅ 2026-12-28`) but never writes one: ticking changes only the box. Proposed: write that date when a task is completed. It is a format change, so the owner approves it first. Tasks finished earlier have no date and would go last.
- **Question 3, in part.** Sync carries every `.md` file in the library, so a 1.0 device receives the task files. It does not know the folder is special, so it lists each task as an ordinary note. How the sidebar shows the folder is not checked.
- **Move To… changes two files.** If the app stops between the two writes, the task must end up twice, never nowhere. So the new copy is written first and the old one removed after, and the app must recognize and settle a leftover copy.
- **Turning the "Tasks" note into files can happen on two devices before they sync,** which would make every task twice. The offer needs a rule that both devices reach the same files, or that only one converts.
- **Notes under a task move with it.** Today every command changes one line, and the app finds a task by its exact line. Moving or deleting a task with its notes needs a rule for where the notes end, including nested tasks and lists.

#### Task and reminder trial

**Craft reference · Documentation comparison · Model: GPT-6.2 Sol.** In Craft, a task can start independently in the Inbox or as a checkbox block inside a document. Quick Entry captures from the current view. Inbox, Today, Upcoming and All expose the same task in different contexts. Craft distinguishes a schedule, a deadline and an alert, and also offers standalone reminders. Sources are [Craft Tasks](https://support.craft.do/en/plan-and-do/tasks), [Creating tasks](https://support.craft.do/en/plan-and-do/tasks/creating-tasks) and [Reminders](https://support.craft.do/en/plan-and-do/reminders).

For Commonplace, put one New Task (+) button in Tasks and focus the title immediately. A task can be saved with the title alone. In Schedule, an optional Reminder sets when that same task alerts. Keep its due date independent and show the reminder time on the same row. Clear Reminder removes the alert while keeping the task. There is no New Reminder command or standalone reminder row. Keep Completed available on demand. A future Create Task from Selection can retain a link to its source by explicit choice. Ordinary checkboxes stay in the note under D-011. Verify an undated task, a task with an alert but no deadline, and one row and count when both dates are set. Model: GPT-6.2 Sol.

**Manual creation · Owner decision · Model: GPT-6.2 Sol.** D-011 supersedes checkbox aggregation below. Propose New Task in the Tasks header, with only a title required. Offer Schedule for optional due date, reminder and repeat. Keep a note link optional. Verify a library full of checklists leaves Tasks empty, a new task without dates appears once, and deliberately scheduled reminders survive the transition. Review the write contract before implementation.

**Inside notes · Option C approved · Model: GPT-6.** Place the due date and then the reminder after the task text when both fit without forcing another word onto a new line. Otherwise move the controls together to a line aligned with the start of the task text. If that line is still too narrow, stack them in the same order. Show only the values present. Reserve no space for a missing value. Use actual available space and text size so opening the inspector or enlarging text produces the same behavior.

Use a restrained red with an explicit Overdue label for missed deadlines, subtle emphasis for Today and secondary text for future dates. Use a bell and an accessible reminder label. Include the reminder day when it differs from the deadline or there is no deadline. Completed tasks keep subdued, readable dates without overdue warnings. Activating either value opens Schedule at that section without toggling the checkbox.

**Schedule · Option C approved · Model: GPT-6.** Set Due Date… and Set Reminder… from the checkbox or Tasks row open the same Schedule popover on desktop or sheet on a phone. Focus the requested section. Put Today, Tomorrow and Next Week at the top. Show which section the shortcuts affect, including to screen readers. A shortcut changes only that section’s date, preserving any time. Preview the exact date before saving.

| Section | Reading order | Independent changes |
|---|---|---|
| Due Date | Enable, date, Add Time, time when enabled, local preview | Turning off Add Time keeps the date. Turning off Due Date leaves the reminder intact. |
| Reminder | Enable, date, time, Alert on This Device, local preview with device and delivery status | Turning off Reminder keeps the deadline. Require a future time for a new alert. |

**Recurrence · Option B approved · Model: GPT-6.** In Schedule offer Daily, Weekly, Monthly and Yearly. Keep the original checkbox and advance its due date on completion. Proposed layout places Repeat below the due time, initially Never. When enabled show Ends (Never or On Date) and preview the next date. Keep the reminder optional.

**Proposed calendar behavior.** Count from the scheduled date. When late, advance to the first future occurrence. For missing dates use the last day of that month and return to the original day when possible. Show the new due date with Undo. Leave the final occurrence checked. Undo restores the previous date and reconciles its reminder. A stale notification must never complete the next occurrence.

Use one footer with Clear, Cancel and Save. Proposed safeguard — label Clear with its target, such as Clear Reminder. Save commits both sections together. Cancel or Escape discards the draft. Return focus to the source on close.

**Notification preferences · Option C approved · Model: GPT-6.** In Settings → Notifications place Allow Reminders on This Device first, followed by Show Task Content, Default Reminder Time and Notification Sound. The default time pre-fills new reminders only. It never adds an alert to a deadline or changes a saved time.

In Schedule, place Alert on This Device below the reminder time. Suggested choices are Use Device Default (show the effective On or Off value), On and Off. Keep overrides local. Changing a device default updates future reminders that follow it, including synced ones. Preserve explicit overrides and always respect system permission. Turning off local delivery leaves the shared reminder intact. Removing the reminder itself cancels it across devices as they sync.

**Proposed delivery and calendar rules**

1. Date-only deadlines become overdue at the start of the following local day. Timed deadlines and reminders keep their instant during travel. Show the original zone when different. For a skipped or repeated clock time, show valid choices and confirm the resulting time before saving.
2. Apply the device preference regardless of where the reminder originated. Ask permission when the person first enables alerts or saves an enabled reminder. Receiving a sync alone must never prompt. Show “Scheduled on this Mac” only after confirmation. If denied, retain the reminder, explain the limitation and offer Open Settings. Explain that several enabled devices can each alert.
3. PSC carries the task intent after representation approval. Device permission and delivery stay local. Replace a changed pending alert once, cancel on completion or deletion and avoid scheduling conflicting copies. On restore or Undo reinstate a verified future alert once when enabled. Past times go to Past Reminders with Reschedule… and no surprise alert. An offline device may still fire an old alert.
4. Use generic lock-screen wording by default. Verify actual delivery after restart, while closed and after permission changes before promising it.

**Notification actions · Option B approved · Model: GPT-6.** Make Open Note the default tap and briefly highlight the source checkbox. Offer Complete and Snooze as secondary actions. Keep Reschedule in the app. Recheck the task and reminder before acting. If the alert is stale or ambiguous, offer review without editing or scheduling. Complete uses the same save and Undo behavior as checking the source. A repeated action must never reopen a completed task. Report a failed save and keep the task available.

**Proposed snooze behavior.** Offer 10 minutes, 1 hour, This evening and Tomorrow morning. Preview the resulting local time and omit elapsed choices. Snooze on this device only, preserving the shared reminder, deadline and other devices’ settings. Replace a pending snooze for the same alert. Cancel it when a completion, deletion or changed reminder reaches this device.

**Release condition.** Confirm portable task identity, date and time representation, backward compatibility and conflict behavior first. Test T2–T11 with two synthetic devices, including an offline change. Independent review covers saved data, recovery and PSC. Initial device defaults remain open.

Model: GPT-6.3 Astra · Owner approved the unified Tasks view under D-011. A checkbox in a note remains the source. Agree on portable task identity, date representation, time-zone rules and PSC reconciliation before writing shared data. Initial device defaults remain open.

- [ ] **T2 · Edit in place.** A focused task offers Set Due Date and Set Reminder from its menu and keyboard commands. Show both values independently. Escape discards draft changes. Plain checkboxes need no additional setup.
- [ ] **T2a · Adaptive layout.** Try neither value, each alone and both together. Test a long nested task due Friday with a Thursday reminder. Narrow the editor, open the inspector, enlarge text and restore the original width. Verify no clipping, overlap, duplicated controls or lost caret. Open both sections by keyboard and touch. Confirm a screen reader distinguishes due time from alert time. Complete and undo an overdue task.
- [ ] **T2b · Quick dates.** Open a Friday deadline with a Thursday reminder. Choose Tomorrow for the reminder. Check Friday and both times remain intact. Switch to Due Date and try Next Week. Verify the exact date preview and active section by keyboard. Cancel and confirm neither value changed. Repeat with Save and reopen from Tasks.
- [ ] **T3 · Deadline.** Start with a date, optionally add a time, then remove just the time. A date-only task stays due throughout that day. Confirm changing a deadline alone never schedules a notification.
- [ ] **T4 · Reminder.** Show the next alert date, time and device before saving. Reschedule once, then remove the reminder. The deadline survives. Verify a reminder with no deadline.
- [ ] **T5 · Tasks in List.** Select Tasks between Loose Notes and Recently Deleted. Group by deadline into Overdue, Today, Upcoming and No Deadline. Show the source note and location, reveal completed tasks on demand and offer a Past reminders filter. A task appears once even with both dates. Verify a reminder-only task remains under No Deadline and can be found by its reminder. Opening reveals the original line and checking it updates the source.
- [ ] **T6 · Return to the checkbox.** Open a task from List or an alert, reveal its line and briefly highlight it. Back restores the previous list. Try two identical task names, a renamed note and a moved paragraph. If ambiguous, open the note for review without changing a checkbox.
- [ ] **T7 · Complete and Undo.** Complete in either place and verify the same checkbox changes in both. Cancel any pending alert. Undo restores a future alert once. Ask before rescheduling a past one. Check failed saves and rapid toggles.
- [ ] **T8 · Denied or missed alerts.** Request permission at the first scheduling attempt. Show an unavailable status and a route to system settings when denied. Keep the reminder discoverable. Test permission revoked later, app closed, relaunch and a missed time.
- [ ] **T9 · Across devices.** Use two synthetic devices. Verify which device will alert, what happens offline and how a changed time reconciles. Avoid scheduling unresolved conflict copies. Test daylight-saving transitions, travel and date-only deadlines. Never claim delivery on another device without evidence.
- [ ] **T9a · Defaults and exceptions.** Set Mac default off and phone default on. Create a reminder on Mac while the phone is offline. Verify the Mac makes no claim about the phone. Sync before the due alert and verify one phone schedule. Override that reminder to Off on the phone and On on Mac. Change defaults, then restore Use Device Default. Verify reconciliation without duplicate alerts or changes to the shared time. Repeat with permission denied.
- [ ] **T9b · Notification actions.** Try Open Note, Complete and Snooze on two identically worded tasks. Repeat Complete, simulate a failed save and try a stale alert after rescheduling. Confirm no unintended edits. Snooze on one device, verify the shared deadline is unchanged and complete on the other. Confirm the snooze clears after sync. Independently review direct completion before release.
- [ ] **T10 · Deletion and recovery.** Delete a synthetic note with a scheduled task, restore it, then open an old alert. Check cancellation, safe return, duplicate prevention and generic lock-screen wording. Include independent review for changes affecting saved tasks and recovery.
- [ ] **T11 · Recurrence.** Check all four frequencies, early and late completion, January 31, February 29, a final occurrence and Undo. Complete the same occurrence on two offline devices. After sync verify one advance, one checkbox and at most one pending alert per enabled device. Reopen an old notification and verify the new occurrence stays untouched.

## Typography and color

- UI type follows the platform: SF Pro on Apple, Segoe UI Variable on Windows, Roboto Flex/Material on Android. Document type is a separate, user-adjustable system.
- [Default typography comparison](WRITING_EXPERIENCE_RESEARCH.md#stronger-default-typography) explores stronger list and notebook headings and more distinctive writing presets using existing families.
- Document typography uses two mechanisms: **A** semantic content roles (title, body, quote, code, caption) and **B** overrides for the text under a heading. Arbitrary inline font changes for selected words are not selected.
- Font direction (not a final library): neutral sans (Inter, Source Sans 3), expressive sans (Archivo, Space Grotesk), reading serif (Literata, Source Serif 4), editorial serif (Fraunces, Newsreader), matched families (IBM Plex), code (JetBrains Mono). No remote font requests; verify licenses before bundling.
- Color comes from system accents and contrast themes first. Document palettes, page tints and Wada-inspired pairings are appearance choices, checked in light, dark and high contrast. Never encode meaning in color alone.
- **No eyebrow labels · Owner feedback · 22 December 2026 · Model: Claude Opus 5.5.** Small uppercase, letter-spaced labels above titles look machine-made. Do not put location, date or category lines above a note title, notebook title or sticky. Use the platform's sentence-case section headers in sidebars and lists. Keep metadata in Note Info, list rows and captions written in sentence case.

## Motion

Prefer native primitives: Material motion on Android (expressive motion scheme when the pinned version supports it), WinUI/Composition animation on Windows, SwiftUI animation on macOS. Motion must be interruptible, must not swallow new input, and must have a non-motion alternative for essential information. Haptics are optional feedback, never the only signal.

## Platform design docs

| Platform | Read this | Detailed evidence |
|---|---|---|
| Desktop (Windows, macOS) | [DESIGN_DESKTOP.md](DESIGN_DESKTOP.md) | [DESKTOP_DESIGN_RESEARCH.md](DESKTOP_DESIGN_RESEARCH.md) |
| Mobile (Android) | [DESIGN_MOBILE.md](DESIGN_MOBILE.md) | [ANDROID_RESEARCH.md](ANDROID_RESEARCH.md), [ANDROID_HOME.md](ANDROID_HOME.md) |
| Writing | [Writing review](WRITING_EXPERIENCE_RESEARCH.md#cross-platform-writing-review) | [Editor contract](specs/EDITOR_HOST.md) · [Library controls](specs/LIBRARY_UI.md) |
| Mac appearance and toolbar | [F7 decisions](DECISIONS.md#d-109-addendum--mac-toolbar-and-style-choices-owner-decision) | [F7 visual review](F7.md#word-count-and-style-picker) |
| Android delivery | [Android product plan](ANDROID_DEVELOPMENT_PLAN.md) | [List results](testing/ANDROID_A1.md) · [Writing results](testing/ANDROID_A2.md) |
| List and canvas, everywhere | [LIST_AND_CANVAS.md](LIST_AND_CANVAS.md) | D-032 |

## Where the research lives

Before adding research, compare the existing decisions, studies and open questions below. Update the relevant section in place. Link to supporting detail instead of repeating it. Preserve a competing recommendation as an alternative until the owner decides.

For Home, [List and Canvas](LIST_AND_CANVAS.md#home-across-devices) owns shared behavior and the comparison plan. [Desktop research](DESKTOP_DESIGN_RESEARCH.md#a-personal-desk-with-a-library-behind-it) covers desktop presentation, filing options and controls. [Android Home](ANDROID_HOME.md) covers phone gestures and the common walkthrough. Keep the visual references [here](#home-and-canvas).

| Question | Source |
|---|---|
| What did we decide? | [DECISIONS.md](DECISIONS.md) — always wins |
| What is being built next? | [DEVELOPMENT_PLAN.md](DEVELOPMENT_PLAN.md) and [STATUS.md](STATUS.md) |
| What should the app look and feel like? | This document, plus the platform design docs |
| Which mistakes has the owner already caught? | [KNOWN_MISTAKES.md](KNOWN_MISTAKES.md), checked before every evaluation build |
| Why was a design chosen? Detailed evidence and links | [DESKTOP_DESIGN_RESEARCH.md](DESKTOP_DESIGN_RESEARCH.md), [WRITING_EXPERIENCE_RESEARCH.md](WRITING_EXPERIENCE_RESEARCH.md), [ANDROID_RESEARCH.md](ANDROID_RESEARCH.md), [ANDROID_HOME.md](ANDROID_HOME.md), [LIST_AND_CANVAS.md](LIST_AND_CANVAS.md) |
| What did we once propose? | [Historical plan](HISTORICAL_PLAN.md) and [initial research](RESEARCH.md). Use these for provenance only. |

## Inspiration

### Overall aesthetic

| Picture | What to borrow | Source |
|---|---|---|
| [overall-paper-poster-01.jpg](design/inspiration/overall-paper-poster-01.jpg) | Black canvas, big white grotesk type and a paper collage with stamps and tiny labels. The Home/moodboard look at its boldest. | [Pin](https://www.pinterest.com/pin/867154103305116404/) |
| [overall-contact-sheet-01.jpg](design/inspiration/overall-contact-sheet-01.jpg) | Warm paper and black-and-white contact strips. Good for moodboard or export texture, not the writing surface. | [Pin](https://www.pinterest.com/pin/867154103305108095/) |
| [overall-photobook-01.jpg](design/inspiration/overall-photobook-01.jpg) | Deep navy pages with photo grids and tiny pagination dots. A calm, gallery-like way to show a collection. | [Pin](https://www.pinterest.com/pin/867154103305108093/) |
| [overall-photobook-02.jpg](design/inspiration/overall-photobook-02.jpg) | The same photo book, second spread: mixed image sizes on one page. | [Pin](https://www.pinterest.com/pin/867154103305108088/) |
| [overall-mini-card-01.jpg](design/inspiration/overall-mini-card-01.jpg) | A tiny editorial card with one red accent and small caption type. Useful for empty states and small labels. | [Pin](https://www.pinterest.com/pin/867154103305102440/) |
| [overall-yellow-sticky-01.jpg](design/inspiration/overall-yellow-sticky-01.jpg) | One yellow sticky, handwritten text, soft shadow. The simplest unit of the Home desk. | [Pin](https://www.pinterest.com/pin/867154103305102365/) |

### Writing

| Picture | What to borrow | Source |
|---|---|---|
| [writing-editorial-magazine-01.jpg](design/inspiration/writing-editorial-magazine-01.jpg) | Cream paper, tiny mono labels, generous margins and almost no chrome. The writing surface should feel this quiet. | [Pin](https://www.pinterest.com/pin/867154103305429886/) |
| [writing-symbol-legend-01.jpg](design/inspiration/writing-symbol-legend-01.jpg) | A hand-drawn symbol key on grid paper: a vocabulary for tasks, events, ideas and status. Borrow the idea of a notation language, not the literal icons. | [Pin](https://www.pinterest.com/pin/867154103305429493/) |
| [writing-kraft-notebook-01.jpg](design/inspiration/writing-kraft-notebook-01.jpg) | Kraft cover, yellow index tabs and pasted fragments. Notes can hold mixed material without losing the notebook feel. | [Pin](https://www.pinterest.com/pin/867154103305104592/) |
| [writing-annotation-green-01.jpg](design/inspiration/writing-annotation-green-01.jpg) | Green underline annotations over dense serif text. A model for reading marks that stay in the margin. | [Pin](https://www.pinterest.com/pin/867154103305102820/) |
| [writing-handwriting-dense-01.jpg](design/inspiration/writing-handwriting-dense-01.jpg) | Dense handwriting with real margins and two black pens. A reminder to keep line length and margins comfortable. | [Pin](https://www.pinterest.com/pin/867154103305102811/) |
| [writing-single-color-01.jpg](design/inspiration/writing-single-color-01.jpg) | One saturated color across a whole spread. A reference for a section override that changes mood without changing structure. | [Pin](https://www.pinterest.com/pin/867154103305102802/) |
| [writing-dark-surface-01.jpg](design/inspiration/writing-dark-surface-01.jpg) | A dark writing surface with muted text blocks. Reference for a dark mode that stays quiet. | [Pin](https://www.pinterest.com/pin/867154103305102722/) |

### Home and canvas

| Picture | What to borrow | Source |
|---|---|---|
| [home-paper-collage-01.jpg](design/inspiration/home-paper-collage-01.jpg) | Overlapping paper cards, soft pink and orange, small caps tags. The collage feel for Home. | [Pin](https://www.pinterest.com/pin/867154103305429883/) |
| [home-paper-stack-01.jpg](design/inspiration/home-paper-stack-01.jpg) | A stack of notes in different paper colors. Layering should read as depth, not clutter. | [Pin](https://www.pinterest.com/pin/867154103305426256/) |
| [home-sticky-cluster-01.jpg](design/inspiration/home-sticky-cluster-01.jpg) | Taped sticky notes with arrows and mixed sizes. Manual groups should feel this physical. | [Pin](https://www.pinterest.com/pin/867154103305102800/) |
| [home-pastel-stickies-01.jpg](design/inspiration/home-pastel-stickies-01.jpg) | Four pastel stickies on white with soft shadows. A minimal palette for stickies and cards. | [Pin](https://www.pinterest.com/pin/867154103305102784/) |

### List and library

| Picture | What to borrow | Source |
|---|---|---|
| [list-typewriter-index-01.jpg](design/inspiration/list-typewriter-index-01.jpg) | Yellow index paper, typewriter type, a right-aligned Close. A very legible dense index. | [Pin](https://www.pinterest.com/pin/867154103305429884/) |
| [list-mono-menu-01.jpg](design/inspiration/list-mono-menu-01.jpg) | A mono menu with city headers and a TODAY section. Section dividers and ASCII-like bullets work in lists. | [Pin](https://www.pinterest.com/pin/867154103305429711/) |
| [list-cover-grid-01.jpg](design/inspiration/list-cover-grid-01.jpg) | Colorful cover tiles on black, tagged and dense. A model for browsing a library by cover. | [Pin](https://www.pinterest.com/pin/867154103305429279/) |
| [list-stamp-grid-01.jpg](design/inspiration/list-stamp-grid-01.jpg) | A light gray browser of small colorful stamps. Small previews can carry a lot of character. | [Pin](https://www.pinterest.com/pin/867154103305104288/) |
| [list-folder-icons-01.jpg](design/inspiration/list-folder-icons-01.jpg) | Two-tone folder icons, blue and yellow. A simple, friendly folder language. | [Pin](https://www.pinterest.com/pin/867154103305102390/) |
| [list-folder-cards-01.jpg](design/inspiration/list-folder-cards-01.jpg) | Folder cards on white with note previews. Cleaner than heavy folder chrome. | [Pin](https://www.pinterest.com/pin/867154103305102386/) |

### Android

| Picture | What to borrow | Source |
|---|---|---|
| [android-library-bookshelf-01.jpg](design/inspiration/android-library-bookshelf-01.jpg) | A bookshelf app: warm covers, light gray ground, one pill button. Material can stay plain while the content carries color. | [Pin](https://www.pinterest.com/pin/867154103305434600/) |
| [android-dark-accent-01.jpg](design/inspiration/android-dark-accent-01.jpg) | Dark phone UI with one warm yellow accent. Keep accents rare in dark mode. | [Pin](https://www.pinterest.com/pin/867154103305434555/) |
| [android-library-bookshelf-02.jpg](design/inspiration/android-library-bookshelf-02.jpg) | The animated version of the bookshelf (video). Same lesson: let covers be the color. | [Pin](https://www.pinterest.com/pin/867154103305429303/) |
| [android-folder-counts-01.jpg](design/inspiration/android-folder-counts-01.jpg) | Yellow-and-black folder rows with counts. Strong contrast and counts make organization scan fast. | [Pin](https://www.pinterest.com/pin/867154103305426251/) |
| [android-trail-card-01.jpg](design/inspiration/android-trail-card-01.jpg) | A soft green map card above quiet list rows. A card can carry mood without a heavy frame. | [Pin](https://www.pinterest.com/pin/867154103305108101/) |
| [android-capture-photo-01.jpg](design/inspiration/android-capture-photo-01.jpg) | Photographing a note in the real world. Capture should start with the object, not a form. | [Pin](https://www.pinterest.com/pin/867154103305104195/) |
| [android-dark-list-01.jpg](design/inspiration/android-dark-list-01.jpg) | A dark list with yellow highlights and nested bullets. Reference for hierarchy in a dark note list. | [Pin](https://www.pinterest.com/pin/867154103305102791/) |
| [android-folder-tiles-01.jpg](design/inspiration/android-folder-tiles-01.jpg) | Vivid folder tiles on black. Color can identify folders when the list is short. | [Pin](https://www.pinterest.com/pin/867154103305102655/) |
| [android-folder-cards-01.jpg](design/inspiration/android-folder-cards-01.jpg) | A red All Notes card above purple folder rows. Color-coded organization on a small screen. | [Pin](https://www.pinterest.com/pin/867154103305102377/) |
| [android-settings-page-01.jpg](design/inspiration/android-settings-page-01.jpg) | A calm white settings page with tiny device previews and one yellow pill. A good default for settings screens. | [Pin](https://www.pinterest.com/pin/867154103305102373/) |

### Desktop

| Picture | What to borrow | Source |
|---|---|---|
| [desktop-file-browser-01.jpg](design/inspiration/desktop-file-browser-01.jpg) | A dark file browser with sidebar, thumbnails and a soft purple glow. A reference for desktop density. | [Pin](https://www.pinterest.com/pin/867154103305102420/) |
| [desktop-file-grid-01.jpg](design/inspiration/desktop-file-grid-01.jpg) | A dark grid of folder previews. Previews make a library feel inhabited. | [Pin](https://www.pinterest.com/pin/867154103305102417/) |
| [desktop-glass-folders-01.jpg](design/inspiration/desktop-glass-folders-01.jpg) | Frosted glass tiles on a gray-blue gradient. Use sparingly; glass over text is a readability risk. | [Pin](https://www.pinterest.com/pin/867154103305102410/) |
| [desktop-folder-tree-01.jpg](design/inspiration/desktop-folder-tree-01.jpg) | A light file tree with purple accents. Tree lines and indentation should stay legible at small sizes. | [Pin](https://www.pinterest.com/pin/867154103305102384/) |

### Typography and color

| Picture | What to borrow | Source |
|---|---|---|
| [type-planner-01.jpg](design/inspiration/type-planner-01.jpg) | A cream planner with vertical Japanese type and small stamps. Mixed type sizes and orientations can coexist if the grid is strict. | [Pin](https://www.pinterest.com/pin/867154103305104176/) |
| [type-grid-paper-01.jpg](design/inspiration/type-grid-paper-01.jpg) | A cream card with a faint grid. A sub-1px texture makes a surface feel like paper. | [Pin](https://www.pinterest.com/pin/867154103305102786/) |

### Motion

| Picture | What to borrow | Source |
|---|---|---|
| _none yet_ | | |
