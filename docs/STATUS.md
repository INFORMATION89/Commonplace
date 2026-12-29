# Status

Where work stands, on one page. Replace lines when they change; never append a log. Evidence goes in the PR. Older entries are in [HANDOFF_LOG.md](HANDOFF_LOG.md): search it when you need the history of one thing.

**Updated:** 2026-12-28, from the handoff log, the decision log and the open PRs. Nothing was retested.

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

## Open PRs

| PR | Waits for |
|---|---|
| [#40](https://github.com/INFORMATION89/Commonplace/pull/40) Android: text kept after a failed save | conflicts with `main`; it touches saved text, so level 3 |
| [#39](https://github.com/INFORMATION89/Commonplace/pull/39), [#33](https://github.com/INFORMATION89/Commonplace/pull/33) Editor F7 items | #39 conflicts with `main`; #33 merges cleanly |
| [#24](https://github.com/INFORMATION89/Commonplace/pull/24) Block drag and nesting | conflicts with `main` |

`claude/al-5-beta-prep` holds unmerged work, including a .NET 10 upgrade, on an old base. It needs its own session to bring it onto `main`. Do not delete it.

## Before anyone uses real notes

- **A deleted note came back** on the phone twice in the sync test. D-030 covers one cause; the first case is unexplained.
- **Android certificates:** D-024 is a private-alpha workaround. Replacing it needs a PSC change and an approved dependency.
- **Not tried on real devices:** a revoked or expired sign-in, disconnecting without syncing, phone-to-phone transfer, and the Windows checklist after D-030.
- **Android** has no test for sync interrupted by a killed app. Uninstalling the app deletes every note, and there is no export yet.
- **PSC:** the reconnect fix (PSC #94) is not in the pinned version yet.

Details: [carried to AL-5](HANDOFF_LOG.md#carried-to-al-5) and [known limits](HANDOFF_LOG.md#known-limits-and-risks).

## Tasks: owner feedback, December 28

Not on the Mac 1.0 list and nothing is built. The owner is defining the behavior in a design session.

- **Tasks without a note:** decided, one small file each in a Tasks folder ([D-142](DECISIONS.md#d-142--a-task-without-a-note-is-its-own-file-in-a-tasks-folder-2026-12-28-owner-decision)). The format is still open.
- **Task in the "/" menu** only takes a name: no date, reminder or repeat. The `#task` mark reads like leftover Markdown (D-119, D-123).
- **Checking a repeating task gives no feedback.** The box stays empty and only the date moves. In the practice notes, one weekly task had moved 29 weeks ahead. [Todoist](https://www.todoist.com/help/articles/complete-a-task-with-a-recurring-date-dmI6SVqdP) shows Undo for a few seconds and records each completed day. [Things](https://culturedcode.com/things/blog/2026/08/repeating-to-dos-refined/) gives a repeating task an ordinary checkbox and schedules the next copy. Proposed: fill the circle, name the next date and offer Undo, then move the task.
- **The Tasks page always has a note open beside it.** The owner wants it to be a separate place. Proposed: a full-width page where a task opens in place. A first sketch was shown on December 28, with no verdict yet.
- **The text cursor (I-beam) shows over buttons.** The date chips and the task symbol in a note now show the arrow; other buttons are not checked. Apple keeps the [I-beam](https://developer.apple.com/documentation/appkit/nscursor/ibeam) for text that can be edited or selected.

**Toolbar material.** There is no material now, and the owner is fine with the floating bar. They named the open source app Thaw as the look they meant. Its window uses Apple's soft scroll edge (`scrollEdgeEffectStyle(.soft, for: .top)`), so text fades under the bar. Thaw is GPL-3.0: use Apple's API, not its code. Our notes are a web view, where WebKit draws a hard edge (D-117), so whether the soft one can work there is unproven. D-112 and D-117 still disagree on the toolbar.

## Mac loose ends

- Tasks: the first opening is still slow. Many Mac screens were built but not checked on screen; the lists are in the log.
- The text jumps when the inspector opens or closes, and flat blocks show in the background while the sidebar or note list hides. The web view shows its old layout for a frame after each change of width. A fix is proposed and untried.
- VoiceOver has not been tried on the symbol buttons whose click area grew.
- Moving a folder to another depth may break relative attachment links. Unproven; the files stay.
- `aNoteThatIsOnlyOpenedAndClosedIsNeverTouched` has failed once under heavy load and passed on the next run.
- The owner's Mac had no Java or Node on December 19, so Android checks ran only in CI.
