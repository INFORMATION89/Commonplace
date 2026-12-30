# Status

Where work stands, on one page. Replace lines when they change; never append a log. Evidence goes in the PR. Older entries are in [HANDOFF_LOG.md](HANDOFF_LOG.md): search it when you need the history of one thing.

**Updated:** 2026-12-29, from the decision log, the open PRs and the branches. Nothing was retested.

## Now

- **What 1.0 includes:** the owner locked the [Mac and Android lists](DEVELOPMENT_PLAN.md#10-scope) (D-136 to D-138). Windows has no list yet, and tags are undecided.
- **Order of work:** Mac 1.0, a one-week Mac freeze, then Android, then Windows ([D-133](DECISIONS.md#d-133--mac-10-scope-and-order-of-work-2026-12-25-owner-approval-relayed-by-the-coordinator)).
- **Mac:** the Mac work is on `main` ([#56](https://github.com/INFORMATION89/Commonplace/pull/56), with an independent safety review). It is an evaluation build with practice notes only.
- **Done for Mac 1.0:** toolbar, inspector and date pills ([#57](https://github.com/INFORMATION89/Commonplace/pull/57)), and the words "sections" and "notebooks" ([#60](https://github.com/INFORMATION89/Commonplace/pull/60)). Files and code keep the old names, binder and book.
- **Mac manual sync:** on `main` ([#63](https://github.com/INFORMATION89/Commonplace/pull/63)). The owner signed in and ran the first sync with real GitHub on December 28: 81 files sent, 28 received, no conflicts.
- **Note mentions:** built (D-141, [#65](https://github.com/INFORMATION89/Commonplace/pull/65)), tried and accepted by the owner. Quick Sticky and table cells have no list, and a conflict copy with a copied id line cannot be mentioned.
- **Editor:** the native Mac trial (D-143) is over and its code is deleted. The owner kept the web editor.
- **Mac audit fixes:** faster lists on big libraries, click areas of at least 20 points, Settings that reopens on its last pane, and a quicker first Appearance tab.
- **Next, for Mac 1.0:** the last checks by hand.
- **Last edited dates:** built for the Mac ([sync contract 9.12](specs/SYNC_CONTRACT.md#912-last-edited-dates), D-145), reviewed and fixed. Two real Macs have not been tried. Android and Windows need the same rule.
- **Sections and notebooks on Android:** decided. `roles.json` will sync with the notes ([sync contract 9.7](specs/SYNC_CONTRACT.md#97-sections-and-notebooks)). Not built.
- **Automatic sync:** built for the Mac ([sync contract, section 9](specs/SYNC_CONTRACT.md#9-automatic-sync-mac-and-android-10)), reviewed and fixed. With real GitHub, a Mac edit went out by itself and a note deleted on the phone moved to Removed by sync. Before real notes: the rest of the owner's steps in 9.10 and the "by hand" rows in 9.11. Android is not built.

## Waiting for the owner

1. **Rename the synced folder:** the apps now use `Commonplace` (D-147), so the practice repository is refused until its folder is renamed ([steps](specs/SYNC_CONTRACT.md#renaming-the-folder-in-an-existing-repository)).
2. **Automatic sync, before real notes:** the rest of the steps in [sync contract 9.10](specs/SYNC_CONTRACT.md#9-automatic-sync-mac-and-android-10).
3. **Tasks redesign, before it is built:** the task file's format, saving a completion date, and the change to the "Tasks" note ([below](#tasks-redesign-11)).
4. **Location reminders on Android (task 8):** they need Android task screens first, and a way to write the place on a task line, which changes the file format. My pick: leave them until Android has tasks.
5. **.NET 10 for Windows:** the current .NET 8 no longer gets security fixes. My pick: yes, upgrade.
6. **One block dragging check ([#24](https://github.com/INFORMATION89/Commonplace/pull/24)):** it can only pass on a Mac, and the automatic checks run on Linux. My pick: run that one line only on a Mac.
7. **Later:** what Windows 1.0 includes, and whether there are tags.

## Tasks

In order. Each fits one session. "Level 3" (AGENTS.md) also needs one review by a separate session. Real notes wait for "Before anyone uses real notes" below.

### 1. Android and Windows use the newer PSC
- Goal: a deleted note no longer comes back after reconnecting, and devices left open stop waking each other
- Where: `docs/PSC_SDK.md`, `.github/workflows/ci.yml` (`PSC_REVISION`), the Windows package version. Use the commit in `apps/macos/psc-revision`. Correct the macOS part of `docs/PSC_SDK.md`, which still says the Mac has no sync
- Limits: start after #80 is merged. Sync rules stay as in the [sync contract](specs/SYNC_CONTRACT.md)
- Done when: CI passes on both apps, and a test deletes a note, disconnects, reconnects, syncs, and the note stays deleted
- Model: Sonnet, level 3
- State: done in [#86](https://github.com/INFORMATION89/Commonplace/pull/86), reviewed, waiting for the merge

### 2. Android knows sections and notebooks
- Goal: the phone shows the same sections and notebooks as the Mac, empty ones too, starts a note inside one and moves notes between them
- Where: sync contract 9.7, `docs/specs/CORE_API.md`, Android 1.0 in `docs/DEVELOPMENT_PLAN.md`
- Limits: needs task 1. Only `.commonplace/roles.json` joins the sync, not every `.json` file
- Done when: the 9.11 case "a section on one device and a notebook on the other, both offline" passes as a test
- Model: Sonnet, level 3
- State: stopped: needs task 1 merged ([#86](https://github.com/INFORMATION89/Commonplace/pull/86))

### 3. Android and Windows keep edit dates
- Goal: a note that arrives by sync shows when it was edited, not when it arrived
- Where: sync contract 9.12, with the Mac code as the example
- Limits: needs task 1. No note text changes (D-145)
- Done when: the tests listed in 9.12 pass on both apps
- Model: Sonnet, level 3
- State: stopped: needs task 1 merged ([#86](https://github.com/INFORMATION89/Commonplace/pull/86))

### 4. Android syncs by itself
- Goal: edits travel while the app is open, also with a note on screen
- Where: sync contract, section 9
- Limits: needs tasks 1 and 2. It stays off until every item in 9.10 is done (D-138, D-139)
- Done when: the "Test" rows in 9.11 pass on Android, including the killed app during an upload
- Model: Sonnet, level 3
- State: stopped: needs task 1 merged and task 2

### 5. Android shows text it rescued
- Goal: text kept after a failed save can be read, copied or cleared
- Where: [#40](https://github.com/INFORMATION89/Commonplace/pull/40), which conflicts with `main`
- Limits: only the recovery folder can be reached
- Done when: the PR has no conflicts and its checks pass
- Model: Sonnet, level 3
- State: done in [#40](https://github.com/INFORMATION89/Commonplace/pull/40), reviewed, waiting for the merge

### 6. Android `@` mentions
- Goal: add a mention, or tap one to open its note
- Where: D-141, the Mac version in [#65](https://github.com/INFORMATION89/Commonplace/pull/65), `docs/specs/EDITOR_HOST.md`
- Limits: same file format as the Mac
- Done when: a test adds a mention and opens its note
- Model: Sonnet
- State: done in [#81](https://github.com/INFORMATION89/Commonplace/pull/81), reviewed, waiting for the merge

### 7. Share to Commonplace on Android
- Goal: save text or a link from any app as a new note
- Where: Android 1.0 in `docs/DEVELOPMENT_PLAN.md`
- Limits: text and links only, no pictures
- Done when: a test shares text and finds the new note
- Model: Sonnet
- State: done in [#82](https://github.com/INFORMATION89/Commonplace/pull/82), waiting for the merge. Two limits are task 14

### 8. Location reminders on Android
- Goal: an alert on arriving at or leaving a saved place
- Where: D-137
- Limits: places stay on the phone and never sync. Ask the owner before adding a dependency
- Done when: a test saves a place, and the place is in no synced file
- Model: Sonnet
- State: stopped: waiting for the owner

### 9. Finish the waiting editor changes
- Goal: Escape closes popovers first, the checkbox and table fixes arrive, and blocks can be dragged into lists
- Where: [#33](https://github.com/INFORMATION89/Commonplace/pull/33), then [#39](https://github.com/INFORMATION89/Commonplace/pull/39), then [#24](https://github.com/INFORMATION89/Commonplace/pull/24). The last two conflict with `main`
- Limits: check first that `main` doesn't already do it. Nothing goes into the Mac during its one-week freeze (D-133)
- Done when: each PR has no conflicts and its checks pass
- Model: Sonnet
- State: done for [#33](https://github.com/INFORMATION89/Commonplace/pull/33) and [#39](https://github.com/INFORMATION89/Commonplace/pull/39). [#24](https://github.com/INFORMATION89/Commonplace/pull/24) stopped: the block moving part of its test is fixed, but its last line checks text selection that only a Mac does, and the checks run on Linux (waiting for the owner)

### 10. Record the editor decision
- Goal: the decision to keep the web editor (D-144) is in the decision log
- Where: [#67](https://github.com/INFORMATION89/Commonplace/pull/67), which conflicts with `main`
- Limits: keep its D-144 text. Drop its changes to this page, which are out of date
- Done when: the PR has no conflicts and its check passes
- Model: Haiku
- State: done in [#67](https://github.com/INFORMATION89/Commonplace/pull/67), waiting for the merge

### 11. Bring over the old beta work
- Goal: what is still useful in the beta branch reaches `main`
- Where: `claude/al-5-beta-prep`, and its notes in [the log](HANDOFF_LOG.md#carried-to-al-5)
- Limits: don't merge or delete the branch. List what `main` lacks and bring that over in small PRs. The .NET 10 upgrade needs the owner's yes
- Done when: every part is on `main`, in a PR, or listed as not needed with the reason
- Model: Sonnet
- State: done except .NET 10, which waits for the owner. [#83](https://github.com/INFORMATION89/Commonplace/pull/83) brings the message for joining an empty copy and two tests, [#84](https://github.com/INFORMATION89/Commonplace/pull/84) the screen reader names. Not needed: the old docs pages, the notes list changes (redesigned since) and the larger touch rows (the new buttons are already full size)

### 12. After 1.0: plan syncing everything else
- Goal: pictures, colors, icons, order, stickies, looks and pins look the same on every device in 1.1
- Where: D-148 (in #80), `docs/specs/SYNC_CONTRACT.md`
- Limits: a written plan only. If two devices change different things, both changes are kept. Say what PSC must add
- Done when: the contract has a section with a rule for each kind of file
- Model: Opus, because a mistake here can lose or mix up saved data
- State: open

### 13. Mac lists stop freezing
- Goal: opening Tasks, and scrolling the note list while something saves or syncs, no longer freezes the app, also with hundreds of notes
- Where: branch `mac/list-speed-2`. `Sidebar.swift` prepares every row on each redraw. `NotesModel.swift` and `Tasks.swift` read the whole library on the main thread. `ListToolbar.swift` swaps more buttons than it needs
- Limits: nothing looks or behaves differently. No part of the 1.1 tasks redesign (D-146), no file format, core or editor change. A command on an old row must still refuse to change the wrong task
- Done when: with about 550 invented notes, every switch takes under 100 ms and no scrolling stall passes 30 ms. Before: 784 ms and 193 ms
- Model: Sonnet, level 3
- State: done, merged in [#85](https://github.com/INFORMATION89/Commonplace/pull/85)

### 14. Sharing to Commonplace can drop or half-save (found by the agent)
- Goal: text shared while a sync runs is not dropped, and a failed save leaves no empty note with that title
- Where: the share code in [#82](https://github.com/INFORMATION89/Commonplace/pull/82)
- Limits: needs task 7 merged, or goes into its PR before the merge
- Done when: a test shares during a sync and finds the note
- Model: Sonnet, level 3
- State: open

## Open PRs

| PR | Waits for |
|---|---|
| [#86](https://github.com/INFORMATION89/Commonplace/pull/86) Android and Windows: newer PSC | the owner's merge |
| [#64](https://github.com/INFORMATION89/Commonplace/pull/64) Lighter Codex rules | the owner: merge it or close it |
| [#40](https://github.com/INFORMATION89/Commonplace/pull/40), [#81](https://github.com/INFORMATION89/Commonplace/pull/81), [#82](https://github.com/INFORMATION89/Commonplace/pull/82) Android: rescued text, mentions, sharing | the owner's merge |
| [#33](https://github.com/INFORMATION89/Commonplace/pull/33), [#39](https://github.com/INFORMATION89/Commonplace/pull/39), Editor changes | the owner's merge |
| [#24](https://github.com/INFORMATION89/Commonplace/pull/24) Block dragging | the owner's answer above |
| [#67](https://github.com/INFORMATION89/Commonplace/pull/67) Keep the web editor (D-144) | the owner's merge |
| [#83](https://github.com/INFORMATION89/Commonplace/pull/83), [#84](https://github.com/INFORMATION89/Commonplace/pull/84) Old beta work | the owner's merge |

`claude/al-5-beta-prep` holds unmerged work, including a .NET 10 upgrade, on an old base (task 11). Do not delete it.

## Before anyone uses real notes

- **A deleted note came back** on the phone twice in the sync test. D-030 covers one cause; the first case is unexplained.
- **Android certificates:** D-024 is a private-alpha workaround. Replacing it needs a PSC change and an approved dependency.
- **Not tried on real devices:** a revoked or expired sign-in, disconnecting without syncing, phone-to-phone transfer, and the Windows checklist after D-030.
- **Android** has no test for sync interrupted by a killed app. Uninstalling the app deletes every note, and there is no export yet.
- **PSC:** the Mac has the reconnect fix (PSC #94). Android and Windows get it when [#86](https://github.com/INFORMATION89/Commonplace/pull/86) is merged.

Details: [carried to AL-5](HANDOFF_LOG.md#carried-to-al-5) and [known limits](HANDOFF_LOG.md#known-limits-and-risks).

## Tasks redesign (1.1)

The owner's [design](DESIGN_DIRECTION.md#tasks-redesign-for-11) is recorded (D-146) and nothing is built. Mac 1.0 does not change; Android 1.0 starts with the new screens. The task file's format, saving a completion date and the change to the "Tasks" note wait for the owner's approval.

The date chips and the task symbol in a note now show the arrow pointer. Other buttons are not checked.

**Toolbar material.** There is no material now, and the owner is fine with the floating bar. They named the open source app Thaw as the look they meant. Its window uses Apple's soft scroll edge (`scrollEdgeEffectStyle(.soft, for: .top)`), so text fades under the bar. Thaw is GPL-3.0: use Apple's API, not its code. Our notes are a web view, where WebKit draws a hard edge (D-117), so whether the soft one can work there is unproven. D-112 and D-117 still disagree on the toolbar.

## Mac loose ends

- Lists, measured with 548 invented notes: switching takes 70 to 103 ms, and one stall while scrolling the note list reached 44 ms (aim: 100 and 30). Many Mac screens were built but not checked on screen; the lists are in the log.
- The text moves together with a sliding column, caret and selection with it (D-134). The owner tried it on December 29 and it feels right. `measure.sh toolbar-inspector` still reports jumps because its screen grabs stall the app.
- VoiceOver has not been tried on the symbol buttons whose click area grew.
- Moving a folder to another depth may break relative attachment links. Unproven; the files stay.
- `aNoteThatIsOnlyOpenedAndClosedIsNeverTouched` has failed once under heavy load and passed on the next run.
- The owner's Mac had no Java or Node on December 19, so Android checks ran only in CI.
