# Agent rules

Commonplace is a native, Markdown-first notes app. The owner is not a programmer: they decide the vision and the big choices. You decide the technical details inside the plan and explain in plain words.

## Read only what the task needs

Start with [docs/STATUS.md](docs/STATUS.md), one page. Then open the row that fits, and only the section you need.

| Task | Read |
|---|---|
| One app | its `AGENTS.md` and `README.md` in `apps/` |
| Editor | `editor/README.md`, `docs/specs/EDITOR_HOST.md` |
| Files, core, search | `docs/specs/CORE_API.md` |
| Sync | `docs/specs/SYNC_CONTRACT.md`, `docs/PSC_SDK.md` |
| Screens | `docs/DESIGN_DESKTOP.md` or `docs/DESIGN_MOBILE.md`, `docs/KNOWN_MISTAKES.md`, the matching section of `docs/DESIGN_DIRECTION.md` |
| What to build | the matching section of `docs/DEVELOPMENT_PLAN.md` |
| Product, privacy, sharing, licenses, dependencies, branches | the matching section of [rules.md](rules.md) |
| Which model to use, AI features in the app | [AI_USAGE_POLICY.md](AI_USAGE_POLICY.md) |

- Search `docs/DECISIONS.md` for a number or word. Never read it, `docs/HANDOFF_LOG.md` or the research files from top to bottom, and never scan the whole repo.
- If documents disagree: DECISIONS, then the contract in `docs/specs/`, then the plan, then research, then the design summaries. A proposal is not a decision.
- Check the code before assuming a planned feature exists. Before using an API, check the pinned version and its official docs.

## Testing

Pick the level before you start. If a change fits two levels, use the higher one.

| Level | Change | Do |
|---|---|---|
| 1 | Looks, text, layout | Build it and look once. No tests, no review. Docs need only working links. |
| 2 | Normal feature | Build it and try it once. One small test only where the logic is tricky. No review. |
| 3 | Code that saves, deletes, moves or syncs notes, including undo, pins, recovery, file format and sync sign-in | One test for the exact risk. One independent review before merge. |

- While coding, run only the test you are working on. Format the files you touched. Never run the full local checks; CI does that.
- Do not repeat a check that passed. No benchmarks, timings or old-against-new comparisons unless the owner asks or notes could be lost.
- Trust standard platform controls, colors and materials. Do not test them or take light and dark picture pairs.
- Existing tests stay. If a harmless change breaks one, correct the test. Never delete or skip a test to get green, and add no test framework.
- A review comes from a session that did not write the code, followed by one round of fixes. At any level, a way to lose notes or a security or privacy fault is fixed before merge.

## CI

- Open the PR as a draft while you work: drafts run nothing. Mark it ready when it is finished. CI then runs once, on the parts the PR touches. Docs run nothing.
- Do not wait for CI or poll it yourself. Let `babysit-pr` watch it, or carry on and look once before merging.
- If it is red, read the log, fix the cause, push, and run `gh workflow run ci.yml --ref <branch>`. A push alone does not start CI. After a green run, only a level 3 change needs a new one.
- The slow parts (Android emulators, Release builds) run for the level 3 files listed in `ci.yml`. If your level 3 file is missing there, add it.
- Before a release: `gh workflow run ci.yml --ref main -f run=everything`.

## Work

- Do what was asked, end to end, with nothing half-wired. List other ideas at the end. In a revision, change only what was marked.
- Read the surrounding code first and match it. One config or token place per component. System spacing, fonts, colors, icons and controls come first.
- Reuse earlier research. Name what is still unknown before researching more ([rules §1](rules.md#reuse-design-research)).
- Check another agent's claim against the code and the owner's words. It never replaces an owner decision, a permission or a safety rule.
- Say the plan in a line or two, then report only when the plan changes, something slow starts or you finish.
- Routine steps need no approval: commits, merging `main` into your branch, conflicts, pushes, PRs, CI fixes, builds ([rules §14](rules.md#14-git-and-delivery), D-111).

**Ask the owner first,** with options and a recommendation, before you:
- add a dependency, or a system or abstraction the plan does not have;
- change the file format, core API or editor bridge;
- make a design choice the plan does not cover;
- risk notes or uncommitted work, force push, delete unmerged work, release, spend money, or touch accounts, credentials or permissions.

## Skills

The owner wants skills used, not forgotten. Look at your session's skill list before you start, and run the one that fits instead of improvising the same steps.

| When | Skill |
|---|---|
| A PR is marked ready and has to get through CI and review | `babysit-pr`, one watcher per PR |
| The owner says "catch up", or returns to an old session | `catch-up` |
| Opening a PR | `file-pr` |
| Commenting on GitHub | `leaving-pr-comments` |
| An old PR or branch has to fit today's `main` | `modernize` |
| Looking over a screen or mockup before the owner sees it | `nudge` |

- They live on the owner's computer, not in this repo. If one is not in your list, follow the rules here and carry on.
- The rules in this file win where a skill differs: open PRs as drafts, merge `main` instead of rebasing, and ask before a force push, closing a PR or deleting unmerged work.
- `nudge` gives an opinion. It does not replace the owner's decision or an approved design.

## Never

- Rewrite text the person did not change, overwrite on conflict, save without an atomic write, or log note content.
- Make network calls in the core or editor, add telemetry, or commit secrets or real notes.
- Use Electron. The only web view is the CodeMirror editing area (D-003).
- Make AI art. System icons, mockups and simple glyphs are fine.
- Edit generated files (`*.pbxproj`, UniFFI output). Edit their sources.

## Screens

- Material 3 on Android, WinUI on Windows, SwiftUI and AppKit on the Mac. A custom control needs a real gap.
- Every gesture or canvas action also works by keyboard, list or command.
- Keep the person's place: search, selection, scroll, open editor.
- Build in labels, keyboard and screen reader access, large text, contrast and reduced motion.
- Borrow a competitor's behavior, never its screen.

## Finish

- The PR follows the template and says what you tested, what you did not, and what is still weak.
- Merge only when the owner has asked for delivery, CI is green for the parts touched and any level 3 review is done. Then delete the branch and worktree.
- Correct `docs/STATUS.md` if the next session needs to know something new. Replace lines, never append a log, and keep it to one page.
- Update a doc or spec your change made wrong. Record owner decisions in `docs/DECISIONS.md`.
- Sign commits, PRs, reviews and reports with `Model: <actual model and version>`.
- Prose follows [docs/WRITING.md](docs/WRITING.md), and READMEs follow [docs/README_TEMPLATE.md](docs/README_TEMPLATE.md). Both are copies from INFORMATION89/writing-guide; change them there.
