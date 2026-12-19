# Agent Rules — Commonplace

You are a coding agent working on Commonplace. The owner is **not a programmer**: they set the product vision and approve big decisions. You make technical decisions within this plan and explain anything you surface to them in plain language.

## Before any work
1. Read `docs/HANDOFF.md` and the active reliability and product tracks in `docs/DEVELOPMENT_PLAN.md`. The older §10 sequence is historical reference only. For design work read the relevant approved direction in `docs/DESKTOP_DESIGN_RESEARCH.md` or `docs/WRITING_EXPERIENCE_RESEARCH.md`; distinguish proposals from requirements.
2. Read only the specs and files that task needs (`docs/specs/`, the relevant component). Do not scan the whole repo.
3. Check the pinned dependency versions before using any API, and use the official docs for that version.

## Hard rules
- **No vibe coding.** Every change must be maintainable, tested and match the plan and specs.
- **Work in approved consolidated batches.** Opus coordinates and independently reviews; Sonnet and Codex implement non-overlapping approved batches independently. Reuse existing sessions or ask for one; no subagents, excessive polling or repeated handoffs. Stop at the batch boundary.
- **Stop and ask the owner** before you:
  - add a dependency not explicitly approved (plan §8 is historical reference),
  - add a new system or abstraction not in the plan,
  - change the file format, core API or editor bridge contract,
  - or make a design choice the plan does not cover.

  Give the options with pros and cons in plain language, plus your recommendation.
- **No hard-coding.** Configurable values live in one config or token place per component. Use the platform's standard spacing, fonts, colors and controls (plan §6).
- **Research first, bounded by the decision.** Check maintained alternatives before writing new code; reuse prior findings. Deliver an observable user workflow per product batch; add infrastructure only for a demonstrated risk or dependency. Develop design tokens alongside screens.
- **Parallel tracks.** AL-4/AL-5 acceptance controls release/merge and clearance for real data, not independent approved product prototypes. Keep synthetic notes, existing contracts and separate branch ownership.
- **Data safety comes first.** Never rewrite text you didn't change. Never overwrite on conflict. Write atomically. Never log note content. Tasks marked 🔒 need an independent review session before merge.
- **No network calls** in the core or editor. No telemetry. No secrets in the repo.
- **No AI-generated art.** Use system icon sets; mockups and simple glyphs are fine.
- Electron is prohibited. The only web view allowed is the CodeMirror editor area (decision D-003).
- Never hand-edit generated files (`*.pbxproj`, UniFFI output). Edit their sources (`project.yml`, `.udl`/proc-macros).

## Definition of done (every task)
- **Recoverable source checkpoints.** For every substantive implementation, commit and push a focused GitHub branch at coherent checkpoints and before handoff. Include source, lockfiles, tests and reproduction steps. Verify the remote SHA and record it in the handoff or report. Exclude secrets, private data and build outputs. Report any blocked push explicitly. A checkpoint grants no merge or release approval.
- The batch's acceptance criteria are met. Match new verification to risk (see [proportionate testing](rules.md#12-testing-and-verification)): visual changes need a working preview, and accessibility checks only for custom controls, colours or materials; navigation and editor changes need focused behavior checks; saving, file operations, sync, security and recovery require rigorous regression/integration tests and independent review when high-risk. Documentation-only changes need link/consistency/diff checks. Run available relevant lint, format and test checks; disclose unavailable environments. Never remove coverage or bypass required CI.
- Run the checks for the components you touched:
  - core: `cargo fmt --check && cargo clippy -- -D warnings && cargo test`
  - editor: `npm run lint && npm test`
  - Platform apps: their build and test commands in their README, including Android.
- The PR follows `.github/pull_request_template.md`. Required CI is green on the final revision. Diagnose failures before rerunning; avoid unnecessary full runs and never weaken coverage. Do not repeat locally what CI runs, and do not test the same behaviour twice.
- `docs/HANDOFF.md` is updated: what was done, what's next, any risks.
- Docs are updated if behavior or contracts changed. Decisions go in `docs/DECISIONS.md`.

## Communication
- **Actual-model attribution is mandatory.** Follow [the signature rule](rules.md#14-git-and-delivery) for every contribution; use the actual model identity and version, never a generic product signature.
- Be concise. Write in plain language for the owner and avoid jargon.
- Report exactly what you tested and what remains unverified.

## Further rules
- Full project rules: `rules.md`. AI cost policy: `AI_USAGE_POLICY.md`.
- Per-component notes: each component's own `AGENTS.md` in `core/`, `editor/` and `apps/*`, once they exist.
