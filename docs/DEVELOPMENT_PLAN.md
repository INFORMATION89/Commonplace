# Commonplace — Development Plan

**Status:** Reconciled 2026-12-08 against D-014, D-031–D-033 and merged design research (PR #9). AL-1–AL-5 remain the active delivery plan. Post-alpha product direction is recorded below; detailed writing milestones are not approved. Historical specifications and tasks are reference material, not execution authorization.
**Date:** Initial plan 2026-11-28; reconciled 2026-12-08.
**Decision log:** [DECISIONS.md](DECISIONS.md) · **Agent rules:** [AGENTS.md](../AGENTS.md) · **Current state:** [HANDOFF.md](HANDOFF.md)

This is the active delivery plan. Follow AL-1–AL-5 and approved feature briefs; §10 links the archived backlog; it is not an execution sequence. The decision log records accepted decisions; [desktop](DESKTOP_DESIGN_RESEARCH.md) and [writing](WRITING_EXPERIENCE_RESEARCH.md) research record confirmed directions and distinguish open proposals. Current implementation contracts (including [CORE_API](specs/CORE_API.md)) govern the alpha. Material changes require owner approval and updated decisions.

---

## First milestone — private Commonplace sync alpha (active plan)

The first real product slice is a Windows PC and Android phone sharing Markdown notes through PSC. Do not wait for the complete editor, organization system or PSC 1.0. Use this as the foundation of Commonplace, not a disposable parallel app.

**Scope:** native note list and editor, new/open/edit/rename/delete, durable local autosave, opt-in GitHub connection to a private test repo, manual sync, visible last result and actionable errors, conflict copies with keep-both/choose-version/decide-later options, safe disconnect. Plain Markdown editing is sufficient for alpha; the approved CodeMirror editing-area architecture remains the direction for the richer editor. No advanced formatting, canvas, images UI, search, tags, reminders, AI, sharing or custom motion system in this first slice. Standard platform controls and accessibility basics.

**Order and acceptance:**

| Step | Deliverable | Done when |
|---|---|---|
| AL-1 | Pin and validate required libraries; coordinate PSC Windows binding with PSC #85/#86; agree minimal file/save/host contract using existing PSC API | C# and Kotlin packages build from a recorded revision; no new speculative framework or duplicated sync engine |
| AL-2 | Windows native shell and reusable Rust note storage | Create, edit, rename and safely delete disposable notes; reopen offline with exact bytes; atomic save and stale-write protection tested |
| AL-3 | Android native shell using same note semantics | Same local workflow on a real phone; local data remains accessible without network |
| AL-4 | PSC opt-in GitHub sync on Windows + Android, pinned private alpha | PC note appears on phone, phone edit appears on PC; both offline edits preserved; safe deletion, recovery after interruption, no redundant content transfers after convergence, disconnect leaves local notes intact |
| AL-5 | Private beta feedback and regression fixes | Record source revisions, OS/device, expected/observed outcomes, limitations; independently review data safety; use only synthetic data until cleared. **Status 2026-12-13:** done in CI-pending code: .NET 10, empty-join message, Android interrupted-sync test, accessibility; PSC fixes in PSC PR #94. Pending device/owner: Pixel returning-note check, Windows .NET 10 smoke test, TalkBack/Narrator/keyboard/high-contrast, live revocation test, certificate-validation dependency approval. Not accepted. |

**Progress (2026-12-08):** AL-1 package build/load checks met; AL-2 merged (PR #10); AL-3.1 owner Pixel 7 acceptance passed and [PR #11](https://github.com/INFORMATION89/Commonplace/pull/11) merged as `135e8e4`. [Final PR CI](https://github.com/INFORMATION89/Commonplace/actions/runs/48011223786) and [merge CI](https://github.com/INFORMATION89/Commonplace/actions/runs/48012960304) passed. AL-4 is in review in [PR #13](https://github.com/INFORMATION89/Commonplace/pull/13); see that PR for its own current tests, evidence, outstanding issues and review gates.

**CI rules (owner, from AL-4 on):**
- Keep actions on maintained versions, pinned to a full commit SHA with the version tag in a comment.
- Read the job logs and label a failure as infrastructure or application before any rerun. Never rerun just to get green, and never retry a real test failure.
- No extra CI runs just for maintenance.

PSC runs independently in its own repository. Commonplace owns Markdown and local saving; PSC owns sync, provider authentication and recovery. Use platform-secure credential storage, no credentials or note contents in logs. The pinned Windows and Android packages have passed build/load checks; real sign-in, coordinated writes and sync still need AL-4 acceptance. Reuse existing PSC evidence and APIs rather than building a second engine. No paid infrastructure or public distribution implied. Keep the old tasks as later feature references; do not execute the old Mac-first sequence or repeat research already completed. Track work in a focused PR and issue, with owner-approved merges and release gates.

## 0. Product direction after alpha

The product is a native, Markdown-first personal workspace. Windows and Android are the initial consumer pair; macOS follows. No public release date or feature milestone numbering is set by this revision.

- After AL-4 and focused AL-5 stabilization, prioritize the writing experience in product design. Continue research before approving implementation batches. Retain the broader organization, canvas, reminders, personalization, export and other feature backlog; exact sequencing and release boundaries remain to be decided.
- Use the shared Rust core and pinned PSC SDK. Markdown files remain authoritative; native shells use WinUI 3, Jetpack Compose/Material 3 and later SwiftUI. CodeMirror 6 remains the approved editing-area-only direction (D-003); verify Android interaction feasibility before selecting a concrete host implementation.
- Local-first private storage and opt-in GitHub synchronization remain the alpha contract. User-selectable vaults and other providers are later decisions; Google Drive is not an alpha dependency.
- The owner approves product design, contract changes and release/merge gates. Opus coordinates and independently reviews; Sonnet implements coherent batches (§9).
- Product design can proceed in parallel with alpha implementation as documentation only.

### 0.1 Confirmed writing direction

See [writing research](WRITING_EXPERIENCE_RESEARCH.md) and D-031. Exactly two editable views: Live Preview (default, minimal visible syntax) and Markdown source. No separate reading mode. Contextual selection toolbar, slash commands and accessible keyboard/touch alternatives. Curated adjustable document typography, with a preference for both semantic-role fonts and section overrides (A + B); arbitrary inline font changes are not selected. Optional focus mode is a writing environment toggle, not another editor view. Maintain exact Markdown, selection and undo behavior, accessible editing and safe incoming-sync behavior. Font catalog, inheritance, section anchoring, persistence and appearance sync/export are open; no new format or dependency is approved.

### 0.2 Confirmed desktop direction

See [desktop research](DESKTOP_DESIGN_RESEARCH.md) and D-032.

- Home is a personal desk canvas for quick capture, loose notes/stickies, manual groups and binders, not a rendering of the whole library.
- Binder opens as a structured notebook bookshelf; Notebook is a more contained canvas with pages as anchors. Sticky notes, tasks and reminders can appear in Home, Binder and Notebook contexts; page stickies may overlay or accompany pages without rewriting their Markdown. Exact placement, reference/move semantics and storage contracts remain open.
- Full global and scoped library lists, optional split editor, last-edited grouping, title/preview/path, collapsible sidebar and Show on canvas (focus an existing object or containing collection). Switching presentation never creates cards or moves content. Quick view switching and configurable defaults are design goals; shortcut mapping and persistence remain open.
- Keep D-010 Books/Sections/Pages disk mapping and D-011 task/reminder contract unchanged until separately approved. Binder/notebook are visual design concepts, not an approved migration.
- Craft-inspired personalization and actual Wada color combinations are desired; specific palettes, fonts, treatments and decoration remain research. Canvas/moodboard visual export is a future requirement; format and behavior remain open. Motion-UI is a design-language reference, not a required runtime.
- Native controls and motion first; Windows writing surfaces remain opaque and legible. Mica default, optional Acrylic/Solid are the documented desktop design direction subject to validation.

## 1. Later product work (not scheduled)

| Area | Direction |
| --- | --- |
| Writing | Prioritize the two-view editor, typography, formatting and interaction research. [Writing experience](WRITING_EXPERIENCE_RESEARCH.md) |
| Organization | Connected library/search, binders, notebooks, pages, loose notes, tags and contextual navigation. [Desktop design](DESKTOP_DESIGN_RESEARCH.md) |
| Spatial workspace | Home, notebook canvases, stickies, moodboards and visual export. |
| Personal use | Timed reminders, links/backlinks, images, reference capture and personalization; location reminders later. |
| Platform and distribution | macOS later; additional providers, user-selected folders, iOS/Linux, commercial licensing and secure updates require separate review. Content collaboration and AI are not approved for alpha. |

Detailed feature inventory and older acceptance ideas: [historical plan](HISTORICAL_PLAN.md#1-broader-feature-backlog-historical-mvp-scope-not-scheduled). These are not release promises. Approve usable vertical slices after design review. The private alpha's exclusions and acceptance criteria above remain unchanged.

## 2. Architecture

- Native WinUI 3 and Jetpack Compose/Material 3 shells; SwiftUI later. CodeMirror 6 is allowed only in the editor area (D-003), with Android host feasibility to validate. No Electron or custom motion runtime requirement.
- Shared Rust core owns note content and durable local writes. PSC owns provider transport, synchronization and generic coordination; integration belongs at the native host boundary. Use the actual pinned SDK and existing interfaces, never a competing sync engine.
- No mandatory server, Commonplace account or telemetry. No network in core/editor; provider communication is explicit and opt-in in the host. Local Markdown is authoritative. Use secure credential storage and keep private recovery/state outside the synced library.
- Current alpha storage, file and deletion contracts: [CORE_API.md](specs/CORE_API.md), D-006, D-014–D-021 and [PSC SDK](PSC_SDK.md). The active sync contract and acceptance evidence are reviewed with AL-4. No new schema or sync category implied.

## 3. File format

Follow the current core contract and decision log. Historical [vault layout, Markdown dialect, frontmatter and workspace metadata proposals](HISTORICAL_PLAN.md#3-file-format-specification-historical-broader-design) are retained for later review, not active implementation requirements.

## 4. Core API

[Current contract](specs/CORE_API.md). [Historical proposed extensions](HISTORICAL_PLAN.md#4-core-api-historical-proposed-extensions) require revalidation.

## 5. Editor bridge

The editor boundary stays local, vault-bounded and strictly secured. [Historical bridge proposal](HISTORICAL_PLAN.md#5-editor-bridge-contract-historical-proposal-revalidate-before-richer-editor-work) is not a current API. Validate against the approved writing design before implementation.

## 6. Design guidelines

- **Follow each platform's design guidelines:** Apple Human Interface Guidelines on macOS; Fluent 2 and Windows design guidelines on Windows; Material 3 on Android.
- **Standard values only:**
  - Use native UI spacing, fonts (SF Pro / Segoe UI Variable / Android system), colors and control sizes. Document typography is separately customizable per §0.1; approved app-specific tokens remain centralized.
  - Never invent pixel values when a system value exists.
  - App-specific values (the editor content width, for example) are defined once as design tokens:
    - Swift: `DesignTokens.swift`
    - C#: `DesignTokens.xaml`
    - Editor: CSS custom properties fed by the native `theme` message, so the editor always matches the app.
- **Standard components first:**
  - Mac: `NavigationSplitView`, `List`, `Table`, `.searchable`, `Settings` scene, `commands`.
  - Windows: `NavigationView`, `ListView`, `AutoSuggestBox`, `ContentDialog`, Mica.
- **Icons:**
  - Use system icon sets: SF Symbols on Apple only; Segoe Fluent Icons / Fluent UI System Icons on Windows; Material Symbols on Android.
  - AI may propose icon choices, draw simple glyphs when no system icon fits, and make mockups.
  - **AI does not generate art.** The app icon and any illustrations are real art from the owner.
- **Motion:** prefer native system animations, keep interactions interruptible and respect reduced motion. Tactile design and Motion-UI behavior are references, not a requirement to import a custom runtime.
- **Accessibility:** every control has a label, full keyboard navigation, VoiceOver/Narrator tested on the main flows, minimum contrast from system colors.
- **Mockups:** before each UI phase, the agent produces a short screen list and low-fidelity mockups for owner approval (tasks 3.0 and 5.0).

---

## 7. Quality and guardrails

| Guardrail | How |
|---|---|
| Formatting and lint | Rust: `cargo fmt` + `clippy -D warnings`. Editor: Prettier + ESLint (strict TypeScript). Swift: `swift-format`. C#: `dotnet format` + analyzers as errors. |
| Tests | Rust: unit tests and property tests (round-trip, conflicts) on the fixture vaults. Editor: Vitest plus Playwright tests in a real browser. Apps: XCTest/XCUITest on Mac, MSTest + UI smoke test on Windows. |
| CI | Retain current Rust Windows/Linux, dependency, Windows app and Android emulator coverage (API 26 and current target). Add relevant checks as features/platforms are implemented. Required CI must pass on the final PR revision; diagnose failures before rerunning, batch changes and prefer focused checks during iteration. |
| Data-safety suite | Required tests: never lose or rewrite unknown content; conflict instead of overwrite; behavior when power is lost mid-save; mass-delete protection; behavior with cloud placeholder files. |
| Performance budgets | With a 10,000-note fixture vault: cold index under 10 s; search under 100 ms; opening a note under 100 ms; no dropped frames while typing. Budgets are defined in `docs/specs/PERFORMANCE.md` and checked by benchmark tests. |
| Dependencies | Only explicitly approved dependencies, with pinned versions and recorded license checks. §8 links historical candidates, not blanket approval; additions require owner approval. |
| Licenses | `docs/LICENSES.md` inventory. `cargo-deny` and npm license checks run in CI. |
| Security | No core/editor network access, a strict editor CSP, vault-bounded file serving, opt-in PSC provider transport in the host, secure credential storage and no secrets in the repository. |
| Review | Every PR: CI plus a self-review against the task's acceptance criteria. Data-safety PRs also get an independent review session (§9). |
| Versioning | SemVer `0.x` before 1.0. Public version and release timing remain open. File-format changes need a migration plan. |

## 8. Dependencies

Current manifests, lockfiles, [license inventory](LICENSES.md), [PSC SDK](PSC_SDK.md) and accepted decisions govern actual pins. [Historical candidates](HISTORICAL_PLAN.md#8-dependency-reference-historical-candidates-verify-current-approved-pins) are not blanket approvals. Research maintained alternatives and review licenses before adding a dependency.

## 9. AI development workflow

See D-033, [AGENTS.md](../AGENTS.md) and [AI_USAGE_POLICY.md](../AI_USAGE_POLICY.md).

- Opus coordinates: interpret approved design, establish bounded contracts and acceptance criteria, make architectural recommendations, investigate difficult technical/security problems, and independently review completed batches. Do not implement routine application code that Sonnet can handle.
- Sonnet implements coherent batches, makes routine decisions within approved contracts, tests and documents the work, and prepares working builds and PRs.
- Reuse existing sessions; ask the owner for a session if none is available. Do not spawn subagents. Assign substantial related work with a clear stop condition; let Sonnet work independently, avoid repetitive polling and handoffs, and review at meaningful checkpoints.
- Work on focused branches, consolidate related changes, test locally where practical, run appropriate CI once on the coherent revision, and investigate actual failure evidence before another run. Never drop coverage or bypass required checks to save usage.
- Use real Windows/Android device feedback early. No dependency on local Android Studio/emulators; command-line tools and CI emulator coverage are valid. Do not require system virtualization changes.
- Follow approved acceptance criteria, dependency/license reviews, privacy, no hard-coded UI values outside design tokens, no duplicated components or animations, no speculative frameworks/abstractions. Escalate material product, architecture, format, dependency and security decisions. Keep the owner informed in plain language, record limitations, update handoff, and merge/release only with approval.
- Documentation-only design work may be prepared separately; it does not authorize application implementation.
- Every agent must sign its contributions with its actual model identity ([D-034](DECISIONS.md), [signature rule](../rules.md#14-git-and-delivery)).

## 10. Historical backlog

[Original task list and acceptance ideas](HISTORICAL_PLAN.md#10-step-by-step-task-list-post-alpha-historical-baseline) — no active assignments. Reuse relevant work; do not restart the Mac-first plan.

## 11. Open decisions

See the open questions in [desktop design](DESKTOP_DESIGN_RESEARCH.md) and [writing experience](WRITING_EXPERIENCE_RESEARCH.md). Commercial model, release and automatic-update research remain separate ([research brief](OPUS_RESEARCH_BRIEF.md)).
