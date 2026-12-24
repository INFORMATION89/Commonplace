# Design · Desktop (Windows and macOS)

**Status.** Desktop summary. Follow [owner decisions](DECISIONS.md), current contracts and the [active plan](DEVELOPMENT_PLAN.md) before research or this summary. Design direction alone does not authorize implementation.

Consolidation review · Model: GPT-6

Model: SubQ Savant 1.4 Free

Use the [library contract](specs/LIBRARY_UI.md) for navigation and shortcuts, [F7](F7.md#word-count-and-style-picker) for Mac refinements, and [desktop research](DESKTOP_DESIGN_RESEARCH.md) for platform comparisons.

## The model

**Planned spatial hierarchy.** Home → Section → Notebook → Page. This describes one route through the library. Loose notes remain directly accessible. The [folder mapping](DESKTOP_DESIGN_RESEARCH.md#d-010-and-file-mapping) is open.

| Where | What it is |
|---|---|
| **Home** | The main view of the library, always populated: sections, notebooks, loose notes and stickies on a desk, with quick capture. List is the secondary view. See [the decision](DECISIONS.md#d-032-addendum--the-desk-is-the-main-view). |
| **Section** | A named area holding notebooks and loose notes. D-032 calls it a bookshelf; the [newer proposal](LIST_AND_CANVAS.md#how-the-desk-looks-on-the-mac--proposal) moves away from that and is not final. |
| **Notebook** | A more contained canvas with pages as anchors. |
| **Page** | The writing surface. A sticky may sit beside or over a page without rewriting its Markdown. |
| **List** | The secondary view, built first. It is still complete: All Notes covers the full library, filed or loose. |

Keep the location of a note distinct from the [route back to it](LIST_AND_CANVAS.md#back-follows-the-visit-location-follows-the-filing). A breadcrumb above the writing area is a proposal. The Mac toolbar omits the document title and path under D-061.

## Principles

1. **Two arrangements, one library.** Home and List never hold separate copies. Every loose note is on the desk, and a filed note is inside its section or notebook.
2. **Moving is not filing, unless you drop it somewhere that files.** Moving a card around the desk changes its position only. Dropping a loose note on a section [files it there](LIST_AND_CANVAS.md#how-the-desk-looks-on-the-mac--proposal) (owner's choice, 23 December 2026); dropping it on a notebook does the same, as proposed. The target says so before release. Filing keeps its rename, conflict, recovery and Undo behavior.
3. **The desk fills itself, and people arrange it.** Sections, notebooks and loose notes [appear by themselves](LIST_AND_CANVAS.md#the-desk-is-the-main-view); notes in a notebook stay inside it. Never move something a person has placed, and never guess that the cluster nearest the origin matters most.
4. **Return people to their place.** Restore list scope, query, filters, selection and scroll where practical. Search → open → back must not restart the search.
5. **Cards earn their space.** Titles and identity before preview lines. Hide previews before labels collide when zoomed out.
6. **Native first.** Standard controls, platform menus and keyboard behavior before custom ones. A custom control needs a real product need.
7. **The writing surface stays opaque and readable.** Mica, Acrylic or glass belong to chrome, never under body text.
8. **Every spatial action has a non-spatial path.** Keyboard commands, list view and explicit menu actions must cover what the canvas offers.

## Platform rules

- **Windows:** WinUI 3, native title bar with content extending into it. Mica default for persistent chrome; Acrylic for transient surfaces; Solid always available. Segoe UI Variable, Fluent icons, `NavigationView`, `ListView`, `AutoSuggestBox`, `ContentDialog`. Keep caption controls, Snap, DPI and narrow windows working.
- **macOS.** Use native SwiftUI and AppKit controls. The note list uses an AppKit table under D-061. Keep SF Pro and SF Symbols for native controls and respect the chosen typeface in the document.
- **Writing area.** CodeMirror 6 runs only in the editor web view, with bundled local assets and no network calls. The [Windows alpha](../apps/windows/README.md) currently uses a native plain Markdown editor. Keep surrounding controls native on both platforms.

## Interaction rules for agents

Before changing Mac List controls, check the [control placement map](LIST_AND_CANVAS.md#mac-control-placement) for order, context and narrow layouts. Preserve existing positions. Flag any missing slot or unapproved addition for design review. Model: GPT-6.

- Never create, move, duplicate, file or delete a note as a side effect of search, filtering, pinning or a view switch.
- When a switch would leave an open editor, use the existing save and conflict rules. Preserve the open editor when only a neighboring pane changes.
- Show on canvas focuses an existing placement. If the note lives only in a notebook, offer that notebook. A loose note is always on the desk.
- Pin changes library order only. Moving a card changes position only, unless it is dropped on a section or notebook.
- Keep the current collection visible; never let a hidden list filter make canvas objects appear deleted.
- Prefer native animation; keep it interruptible and respect reduced motion.
- No hard-coded visual values outside the component's design tokens.
- Accessibility is acceptance, not polish: keyboard-only capture, open, search, move, group and ungroup; canvas cards need names, roles, selection and focus; check Narrator/VoiceOver, contrast themes, text scaling, reduced motion and transparency disabled.

### Mac List feedback and visual acceptance

**First visual pass · Proposed · Model: GPT-6.2 Sol.** Compare current and proposed versions with the same synthetic library. Open Travel, enter Japan, read a titled note with two paragraphs, a quote and a photo, then create an untitled sticky. Also try a three-line note, a two-line title and an empty notebook. Capture roomy and narrow Mac windows in light and dark mode. Check that Everyday looks composed without opening Appearance, the notebook is recognizable with color disabled, and the sticky feels distinct while remaining as readable as a note. Test larger type, increased contrast, Reduce Motion and keyboard focus. See [Everyday](WRITING_EXPERIENCE_RESEARCH.md#everyday-first-visual-pass) and [notebook and sticky appearance](LIST_AND_CANVAS.md#notebook-symbol-and-color). Notebooks follow the approved [notebook color on the page](LIST_AND_CANVAS.md#notebook-color-on-the-page).

**Shared fade for content changes · Owner direction · Model: GPT-6.2 Sol.** Use the same short fade when someone switches a List destination, switches inspector tabs, or deliberately replaces the contents of a comparable panel. Fade only the incoming content. Keep the inspector tabs, divider, list header and editor steady. Settle on one transition per action, with the new controls ready immediately.

Reuse the existing Motion and Timing code in the Mac app. Give the fade one editable duration and easing in the motion tokens. Use the native transition for controls that already animate and coordinate the timing of equivalent effects across surfaces. For a matching editor effect, use the existing editor motion configuration. Avoid introducing a bridge or a general animation framework for this correction.

Apply the fade selectively to deliberate content changes. Preserve direct feedback for typing, filtering, selection, scrolling, dragging, pinning and individual row updates. Skip the fade under Reduce Motion. Check rapid switching, Back, Find autofocus, keyboard focus, VoiceOver and scroll restoration. Changes to duration or easing should be reviewable in one place for each component.

**Mac editor toolbar material · Owner decision, 23 December 2026 · Model: Claude Opus 5.6.** Keep the translucent glass in [D-112](DECISIONS.md#d-112--the-editor-toolbar-is-translucent-glass-2026-12-21-owner-request). This replaces an earlier note here (GPT-6.2 Sol) that restored the default SwiftUI toolbar material. Preserve the positions of Saved and the writing controls.

Find the last working revision using the system material and restore that path. Remove the custom editor toolbar backdrop, tint, mask and fade that replace it. Let the system handle the scroll edge, appearance and Reduce Transparency. Compare text and a bright inline image crossing the toolbar in light and dark, windowed and full screen. Verify the first scroll, the adjacent panes and the controls’ hit targets.

Model: GPT-6 · Proposed checks for the [List trial](LIST_AND_CANVAS.md#mac-list-daily-use-trial). Use the [control map](LIST_AND_CANVAS.md#mac-control-placement) for positions.

| Moment | Expected response |
|---|---|
| Hover, focus or select | Keep text and icons stationary. Use the native hover and focus treatments. Selection takes priority over Wada tint. Preserve the type symbol and meaningful location even with color disabled. |
| Pick up and move | One lift, one valid destination highlight. Crossing an icon, label or disclosure within that row must not restart it. Invalid targets clear the highlight. Escape returns to the same position. Supply Move To… without dragging. |
| Land or cancel | Update the path in place when the note remains in order. Otherwise animate one relocation or one gap closure after success. A failed move leaves the source intact. Avoid a simultaneous full-list fade. |
| Save, file or undo | Normal saves use the toolbar. For reversible changes reuse the existing Undo message over the writing area. Acknowledge the destination. After the pointer leaves or keyboard focus moves away, resume dismissal. A previous timer must never close a newer message. Keep Undo reachable via the menu after dismissal while valid. |
| Fail or conflict | Keep the draft and show a persistent explanation next to the affected action with Retry, Choose Location… or Review Versions as applicable. Do not replace an unresolved save failure with a routine success message. |

Compare before and after at the same window size with one long title, one empty note, duplicate names and mixed notebook and sticky colors. Check the alignment of title, count, search, headings and row text. Compare Find and Appearance from the same divider. Repeat with both side panes hidden, dark appearance, increased contrast, large text, reduced transparency and Reduce Motion. With motion reduced, preserve the final focus and destination cues without travel. Confirm keyboard and VoiceOver descriptions name the affected item and destination.

## Open questions (do not decide silently)

- Are sections and notebooks only display names for folder levels, or distinct levels with their own rules? The [names](DECISIONS.md#names-under-review) changed on 23 December 2026.
- Does the desk's layout sync between devices? [One desk per library](DECISIONS.md#d-032-addendum--home-and-moodboard-formats) is settled.
- What is a sticky's underlying note identity, and how do references and moves behave?
- Which view defaults are global, per container or inherited?
- Exact split-editor behavior, shortcut mapping and persistence.

Record any change to accepted organization in a new owner-approved decision first.

## Decisions

See [Decisions](DECISIONS.md) for D-003 (editor), D-010 (filing), D-011 (tasks), D-032 (spatial views) and D-109 (Mac appearance).
