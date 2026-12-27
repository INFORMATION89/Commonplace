# Commonplace for Android — product development plan

**Status:** Draft for owner review, 2026-12-18. Design and research only; no implementation or release authorization. Author: GPT-6.2 Sol.

**Current reading guide · Model: GPT-6.** The draft originally reversed A1 and A2. The sequence below now follows D-106 through D-108 in [Decisions](DECISIONS.md). Later slices remain proposals. See [mobile design](DESIGN_MOBILE.md) for the experience and [status](STATUS.md) for where work stands.

**Android 1.0 is locked (2026-12-26).** The [1.0 list](DEVELOPMENT_PLAN.md#android-10) decides what gets built and wins over the slices below. Use the slices for their acceptance notes.

## Baseline and purpose

Extend the [active development plan](DEVELOPMENT_PLAN.md), not replace it. Android should provide fast capture and comfortable writing while preserving the desktop-first workspace model. The [handoff log](HANDOFF_LOG.md) and [Android README](../apps/android/README.md) describe the merged local-note foundation: native Compose shell, shared Rust storage, plain editor, autosave and Recently Deleted. AL-4 sync and W1 branch status must be reconciled before integration; main documentation alone is not proof of current branch acceptance.

## Product references

The following comparisons are based on official product documentation, not hands-on testing. They are evidence for design proposals, not requirements to clone products.

| Reference | Documented behavior | Commonplace implication |
| --- | --- | --- |
| [Google Keep: note creation](https://support.google.com/keep/answer/2888246?co=GENIE.Platform%3DAndroid&hl=en-gb) | Direct text capture can be configured; Back finishes editing | Make capture immediate, without requiring a binder or title first; preserve durable autosave |
| [Google Keep: organization](https://support.google.com/keep/answer/6191044?co=GENIE.Platform%3DAndroid&hl=en-gb) | Labels, colors, pins and long-press multi-selection | Consider lightweight retrieval and selection; do not equate tags with folders or colors |
| [Google Keep: widgets](https://support.google.com/keep/answer/13302793) | Single note, collection and quick capture widgets | Start with capture and note access once stable note identity and deep links exist |
| [Notion: editing](https://www.notion.com/help/writing-and-editing-basics) | Mobile editing toolbar above keyboard replaces hover controls; insertion menu and selection actions | Provide reachable formatting and insertion controls without requiring slash commands or hover; retain approved shared command semantics |
| [Notion: mobile](https://www.notion.com/help/notion-for-mobile) | Desktop columns collapse to one column on mobile | Adapt presentation to available space without rewriting stored content or desktop layout |

Further research before relevant design sessions: Obsidian mobile toolbar and vault navigation; Apple Notes folders and capture; Craft typography and document presentation; Samsung Notes notebook interactions; quiet.md writing environment. These are research targets, not verified findings. Use [Android adaptive layout guidance](https://developer.android.com/develop/ui/compose/layouts/adaptive) and [Material 3](https://developer.android.com/develop/ui/compose/designsystems/material3) as implementation references; verify current APIs before selecting dependencies.

## Proposed delivery sequence

| Slice | Deliverable | Acceptance / dependency |
| --- | --- | --- |
| [A1 · Library](ANDROID_A1.md) | Native note list, search and return | [Preview evidence](testing/ANDROID_A1.md). Keep the selected note, scroll and query. [L1](testing/ANDROID_LIST_L1.md) covers sticky headings. |
| [A2 · Writing](ANDROID_A2.md) | Shared editor, Live Preview and source, native formatting controls | [Preview evidence](testing/ANDROID_A2.md). Check text composition, selection, Undo, rotation, offline saving and return. Keep real-note clearance separate. |
| A3 Appearance | Shared typography, Wada palettes, optional focus controls and native settings | Relative typography and spacing; readable light/dark, large text; app and document appearance independent; sync only approved metadata |
| A4 Organization | Binders/notebooks/pages, tags and attachments in incremental slices | Approve identity, move/reference and storage contracts first; desktop and phone see same logical organization; attachment recovery and export tested |
| A5 Spatial workspace | Touch-friendly desk and notebook canvas | Prototype with synthetic objects first; verify pan/zoom, selection and accessibility; preserve desktop layout when switching presentations; approve layout contract before production |
| A6 Android integrations | Share intake, shortcuts, widgets and later reminders | Stable deep links, explicit permissions, safe capture while offline, no note contents exposed on lock screen without user choice |

A1 and A2 have approved preview scopes. AL-4 and AL-5 retain independent safety and device checks. An approved preview does not clear a release.

## Design sessions

1. Home and navigation: compare library-first, desk-first and configurable entry; define Back behavior, capture placement and compact/expanded navigation.
2. Writing: keyboard-adjacent versus floating controls, selection, insertion, metadata collapse, source switching, IME and hardware keyboard.
3. Library and search: recency grouping, previews, scoped lists, tags, quick capture, empty and recovery states.
4. Appearance: native Material surfaces, document typography, relative spacing, Wada treatments, focus and accessibility.
5. Organization: binder/notebook/page navigation, attachments, move versus reference.
6. Spatial workspace: mobile canvas versus alternate list presentation, gestures and desktop layout preservation.
7. Android integrations: share target, widgets, shortcuts and reminders.
8. Expanded layouts: tablet, landscape, foldable and keyboard use; review alongside earlier slices.

For each session record evidence, alternatives, recommendation, owner decision, low-fidelity screen proposal and observable acceptance criteria. Do not treat this draft as approval of a navigation bar, home layout, storage schema or dependency.

## Architecture and execution

Retain Rust note storage, PSC sync and CodeMirror 6 editing-area-only architecture. Share command semantics, Markdown behavior and approved appearance contracts; keep navigation, system integrations and settings presentation native Compose. Reuse existing W1 work rather than fork an Android editor. Preserve authoritative Markdown and existing file contracts. Use native components and centralized tokens, no speculative framework, no duplicated business logic, no unapproved dependencies. Keep app-private data and recovery protections; no real notes until cleared.

Use bounded independent implementation batches with explicit stop conditions, local targeted tests and consolidated required CI. Maintain the minimum and current-target coverage (D-108: Android 12 minimum); test Pixel, stable Android where available, TalkBack, large fonts, dark mode, rotation and IME. Record untested cases. On Mac, verify command-line build workflow before assuming the existing Windows PowerShell scripts are portable. Do not weaken tests to save usage. Keep docs-only changes separate from implementation; owner approves merges and releases.

## Entry point under review

The [first-run proposal](DESIGN_DIRECTION.md#the-first-five-minutes) starts in All Notes. The [Home study](ANDROID_HOME.md) covers the desk on a phone. A per-device start preference is still open.
