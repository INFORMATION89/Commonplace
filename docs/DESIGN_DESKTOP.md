# Design · Desktop (Windows and macOS)

**Status:** Consolidated design reference, 19 December 2026. Owner-confirmed direction only where [D-032](#decisions) or the desktop research says so; everything else is a proposal. It does not authorize implementation.

Model: SubQ Savant 1.4 Free

This is the short version agents should read before desktop UI work. The detailed evidence and references stay in [desktop design research](DESKTOP_DESIGN_RESEARCH.md), [List and Canvas](LIST_AND_CANVAS.md) and [development plan](DEVELOPMENT_PLAN.md) §0.2. Precedence: [DECISIONS.md](DECISIONS.md) governs, then the research, then this summary.

## The model

Home → Binder → Notebook → Page, all views of one library.

| Where | What it is |
|---|---|
| **Home** | A personal desk canvas: quick capture, loose notes and stickies, manual groups and binders. It is not a rendering of the whole library. |
| **Binder** | A structured bookshelf of notebooks. |
| **Notebook** | A more contained canvas with pages as anchors. |
| **Page** | The writing surface. A sticky may sit beside or over a page without rewriting its Markdown. |
| **List** | A complete alternative to the canvas, not a fallback. All Notes covers the full library, including unplaced notes. |

Breadcrumbs plus a direct route Home keep deep navigation predictable. The same note must be reachable through the canvas and the list.

## Principles

1. **Two arrangements, one library.** Home and List never hold separate copies. A note may be unplaced and still listed.
2. **Moving is not filing.** Dragging a card changes layout only. Filing into a binder or notebook is a separate explicit operation with rename, conflict and recovery behavior.
3. **Home is arranged by hand.** Never auto-populate it with every file, and never guess that the cluster nearest the origin matters most.
4. **Return people to their place.** Restore list scope, query, filters, selection and scroll where practical. Search → open → back must not restart the search.
5. **Cards earn their space.** Titles and identity before preview lines. Hide previews before labels collide when zoomed out.
6. **Native first.** Standard controls, platform menus and keyboard behavior before custom ones. A custom control needs a real product need.
7. **The writing surface stays opaque and readable.** Mica, Acrylic or glass belong to chrome, never under body text.
8. **Every spatial action has a non-spatial path.** Keyboard commands, list view and explicit menu actions must cover what the canvas offers.

## Platform rules

- **Windows:** WinUI 3, native title bar with content extending into it. Mica default for persistent chrome; Acrylic for transient surfaces; Solid always available. Segoe UI Variable, Fluent icons, `NavigationView`, `ListView`, `AutoSuggestBox`, `ContentDialog`. Keep caption controls, Snap, DPI and narrow windows working.
- **macOS:** SwiftUI with AppKit interop only for a real platform gap. `NavigationSplitView`, `List`, `Table`, `.searchable`, `Settings` scene, `commands`. SF Pro and SF Symbols only on Apple platforms.
- **Editor area:** CodeMirror 6 only, inside the system web view (D-003). Bundled local files only, no network, strict CSP, vault-bounded assets, native theming. Everything around it stays native.

## Interaction rules for agents

- Never create, move, duplicate, file or delete a note as a side effect of search, filtering, pinning or a view switch.
- When a switch would leave an open editor, use the existing save and conflict rules. Preserve the open editor when only a neighboring pane changes.
- Show on canvas focuses an existing placement. If the note lives only in a notebook, offer that notebook. If unplaced, say so and keep Open available.
- Pin changes library order only. Moving a card changes position only.
- Keep the current collection visible; never let a hidden list filter make canvas objects appear deleted.
- Prefer native animation; keep it interruptible and respect reduced motion.
- No hard-coded visual values outside the component's design tokens.
- Accessibility is acceptance, not polish: keyboard-only capture, open, search, move, group and ungroup; canvas cards need names, roles, selection and focus; check Narrator/VoiceOver, contrast themes, text scaling, reduced motion and transparency disabled.

## Open questions (do not decide silently)

- Are Binder and Notebook display names for Books and Sections, or distinct levels with their own rules?
- Is there one Home per library, and does its layout sync between devices?
- What is a sticky's underlying note identity, and how do references and moves behave?
- Which view defaults are global, per container or inherited?
- Exact split-editor behavior, shortcut mapping and persistence.

Record any change to accepted organization in a new owner-approved decision first.

## Decisions

[D-010](DECISIONS.md) file mapping · [D-011](DECISIONS.md) tasks and reminders · [D-003](DECISIONS.md) editor web view · [D-032](DECISIONS.md) desktop spatial and list direction.
