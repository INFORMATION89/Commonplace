# Commonplace — Development Plan

**Status:** Owner-approved delivery methodology, 2026-12-12. AL-1–AL-5 remain the reliability/private-beta track. Independent product slices proceed in parallel. Initial W1 writing design sessions 01–07 are consolidated (D-037–D-043); W1 Batch 1 explicitly authorized (D-044, 2026-12-13). Historical specifications and tasks are reference material, not execution authorization.
**Date:** Initial plan 2026-11-28; reconciled 2026-12-08.
**Decision log:** [DECISIONS.md](DECISIONS.md) · **Agent rules:** [AGENTS.md](../AGENTS.md) · **Current state:** [HANDOFF.md](HANDOFF.md)

This is the active delivery plan. Follow the parallel reliability and product tracks and approved feature briefs; §10 links the archived backlog; it is not an execution sequence. The decision log records accepted decisions; [desktop](DESKTOP_DESIGN_RESEARCH.md) and [writing](WRITING_EXPERIENCE_RESEARCH.md) research record confirmed directions and distinguish open proposals. Current implementation contracts (including [CORE_API](specs/CORE_API.md)) govern the alpha. Material changes require owner approval and updated decisions.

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
| AL-5 | Private beta feedback and regression fixes | Record source revisions, OS/device, expected/observed outcomes, limitations; independently review data safety; use only synthetic data until cleared |

