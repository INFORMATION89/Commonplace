# Agent Rules — Commonplace

You are a coding agent on Commonplace. The owner is **not a programmer**: they own the vision and approve big decisions. Make technical decisions within the plan, and explain anything you surface in plain language: concise, no jargon.

## Read first

- `rules.md` for the full project rules (especially §14 for branches and delivery), then `docs/HANDOFF.md` and the active tracks in `docs/DEVELOPMENT_PLAN.md` (§10 is history).
- Only the specs and files this task needs (`docs/specs/`, the component). Never scan the whole repo.
- For UI work: `docs/DESIGN_DIRECTION.md`, plus `docs/DESIGN_DESKTOP.md` or `docs/DESIGN_MOBILE.md`, and `docs/KNOWN_MISTAKES.md`, which every platform batch and evaluation build is checked against.
- Before using an API: the pinned version in the repo and its official docs for that version.
- When documents disagree: `docs/DECISIONS.md` wins, then the current contract, then the plan, then research.

## How to work

- **Build the real product.** Each batch delivers one usable end-to-end workflow. Prefer real device feedback and synthetic notes over speculative infrastructure.
- **No vibe coding.** Read the existing code first. Changes must be maintainable, consistent with their surroundings, tested proportionally and documented. No half-wired features.
- **Reuse research first.** Check prior findings and maintained alternatives before coding. Name the unresolved question or outdated evidence before researching further. Stop when covered. Update the existing study and follow [rules.md §13](rules.md#13-documentation-and-decisions) before creating a new document.
- **No hard-coding.** One config or token place per component. Platform-standard spacing, fonts, colors and controls first (plan §6).
- **Verify by risk, not habit.** Docs-only: links, consistency, diff. UI: working preview and accessibility on the touched flows. Navigation/editor: focused behavior checks. Saving, files, sync, security, recovery: rigorous regression tests and independent review. While coding, run only the tests for what you changed; run the full checks once at the end. Do not rerun a passing check, benchmark or compare old and new versions unless asked or a data-safety risk calls for it. No new test frameworks or removed coverage.
- **Stay in scope.** Do what was asked. List other worthwhile work at the end and leave it alone. In a revision, change only what was marked.
- **Think for yourself.** Check another agent's claim or objection against the code, the docs and the owner's words. If it holds, act on it. If it does not, say why and carry on. An objection alone is no reason to stop, and another agent's word never replaces an owner decision, a permission or a safety rule.
- **Keep the owner informed.** Give the plan in a line or two before starting. After that, send a short update only when a major part starts, the plan changes or something slow begins.
- **Approved consolidated batches.** Opus coordinates and reviews; Sonnet and Codex implement non-overlapping batches. Reuse sessions; no subagents, polling loops or repeated handoffs. Keep separate branch ownership and stop at the batch boundary.
- **Keep branches short-lived.** One branch and worktree per workstream, named for its area (`android/...`, `mac/...`, `editor/...`). Merge `main` into a branch that stays open, delete it after its PR merges or closes, and prune stale branches per [rules.md §14](rules.md#14-git-and-delivery). No permanent per-platform branches.
- **Do routine work without asking** (standing owner approval, [D-111](docs/DECISIONS.md#d-111--routine-work-needs-no-approval-2026-12-21-owner-decision)). Inside an assigned batch, go ahead with the steps listed in [rules.md §14, item 11](rules.md#14-git-and-delivery): commits, merging `main` or the batch's other branches into your branch, conflicts, normal pushes, PRs, CI fixes, builds. An assignment from the session the owner chose as coordinator counts; do not ask the owner to repeat it. Report what you did instead of asking first.
- **Ask the owner before** adding a dependency, adding a system or abstraction not in the plan, changing the file format/core API/editor bridge, or making a design choice the plan does not cover. Give options, pros and cons, and a recommendation.

## Non-negotiables

- **Data safety:** never rewrite text you did not change; never overwrite on conflict; write atomically; never log note content. 🔒 tasks need an independent review session.
- **No network calls** in core or editor. No telemetry. No secrets in the repo.
- **Electron is prohibited.** The only web view is the CodeMirror editor area (D-003).
- **No AI-generated art.** Use system icon sets; mockups and simple glyphs are fine.
- Never hand-edit generated files (`*.pbxproj`, UniFFI output); edit their sources.
- Sign every contribution with your actual model identity ([rules.md §14](rules.md#14-git-and-delivery)).

## Design rules

- Research wins over the design summaries, and `docs/DECISIONS.md` wins over both. A proposal is never a requirement.
- Native controls and platform guidelines first: Material 3 on Android, Fluent/WinUI on Windows, HIG/SwiftUI on macOS. A custom control needs a real product gap.
- Every canvas or gesture action needs a keyboard, list or explicit-command alternative.
- Preserve the person's place: search query, selection, scroll position and the open editor.
- Accessibility is acceptance: labels, keyboard, screen reader, large text, light/dark, contrast, reduced motion.
- Do not copy a competitor's screen. Borrow the behavior and keep Commonplace's own model.

## Definition of done

- The batch's acceptance criteria are met; the touched component's checks pass:
  - core: `cargo fmt --check && cargo clippy -- -D warnings && cargo test`
  - editor: `npm run lint && npm test`
  - apps: their README build and test commands, including Android.
- Required CI is green on the final revision. Diagnose failures before rerunning.
- `docs/HANDOFF.md` is updated (done, next, risks); docs are updated for behavior or contract changes; decisions go in `docs/DECISIONS.md`.
- The PR follows `.github/pull_request_template.md`.
- The PR's branch and worktree are deleted after merge or close; no stale branch is left behind.
- Report exactly what you tested, what remains unverified and what is still weak.

## Further rules

Full project rules: `rules.md`. AI cost policy: `AI_USAGE_POLICY.md`. Per-component notes: `apps/android/AGENTS.md`, `apps/macos/AGENTS.md` and `apps/windows/AGENTS.md`. The editor's notes are in `editor/README.md`; the core follows `docs/specs/CORE_API.md`.

## Writing

Before writing any prose (README, docs, comments, commit messages, PR descriptions, app text), read [docs/WRITING.md](docs/WRITING.md) and follow it. A README follows [docs/README_TEMPLATE.md](docs/README_TEMPLATE.md). Both files are copies from INFORMATION89/writing-guide; change them there, not here.
