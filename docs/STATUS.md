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

## Waiting for the owner

1. **Rename the synced folder:** the apps now use `Commonplace` (D-147), so the practice repository is refused until its folder is renamed ([steps](specs/SYNC_CONTRACT.md#renaming-the-folder-in-an-existing-repository)).
2. **Automatic sync, before real notes:** the rest of the steps in [sync contract 9.10](specs/SYNC_CONTRACT.md#9-automatic-sync-mac-and-android-10).
3. **Tasks redesign, before it is built:** the task file's format, saving a completion date, and the change to the "Tasks" note ([below](#tasks-redesign-11)).
4. **Later:** what Windows 1.0 includes, and whether there are tags.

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