**Progress (2026-12-08):** AL-1 package build/load checks met; AL-2 merged (PR #10); AL-3.1 owner Pixel 7 acceptance passed and [PR #11](https://github.com/INFORMATION89/Commonplace/pull/11) merged as `135e8e4`. [Final PR CI](https://github.com/INFORMATION89/Commonplace/actions/runs/48011223786) and [merge CI](https://github.com/INFORMATION89/Commonplace/actions/runs/48012960304) passed. AL-4 is implemented in draft [PR #13](https://github.com/INFORMATION89/Commonplace/pull/13); [CI run 49042166147](https://github.com/INFORMATION89/Commonplace/actions/runs/49042166147) passed all five jobs on the code revision. Pixel and Windows physical acceptance and owner merge approval remain pending. AL-5's approved independent work may proceed, including bounded PSC changes in a separate reviewed PR. See active PRs for current evidence. This documentation update does not accept or merge AL-4.

**CI rules (owner, from AL-4 on):**
- Keep actions on maintained versions, pinned to a full commit SHA with the version tag in a comment.
- Read the job logs and label a failure as infrastructure or application before any rerun. Never rerun just to get green, and never retry a real test failure.
- No extra CI runs just for maintenance.

PSC runs independently in its own repository. Commonplace owns Markdown and local saving; PSC owns sync, provider authentication and recovery. Use platform-secure credential storage, no credentials or note contents in logs. The pinned Windows and Android packages have passed build/load checks; real sign-in, coordinated writes and sync still need AL-4 acceptance. Reuse existing PSC evidence and APIs rather than building a second engine. No paid infrastructure or public distribution implied. Keep the old tasks as later feature references; do not execute the old Mac-first sequence or repeat research already completed. Track work in a focused PR and issue, with owner-approved merges and release gates.

## 0. Product direction after alpha

The product is a native, Markdown-first personal workspace. Windows and Android are the initial consumer pair. For the W1 writing work (D-050, 2026-12-16) the macOS desktop is the primary development and evaluation platform: the shared editor stays portable, Android receives applicable shared improvements, and Windows native work follows when hardware is available. The real-note gate is unchanged. No public release date or feature milestone numbering is set by this revision.

- Develop the writing experience and minimal visual system now, independently of AL-4/AL-5 acceptance. Later features remain in the ordered product backlog; detailed scope, contracts and release boundaries require approval.
- Use the shared Rust core and pinned PSC SDK. Markdown files remain authoritative; native shells use WinUI 3, Jetpack Compose/Material 3 and later SwiftUI. CodeMirror 6 remains the approved editing-area-only direction (D-003); verify Android interaction feasibility before selecting a concrete host implementation.
- Local-first private storage and opt-in GitHub synchronization remain the alpha contract. User-selectable vaults and other providers are later decisions; Google Drive is not an alpha dependency.
- The owner approves material design, contract changes and release/merge gates. Opus coordinates and independently reviews; Sonnet and Codex own non-overlapping implementation batches (§9).
- Prototype and implement approved product slices in parallel with reliability work using synthetic notes until data-safety clearance. Release gates are not blanket blockers for independent development.

### 0.1 Confirmed writing direction

See [writing research](WRITING_EXPERIENCE_RESEARCH.md), D-031 and D-037. One primary continuous visual Markdown writing surface; raw Markdown editing is a secondary document action, not a prominent mode switch. Stable formatting on caret movement; explore a smooth animated caret with reduced-motion support. No separate reading mode. Contextual selection toolbar, slash commands and accessible keyboard/touch alternatives. Curated adjustable document typography, with a preference for both semantic-role fonts and section overrides (A + B); arbitrary inline font changes are not selected. Optional focus mode is a writing environment toggle, not another editor view. Maintain exact Markdown, selection and undo behavior, accessible editing and safe incoming-sync behavior. D-040 approves editable reusable presets, application/binder/notebook/page inheritance, both section and paragraph overrides, curated/installed/imported font sources, quick plus advanced controls and synchronization of all Commonplace appearance preferences. D-041 approves a centered adaptive column, automatic margins, editable density, collapsing title, contextual wide content and optional metadata; explore breadcrumb, local saved time and sync status collapsing with title. D-042 approves Wada plus custom palettes, accent/tinted/expressive treatments, independent app/document palettes with inheritance, derived dark appearance with manual refinement, optional decoration and composable focus. D-043 approves stable automatic document palette identity with regenerate/manual override and the owner's inferred-title-informed assignment preference; exact algorithm, inference, persistence and rename behavior remain open. Responsive navigation and controls adapt to space/input, with native appearance panels and prioritized compact metadata. Font catalog, palette catalog, anchoring, persistence, sync format, font transfer, exact layout and export remain open. Only W1 Batch 1 is authorized (D-044); no new format, dependency or later implementation is approved.

### 0.2 Confirmed desktop direction

See [desktop research](DESKTOP_DESIGN_RESEARCH.md) and D-032.

- Home is a personal desk canvas for quick capture, loose notes/stickies, manual groups and binders, not a rendering of the whole library.
- Binder opens as a structured notebook bookshelf; Notebook is a more contained canvas with pages as anchors. Sticky notes, tasks and reminders can appear in Home, Binder and Notebook contexts; page stickies may overlay or accompany pages without rewriting their Markdown. Exact placement, reference/move semantics and storage contracts remain open.
- Full global and scoped library lists, optional split editor, last-edited grouping, title/preview/path, collapsible sidebar and Show on canvas (focus an existing object or containing collection). Switching presentation never creates cards or moves content. Quick view switching and configurable defaults are design goals; shortcut mapping and persistence remain open.
- Keep D-010 Books/Sections/Pages disk mapping and D-011 task/reminder contract unchanged until separately approved. Binder/notebook are visual design concepts, not an approved migration.
- Craft-inspired personalization and actual Wada color combinations are desired; specific palettes, fonts, treatments and decoration remain research. Canvas/moodboard visual export is a future requirement; format and behavior remain open. Motion-UI is a design-language reference, not a required runtime.
- Native controls and motion first; Windows writing surfaces remain opaque and legible. Mica default, optional Acrylic/Solid are the documented desktop design direction subject to validation.

## 1. Product delivery roadmap (active order)

Each slice delivers an observable end-to-end workflow; build only the core, UI and integration needed. Order is not blanket approval of feature designs or releases. An isolated prototype may validate a later risk early.

| Slice | User outcome | Scope and dependency |
| --- | --- | --- |
| W1 — Writing | Open, write and format in a stable visual Markdown editor | Completed in an isolated Mac app and Android preview, under [evaluation](testing/W1_COMPLETION.md), refined on the Mac ([refinement](testing/W1_REFINEMENT.md), preview still needing owner testing). One Markdown document, secondary source, responsive column, contextual controls and reduced-motion fallback. [Approved W1 Batch 1 and acceptance criteria](WRITING_EXPERIENCE_RESEARCH.md#consolidated-writing-design) (D-044); Windows host later. |
| Everyday notes | Create, edit, save, find and reopen notes comfortably | Existing safe-save contract, small list/navigation improvements, quick capture and basic search as approved; verify restart and preservation. Do not wait for a complete editor or library. |
| Library | Browse and retrieve notes | Global/scoped list, title/preview/path, last-edited grouping, collapsible sidebar, optional split editor, search and native shortcuts. |
| Organization | File and connect notes | Binders/notebooks/pages, loose notes, tags, links/backlinks and attachments in small slices. Preserve D-010 disk mapping until separately approved. |
| Spatial workspace | Arrange existing notes on a personal desk | Early isolated canvas prototype may validate interaction and identity; production Home, notebook canvases, stickies, stacks, moodboards and export follow stable note identity/navigation and an approved layout contract. |
| Extended workflows | Plan, personalize and extend | Timed reminders (D-011), further typography and focus controls, integrations, location reminders and additional platforms/providers as independently scoped; retain earlier commitments. |

**Next milestone, 2026-12-17 (D-053).** One Mac app: the W1 editor and window on M1 storage, with an isolated evaluation library that survives quitting. Contract: [EDITOR_HOST](specs/EDITOR_HOST.md). Done when a person can browse, create, write, switch, rename, delete, undo, restore, quit and reopen with the same content, and the safety checks in the contract pass. Real notes and sync stay gated. Model: Claude Opus 5.5 (claude-opus-5-5).

**W1 completion, 2026-12-15.** The approved completion brief (D-046, D-047) is implemented in an isolated Mac app and Android preview, awaiting owner evaluation. See [results](testing/W1_COMPLETION.md). Real notes wait for the checklist, independent review and approval of the open contracts. Model: Claude Opus 5.5 (claude-opus-5-5).

**W1 Batch 1 review, 2026-12-14.** The [consolidated design](WRITING_EXPERIENCE_RESEARCH.md#consolidated-writing-design) and D-037–D-044 remain authoritative. The owner authorized reconstruction of missing source and approved the locked editor dependencies. The [editor](../editor/README.md) and [Android harness](../apps/android/w1/README.md) are available on `codex/w1-writing`. Browser delivery substitutes for the unavailable Mac workspace. The [earlier screen proposal](https://github.com/INFORMATION89/Commonplace/blob/codex/writing-editor-proposal/docs/WRITING_EXPERIENCE_RESEARCH.md#w1-screen-proposal-for-owner-approval) remains historical evidence. Windows and Android remain the initial product pair. Physical sync acceptance is separate from this isolated preview.

The implementation review fixed editing across hidden delimiters, partial formatting and keyboard focus. Offline Chromium regressions passed. The local Android 13 software emulator reproduced a WebView crash even with static HTML. Host recovery worked. Check rendering and source access in the existing accelerated API 37 CI run. The [W1 handoff](HANDOFF.md#w1-batch-1-reconstructed-preview-2026-12-14) records targeted tests, artifact checks, platform limits and remaining acceptance work. Engineering owns regression and device verification. Reserve owner involvement for design feedback and product decisions. Keep the review synthetic and isolated. Real notes, further appearance work, PSC changes, merge and release remain outside this authorization.

Model: exact executing model identifier and variant unavailable, version not exposed

**Design throughout:** establish the smallest reusable typography, color/surface, spacing, icon and native interaction conventions through actual screens. Expand tokens and components as needed; no speculative standalone design-system project. Refine motion alongside interactions with reduced-motion and accessibility support. Prefer working previews and early owner feedback.

**Reliability track (parallel):** finish AL-4 physical acceptance and AL-5 authorized regression fixes, .NET migration, accessibility, beta feedback and targeted PSC work. Keep separate PR ownership, reconcile dependencies at integration boundaries, and retain all release/merge gates.

Detailed scope and previous acceptance ideas: [historical feature inventory](HISTORICAL_PLAN.md#1-broader-feature-backlog-historical-mvp-scope-not-scheduled). Later slices are priorities, not approved implementation packages or release promises. No change to privacy, security, licenses, file formats, provider scope or private-alpha acceptance criteria.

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
- Codex owns W1 and design-intensive work; Sonnet owns AL-5 and may take later approved product batches. Coordinate shared boundaries and avoid duplicate changes. Design review authorizes only the specific approved implementation slice.
- Each product batch demonstrates a usable improvement; infrastructure-only work requires a concrete risk or dependency. Use risk-proportional verification per AGENTS.md; keep existing safety and required CI gates.
- Every agent must sign its contributions with its actual model identity ([D-034](DECISIONS.md), [signature rule](../rules.md#14-git-and-delivery)).

## 10. Historical backlog

[Original task list and acceptance ideas](HISTORICAL_PLAN.md#10-step-by-step-task-list-post-alpha-historical-baseline) — no active assignments. Reuse relevant work; do not restart the Mac-first plan.

## 11. Open decisions

See the open questions in [desktop design](DESKTOP_DESIGN_RESEARCH.md) and [writing experience](WRITING_EXPERIENCE_RESEARCH.md). Commercial model, release and automatic-update research remain separate ([research brief](OPUS_RESEARCH_BRIEF.md)).
