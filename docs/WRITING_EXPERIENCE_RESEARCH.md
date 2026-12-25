# Writing in Commonplace

**Reading guide · Model: GPT-6.** D-047 authorized the W1 evaluation. The [results](testing/W1_COMPLETION.md) record its limits. Start with the updated product summary and the [cross-platform review](#cross-platform-writing-review). Earlier session notes preserve design history. Use [library controls](specs/LIBRARY_UI.md), [Mac refinements](F7.md#word-count-and-style-picker) and [Android guidance](DESIGN_MOBILE.md#writing-on-the-phone) for later platform choices.

## W1 writing completion — consolidated design brief

**Status (2026-12-14):** Owner-approved product design and planning directions, sessions 01–13. **Implementation authorized by D-047 and completed for evaluation 2026-12-15** with synthetic notes only; see [results](testing/W1_COMPLETION.md). This section is the product specification; earlier session records below preserve decision history. Where they conflict, this brief and the latest explicit owner decisions take precedence. Existing security, dependency, storage and release rules remain in force.

### Product requirements

The table includes later owner decisions. The original W1 delivery instructions and session records below are historical. They do not reopen completed work.

| Area | Approved direction |
| --- | --- |
| Editing | Continuous visual Markdown, secondary source action, stable completed formatting, contextual transformations and continuation, smart Enter/Backspace, shared undo and selection. Nearby animated caret only if accurate; distant jumps immediate, reduced-motion fallback. |
| Native shell | CodeMirror remains the shared editing area; macOS uses native menus, popovers, toolbar, inspector and settings. Transparent integrated title/toolbar, supported system scroll-edge effects first. Stable selection toolbar appears after completed selection, anchored without independent scroll animation, preserves selection, does not compete with native context menu. Retain configurable mobile floating/keyboard-adjacent controls. |
| Toolbar | Mac uses Aa, checklist, insert and document options with a separate Inspector button under D-050. For the approved next arrangement see the [D-109 addendum](DECISIONS.md#d-109-addendum--mac-toolbar-and-style-choices-owner-decision). |
| Formatting | Bold, italic, strikethrough, inline code, editable links, H1–H6, bullet/number lists, nesting/indentation, checklists, quotes, dividers, fenced code, editable tables, images and attachments. Evaluate CommonMark + GFM; no proprietary syntax assumed. Footnotes, math, highlights, underline and callouts not approved. |
| Commands | Keep manual access to formatting. On Mac, ⌘K searches notes and available menu commands under D-081. Where supported, slash opens commands at an empty paragraph. Preserve input on dismissal. Android A2 keeps slash literal under D-107. |
| Advanced interactions | Tables: visual cells, Tab/Shift-Tab, add/remove/reorder rows/columns, alignment, spreadsheet paste, contextual wide layout; no formulas/merged cells. Links: click edits, Cmd-click opens, Shift-Command-K edit/create on Mac (D-057), paste URL over selection, auto detection, open/edit/copy/remove. Code: language, highlighting, copy, optional line numbers; no execution or Markdown/slash transforms inside. Images: inline, drag/drop and paste, proportional non-destructive resize, captions and alt text. Files: compact cards, native Quick Look/equivalent. |
| Inspector | One resizable native docked full-height trailing column for Search, Outline, Info and Appearance; not floating on desktop. Native compact adaptation. Independent scrolling; preserve document anchor, selection and editor focus across reflow. |
| Search | Cmd-F follows focus under D-055. In-note search is fuzzy by default, exact matches first, contextual excerpts grouped by heading, highlight matches, case/accent-insensitive defaults, optional whole-word matching, exact mode, Find and Replace. No advanced regex selected. Automatic replace-all limited to exact matches; review fuzzy matches individually. Map rendered text to original Markdown; source search may include syntax. Separate document, library and command searches. |
| Utilities | Word/character count, reading time, heading outline, move paragraphs/list items, Paste and Match Style, Paste as Markdown, Copy as Markdown, restore last editing position, native spelling/grammar, case transformations, collapsible headings, customizable shortcuts. Outline navigation and folding separate from edits. |
| Keyboard-first | Make commands available through menus, keyboard and command search. Keep current shortcut labels, conflict detection and reset. D-058 removes post-click hints and D-098 removes floating bar tooltips. |
| Typography | Mac F7 uses four typeface previews, a curated font picker and controls for overall size, width and line spacing. Preserve existing hidden overrides. Use [D-109](DECISIONS.md#d-109--mac-f7-appearance-and-adaptive-command-palette-2026-12-20-owner-decision) for preset defaults. |
| Layout | Center the writing column, adapt margins and accommodate wide blocks. Keep the title separate from Markdown H1. On Mac D-061 keeps the title on the page, without repeating it in the toolbar. |
| Palettes | Complete verified Wada catalog for manual selection, curated eligible subset for automatic assignment; custom/favorites, independent application/document palettes with inheritance, derived dark with manual refinement. Accent-only default; Tinted and Expressive optional. Stable title-informed local automatic identity, untitled fallback, retain on rename/duplicate, regenerate/manual override/reset. No remote inference. Optional decoration remains approved design direction. |
| Focus | Composable chrome hiding, sentence/paragraph emphasis, typewriter scrolling; off by default; View/options/shortcut access, clear exit, preserve document and selection. |

### Session 13 — approved planning contracts

- Markdown content remains authoritative and separate from appearance metadata, managed attachments and application preferences. Appearance-only changes must not rewrite Markdown. Preserve unknown metadata, unsupported syntax, encoding and line endings.
- Property-level appearance inheritance: application → section → notebook → page → text under a heading → paragraph; explicit overrides and reset to inherited. Preserve that styling when content moves. Stable anchor, nested boundary, split/merge, duplication and external-edit behavior require a proposed contract and review before persistent representation.
- Managed local attachment copies; preserve originals during resize, stable references on rename, safe removal, missing-file placeholders and system previews. Relative portable references, vault bounds, import validation, limits, recovery, cleanup, deduplication and PSC sync require a reviewed contract; no silent permanent deletion or overwrite. Synthetic fixtures only before real-note gate.
- Synchronize appearance preferences through PSC as approved product goal: presets, palettes, document appearance and section/paragraph styles. Toolbar and shortcut preferences are platform-specific (do not apply another platform's bindings); device-local inspector geometry and last editing position initially. Sync font intent, not font binaries by default. OS accessibility remains local. Whether platform-specific preference sets sync between same-platform devices is still open; no PSC change or new schema approved. The [initial PSC scope](DECISIONS.md#d-014-addendum--whole-library-sync-owner-decision) covers Markdown notes only.
- One consolidated independent Codex assignment, with ordered internal checkpoints, and separate safety gate for real-note integration. This is approval of planning directions only, not authorization to implement a new batch.

### Original W1 execution boundary

Historical assignment fulfilled for evaluation under D-047. The accompanying acceptance gates describe that pass.

Use existing clean W1 session/branch and approved shared editor architecture. Reconcile this documentation from PR #14 into the implementation checkout, without losing local changes or parallel AL-5 work. Deliver one coherent runnable isolated Mac evaluation using synthetic documents, with Android compatibility maintained. First correct foreground caret/selection and formatting integrity, then complete approved editing actions, native UI/command registry/search, typography/palettes/layout/focus, and engineering audit. Use native platform APIs and pinned supported dependencies first; propose any required new dependency, schema, storage or bridge contract for owner review rather than assuming authorization. In-memory/temporary synthetic fixture implementations may demonstrate appearance and assets without claiming persistent or synchronized support. If a feature depends on an unapproved contract, implement only the safe approved portion and report the exact decision needed. No production note access, PSC modifications, merges or releases.

### Acceptance gates

- Reproduce and resolve owner-reported selection anomaly in foreground WKWebView; distinguish actual copied range, newline and painting. Verify clicks, bidirectional drags, wrap/hidden markers, native clipboard, vertical navigation, Command-Delete, system accent/contrast, formatting toggles and no accumulating syntax.
- Test every approved editor operation against Markdown round-trip, ordinary undo, source/visual switching, Unicode, English/Spanish input and IME, literal/unsupported syntax, existing save/conflict boundaries. Verify table/link/code/asset interactions with synthetic fixtures.
- Native UI: actual native popovers/menus/inspector, toolbar customization and access to Find through the inspector and Edit menu, keyboard-only navigation and shortcut conflicts/reset, safe search ranges/replacement, selection/scroll through resize, inspector reflow, typography changes, focus and reduced motion. No competing overlays or custom fake menus.
- Verify accessibility and performance, including large documents, light/dark, contrast, VoiceOver and Android TalkBack/Gboard where available. Distinguish automated, simulated and physical checks; unavailable platforms explicitly unverified. Do not claim W1 acceptance from M1 checklist or existing automated suites.
- Audit hardcoded UI/geometry, duplicate logic, unsupported APIs, dependencies/licensing, arbitrary timing, resource lifecycles, accessibility and regressions. Reuse maintained mechanisms; no speculative framework. Local checks first, proportional CI, preserve required gates.
- Deliver runnable Mac evaluation, targeted regression checklist, current limitations, code/engineering review and recommendation for integration. Existing PR #15 reports outstanding foreground drag, native clipboard, IME, accessibility and device checks; preserve these until verified.
- Real-note integration requires owner-approved secure host bridge and appearance/asset contracts, independent safety review, save/reopen/conflict/recovery/renderer-loss tests and required release gates. No merge or production release without approval.

### Remaining technical decisions

These are bounded engineering proposals, not reasons to reopen approved visual design: exact supported Markdown extension configuration; native inspector/scroll effect feasibility and keyboard routing; search ranking and Unicode offsets; appearance/shortcut schema and platform mapping; section anchors; attachment paths, size limits, caption/resize metadata and lifecycle; verified font/Wada assets; secure native bridge and real-note/sync integration. Routine implementation decisions within the approved scope can be delegated after authorization; material architecture, dependency, format, storage and security changes remain review gates.

Model: GPT-6.2

## Consolidated writing design

**Historical design sessions.** Earlier alternatives below include superseded shortcuts, configurable type roles and platform trials. Refer to [Product requirements](#product-requirements) for current choices.

This is the original sessions 01–07 baseline, retained for history and existing links. The W1 writing completion brief above consolidates subsequent owner decisions; D-044 remains the only authorized implementation scope.

| Area | Approved direction | Decision |
| --- | --- | --- |
| Editing | One continuous visual Markdown writing surface. Completed formatting stays stable during caret movement. Raw source editing is a secondary action, no separate reading mode. | D-037 |
| Typing | Contextual structural/inline transformation, formatting continuation and smart Enter/Backspace. Preserve literal Markdown, source fidelity and undo. | D-038 |
| Motion | Smooth nearby caret movement, immediate distant repositioning, subtle coordinated controls, reduced-motion fallback. Actual input never waits for animation. | D-038–D-039 |
| Formatting controls | Desktop contextual toolbar plus manual access; adaptive actions with stable common positions; mobile floating or keyboard-adjacent placement configurable. Slash commands at empty paragraph start or explicit invocation. | D-039 |
| Typography | Editable reusable presets, semantic-role typography, application/section/notebook/page inheritance, text-under-a-heading and paragraph overrides. Curated offline fonts, system fonts and optional local imports. Quick plus advanced controls. | D-040 |
| Layout | Adaptive centered column, automatic margins, editable density presets, collapsing title, contextual wide content. Optional metadata; explore collapsing breadcrumbs and save/sync information. | D-041 |
| Visual identity | Curated Wada plus custom palettes, accent/tinted/expressive treatments, independent app/document palettes with optional inheritance; derived dark appearance with manual refinement; optional decoration. | D-042 |
| Automatic palettes | Diverse default note appearances; stable document identity with regenerate/manual override, informed by inferred title. Exact mechanism remains open. | D-043 |
| Focus | Independently configurable chrome hiding, sentence/paragraph emphasis and typewriter scrolling. | D-042 |
| Platform adaptation | Responsive panes, input-aware controls with user preferences, native adaptive appearance panels, prioritized compact metadata. | D-043 |
| Sync | Synchronize all Commonplace appearance preferences, including local appearance overrides, when a supported opt-in appearance-sync contract exists. Adapt geometry locally, respect OS accessibility, handle missing fonts; font binaries not automatically included. | D-040/D-043 |

### December 14 — Mac evaluation and writing-completion design checkpoint

**Status:** Ongoing owner design discussion, not authorization for a new implementation batch. The existing D-037–D-044 baseline remains in force; D-045 records the newly confirmed directions. See [W1 PR #15](https://github.com/INFORMATION89/Commonplace/pull/15) at `96e69d2` for implementation evidence. The owner reports the initial M1 checklist passed. W1 remains an isolated synthetic-note evaluation; do not infer W1 acceptance from M1 or the earlier checklist.

#### Confirmed owner feedback and choices

| Topic | Direction |
| --- | --- |
| Native first | Application menus and formatting/search controls must use actual macOS controls, not HTML imitations of system menus. Keep CodeMirror for the editing area, shared Markdown state and operations; platform shells own presentation. |
| Window toolbar | Remove the separate opaque toolbar background; prefer an integrated transparent title/toolbar treatment. Explore a progressive scroll-edge blur; exact material and system API feasibility remain open. |
| Selection toolbar | Keep contextual formatting, shown only after selection completes. It should feel native and stable, not independently animate or drift while scrolling. Exact anchoring, offscreen behavior and dismissal need validation. |
| Aa formatting | Owner chose option B: native searchable formatting popover with visual style previews. Fuzzy matching for formatting commands; preserve accessible standard menu/keyboard routes. |
| Command search | Preserve fuzzy slash-command search (partial queries, aliases and minor typos). A native searchable popover/panel rather than a simulated system menu; exact slash/explicit-search presentation remains open. |
| Find within note | Fuzzy search on by default. Owner leans toward option C (results inspector) over B (compact floating Find), specifically because excerpts show context before jumping. Inspector is preferred, not yet a final layout approval. |
| Work sequencing | Consolidate decisions first, then give Codex a substantial independent writing-experience completion assignment; no immediate coding prompt. Mac desktop is current evaluation priority; preserve Android and future Windows portability. |

**Original toolbar choice, replaced by D-050.** The search icon stays rightmost, so the opening search interface can animate from its existing position naturally. Preserve that placement and visual continuity when refining the toolbar. The surrounding control order, exact animation, and inspector/compact presentation remain open; respect reduced motion and immediate search focus.

#### Session 08 — toolbar composition (owner-confirmed, design only)

- Owner selects B (Balanced) as the default toolbar: Aa formatting, checklist, insertion (+), document options (ellipsis), and Find in note (search). Search stays at the far right, maintaining the approved opening-transition anchor.
- Owner wants toolbar customization: choose which optional controls are visible and explore reordering them. Search is excluded from reordering and stays rightmost. Proposed interpretation: Search is permanently visible; confirm if hiding it should be allowed. Other controls are customizable; exact customization interface, persistence, reset behavior and narrow-window overflow remain open. Prefer native toolbar customization where supported.
- Keep command access through native menus, shortcuts and the searchable Aa popover regardless of toolbar visibility. No duplicate formatting implementations.
- Proposed Aa contents: paragraph style previews (title, headings, body), inline emphasis/code/link actions and structural list/quote/code actions. Exact supported elements remain subject to Session 09; this is not authorization for a new Markdown dialect.
- Proposed grouping: Aa formats content, checklist is a quick action, + inserts supported elements, ellipsis exposes document options/appearance/focus/source, search finds content in the current note. Final insertion and options inventories remain open.

Model: GPT-6.2

#### Session 09 — formatting and insertion inventory (owner-approved design scope)

The owner explicitly approved the following W1 inventory on December 14:

- Inline: bold and italic, strikethrough, inline code, editable hyperlinks.
- Structure: headings 1–6, bulleted and numbered lists, nested lists and indentation, checklists, blockquotes, horizontal dividers.
- Insertion: fenced code blocks, editable tables, images and attachments.

This approval supersedes the earlier proposed deferral of images/attachments in the completion backlog below: they belong to the intended W1 design scope, but their safe storage, asset paths, import/export, permissions, previews, and real-note integration contract remain undecided. It is not authorization to change a file format, add dependencies, begin coding or access real notes. Footnotes and math were not selected; highlighting, underlining and callouts remain separate undecided proposals. Standard Markdown/CommonMark plus interoperable extensions (e.g. GFM for tables, task lists and strikethrough) should be evaluated rather than inventing proprietary syntax. Preserve unsupported syntax, source round-trip fidelity, shared undo and native command access. Exact interactions for links, tables, images and attachments still need design decisions.

Model: GPT-6.2

#### Session 09.2 — advanced editing interactions (owner-approved design scope)

- **Tables:** Directly editable cells rather than visible Markdown pipes; Tab/Shift-Tab navigation, add/remove/reorder rows and columns, column text alignment, native contextual actions, spreadsheet tabular paste, contextual expansion beyond the writing column with constrained-screen fallback. Preserve interoperable Markdown; merged cells, formulas and spreadsheet calculation are excluded.
- **Links:** Ordinary click positions the editing caret; Command-click opens a link; Command-K creates/edits; pasting a URL over selected text creates a hyperlink; native contextual actions for open/edit/copy/remove; automatic URL detection enabled by default. Preserve safe URL handling, Markdown fidelity and undo. No background link fetching or editor network access authorized.
- **Code blocks:** Language selection, syntax highlighting, copy-code action and optional line numbers; disable Markdown transformations and slash commands inside code. No execution.
- **Images:** Drag/drop and clipboard insertion, proportional resizing, optional captions and accessible alternative text. The approved interaction set does not explicitly settle the separate A/B/C attachment-presentation vote; visual inline images with compact file cards (B) remain the recommended default. Presentation customization is a later candidate. Caption/size representation and persistence need a contract rather than invented Markdown syntax.
- **File attachments:** Native file cards and Quick Look where supported; platform-specific equivalents elsewhere. Safe import, relative vault-bounded asset paths, file limits, missing assets, asset lifecycle, sync and permissions still need a contract. Do not introduce remote requests, arbitrary filesystem access or actual user-note access in the isolated preview.
- These choices refine the approved Session 09 inventory. No coding, dependency, storage/schema, sync, merge or release authorization. Validate portability to Android and Windows and maintain one shared Markdown model with native platform controls.

Model: GPT-6.2

#### Session 10 — document search and writing utilities (owner-approved design scope)

**Search:** Owner approved fuzzy matching by default, exact matches ranked first, contextual excerpts, grouping by heading, highlighting matches in the document, case-insensitive and accent-insensitive defaults, optional whole-word matching, and Find and Replace. Advanced regular expressions were not selected. Preserve the rightmost search toolbar anchor, accessible keyboard navigation, and a clear exact-search alternative; replacement safety and mapping between rendered text and Markdown still need technical specification. The context-rich native inspector (C), compact fallback (B), and shared Search/Outline/Info inspector composition remain preferred/proposed presentation rather than separately confirmed layout decisions.

**Writing utilities:** Owner explicitly approved word and character count, estimated reading time, document outline, moving paragraphs and list items, Paste and Match Style, Paste as Markdown, Copy as Markdown, restoring the last editing position, native spelling and grammar, text case transformations, collapsible headings, and customizable keyboard shortcuts.

**Interaction proposals to refine:** Derive the outline from Markdown headings; navigate to heading on activation, nest and expand/collapse outline branches, highlight the current section while scrolling. Outline branch expansion is independent from folding document content. Preserve underlying source and undo when moving or transforming text; distinguish visual folding and navigation from edits. Use platform-standard shortcuts by default, allow user overrides with conflict detection/reset (proposed), and keep accessibility and platform conventions. Word count, reading-time calculation, position restoration and shortcut preference persistence require explicit semantics; do not invent new Markdown syntax or storage contracts.

**Scope:** Design approval only; no implementation, dependency, storage/schema, sync, merge or release authorization. Next: typography and appearance controls, document composition and focus.

Model: GPT-6.2

#### Session 11 — appearance interface and typography roles (owner-approved design scope)

- **Interface ABC:** A native quick appearance popover for presets, colors, text size, writing width and density; a native appearance inspector for detailed document-specific customization with immediate preview; and dedicated application settings for reusable typography presets, font collections, default appearances, custom palettes and inheritance. Give each surface a distinct responsibility and reuse the same settings model; do not duplicate settings logic or confuse appearance with Markdown formatting.
- **Independent typography roles:** Document title; individual heading levels H1–H6; body paragraphs; blockquotes; lists; inline code; code blocks; table text; captions. These nine categories are approved, with heading levels individually adjustable. Applicable properties may include family, size, weight, line height, letter spacing and paragraph spacing; exact property constraints per role remain a proposal. Keep application UI typography native, separate from document typography.
- **Existing constraints:** D-040/D-041 remain in force: editable/reusable presets, inherited appearance, section and paragraph overrides, curated/system/imported font sources, adaptive layout and no arbitrary inline font styling. Missing font fallbacks, font licensing, file import, anchor/persistence and appearance sync contracts remain open.
- **Illustrative preset concepts:** Everyday (neutral system sans), Editorial (literary serif), Journal (reflective style), Technical (monospaced); names, exact typefaces and pairings are not approved by this selection. Typography and palette selection are independent.
- **Scope:** Design only. No implementation, dependency, font asset, schema, sync, merge or release authorization. Next: palette selection, automatic identity and treatments, then document title/metadata and focus composition.

Model: GPT-6.2

#### Session 11.3 — reference audit and docked inspector direction (2026-12-14)

Owner proposes that the search inspector be a docked, full-height window column rather than a floating panel. This is the preferred desktop direction to validate; exact narrow-window fallback, toolbar transition and section-switching design remain open. Fuzzy-by-default and other Session 10 search decisions are unchanged. Session 11.2 palette behavior/default treatment has not yet been approved.

**Native layout precedent:** Apple's [SwiftUI inspector session](https://developer.apple.com/videos/play/wwdc2023/10161/) describes placing the inspector outside the navigation structure to give it the full trailing-column height, and [flexible inspector widths](https://developer.apple.com/documentation/swiftui/view/inspectorcolumnwidth(min:ideal:max:)) support resizing. [AppKit inspector split view items](https://developer.apple.com/videos/play/wwdc2023/10054/) support a full-height presentation with full-size content view. [Pages sidebars](https://support.apple.com/en-ae/guide/pages/tan0870f78aa/mac) demonstrate docked formatting/document controls. [Word accessibility guidance](https://support.microsoft.com/en-gb/accessibility/word/use-a-screen-reader-to-insert-and-change-text-in-word) documents search-pane results navigation; the general Word navigation pane differs by platform. Neither Pages nor Word establishes the exact Commonplace fuzzy/heading-grouped inspector design.

**Proposed desktop contract:** One native trailing column within the window, independently scrollable and resizable, not a floating overlay. Open via Cmd-F/rightmost Search, focus search immediately, preserve editor selection and logical scroll anchor through reflow; highlight without changing Markdown, and navigate on explicit activation. Restore focus on dismissal; independently manage inspector and editor scroll. Search/Outline/Info and Appearance could share the column rather than accumulate parallel panes. Do not force a custom animation if native inspector transitions cannot produce the desired effect; respect reduced motion. For narrow windows, investigate a compact native sheet/presentation or temporarily expanded single-pane result view rather than making a floating inspector the normal desktop behavior. Verify actual WKWebView reflow, caret/selection, divider and full-screen appearance before promising exact geometry.

**Cross-reference audit (official docs/vendor feature descriptions, not hands-on benchmark):**

| Reference | Observed precedent | Commonplace refinement |
| --- | --- | --- |
| [Apple Notes toolbar](https://support.apple.com/en-lamr/guide/notes/apd000074a4e/mac), [Apple toolbar HIG](https://developer.apple.com/design/human-interface-guidelines/toolbars), [scroll views](https://developer.apple.com/design/human-interface-guidelines/scroll-views) | Customizable toolbar, trailing search/inspector controls, system scroll-edge effects | Balanced customizable toolbar with fixed rightmost search; native groups/overflow and system edge effects first. Soft progressive blur is a preference, not a proven WebKit capability; macOS also uses hard effects. |
| [Bear editor](https://bear.app/faq/how-to-use-bears-editor/), [in-note find](https://bear.app/faq/how-to-search-text-inside-notes-in-bear/), [folding](https://bear.app/faq/how-to-fold-sections-in-bear/) | Formatting bar, information panel with statistics/contents/backlinks, compact find bar, heading/list folding, visual tables/images | Use its separation of writing/info and structural folding; Commonplace prefers context-rich docked search, not Bear's compact bar as default. |
| [Obsidian find](https://obsidian.md/help/find-and-replace), [vault search](https://obsidian.md/help/Plugins/Search) | Separate current-file find and library search, latter offers more context | Keep three search intents separate (document/library/commands); heading-grouped contextual fuzzy document search is our own combined design, not an attributed built-in Obsidian feature. |
| [Octarine editor](https://docs.octarine.app/editor/basics), [outline](https://docs.octarine.app/note-management/outline-navigation), [settings](https://octarine.app/docs/customisation/settings) | Movable find toolbar, derived outline, settings search and per-note frontmatter overrides | Learn outline and discoverability, not floating search or proprietary frontmatter by default. |
| [Notion slash shortcuts](https://www.notion.com/help/keyboard-shortcuts), [Bear Markdown](https://bear.app/faq/how-to-use-markdown-in-bear/) | Command discovery and accessible formatting routes | Native searchable Aa popover and native slash UI backed by one command registry; preserve ordinary slash input, focus, state and source. |
| [Typora tables](https://docs.typora.io/guide/tables), [links](https://docs.typora.io/guide/links), [images](https://docs.typora.io/guide/images), [settings](https://docs.typora.io/guide/settings) | Direct cell manipulation, link toolbars/editing, image path/alt-text controls, customizable key bindings | Strong functional precedent for approved advanced interactions. Avoid arbitrary markup for image sizing/captions; ensure structural commands and clipboard changes have one undo history. |
| [GFM specification](https://github.github.io/gfm/), [Quick Look](https://developer.apple.com/documentation/quicklookui/) | Portable tables/tasks/strikethrough, ordinary Markdown links/images; system file previews | Evaluate CommonMark + selected GFM extensions; safe local asset contract still required, and no arbitrary HTML execution. Native Quick Look for approved attachments, not a custom file viewer. |
| [Bear typography](https://bear.app/faq/typography-options/), [Ulysses editor customization](https://help.ulysses.app/dive-into-editing/editor-customization-guide), [themes](https://help.ulysses.app/en_US/styles-themes/editor-themes), [Craft customization](https://www.craft.do/customize) | Semantic font roles, editor typography/spacing independent of export, theme colors, document styling | Keep approved ABC settings, one appearance model, native chrome independent of document theme, editable presets. Avoid duplicate settings logic and arbitrary per-word styles. |
| [iA Writer settings](https://ia.net/writer/support/basics/settings), [Typora settings](https://docs.typora.io/guide/settings) | Sentence/paragraph focus, typewriter scrolling, optional hidden chrome | Keep composable focus features with independent toggles and clear exit, not another editing mode. |
| [Quiet README](https://github.com/s1dashu/quiet-md/blob/main/README.md) | Vendor-reported local file organization, multiple editing features and source preservation | Continue using as reference for document behavior, not permission to adopt GPUI, rich format or commercial icon assets. |

Additional design/engineering decisions to settle before completion assignment: (1) exact inspector modes, focus and narrow-width behavior; (2) exact/fuzzy ranking within heading groups and safe replace-all only for literal matches (proposal), accent and case matching should map accurately to original Unicode text; (3) image/attachment placement and safe storage/preview/size/caption semantics; (4) initial font and verified Wada catalog and palette treatment/assignment (not yet approved); (5) appearance inheritance/persistence/section anchoring, shortcut settings, metadata/focus/title; (6) test selection through real Mac drag, IME, clipboard, native menus, resize and document reflow. Native UI feasibility does not establish W1 editing correctness. No dependency, new format, implementation, merge or release authorized. No images or private notes copied.

Model: GPT-6.2

#### Session 11.4 — owner confirmation of reference audit and color behavior (2026-12-14)

The owner confirms the recommendations of Session 11.3 and the previously offered palette behavior choices, with a correction to the default treatment: **Accent only is the default; Tinted is an option.** Retain Expressive as an optional treatment under D-042 (not the default).

- **Inspector:** Native docked, resizable, full-height trailing column, not a floating desktop overlay. Share the column between Search, Outline, Info and Appearance. Adapt the presentation natively on narrow windows. The rightmost search button is the fixed transition anchor; prefer supported native transitions and scroll-edge effects, preserve logical scroll/caret/selection and immediate focus, and respect reduced motion.
- **Toolbar and commands:** Prefer platform toolbar customization; native system menus/popovers, common command registry and standard native shortcuts. Preserve rightmost Search from reordering. Exact compact presentation and toolbar hide rules remain refinable.
- **Editing interoperability:** Evaluate CommonMark plus GFM for approved formatting; native Quick Look for file attachments; no invented syntax, unapproved dependency or arbitrary local file/network access. The owner confirms the recommendation to limit automatic replace-all to exact matches and review fuzzy matches individually. Define literal matching, Unicode mapping and replacement undo semantics before implementation.
- **Focus:** Independent presentation controls as previously approved; no separate editor mode.
- **Palette behavior:** Automatic title-informed local palette assignment for new notes, retain palette on rename and duplication, manual regeneration and manual/custom selection, favorite palettes, light/dark variants, collection appearance inheritance. Untitled notes receive an appropriate curated palette; reset should respect inherited/automatic appearance. Palette assignment stays stable during ordinary editing. The exact algorithm, verified Wada catalog, contrast derivation, defaults and persistence/sync contracts remain to be specified.
- **Design process:** Owner asks to include an optional free-text comments field in future decision questionnaires so qualifications can be submitted together with selections. Continue design before coding; no new implementation, format, dependency, storage, PSC, merge or release authorization.

Model: GPT-6.2

#### Session 12 — document composition and keyboard-first direction (owner-approved design scope, 2026-12-14)

The owner approved all eight proposed choices:

- Initial curated font catalog: native system font, Source Sans 3, Source Serif 4, IBM Plex Sans, IBM Plex Serif, IBM Plex Mono; verify actual distributions, glyph coverage, licenses and notices before bundling. Installed and imported fonts remain approved design goals, not authorization for font import implementation.
- Complete verified Wada collection for manual selection, with a curated eligible subset for automatic palette assignment. Candidate dataset: [dictionary-of-colour-combinations](https://github.com/mattdesl/dictionary-of-colour-combinations); check provenance, edition, completeness and licensing independently before bundling. Accent-only remains the default treatment; Tinted and Expressive optional.
- Expressive editable document title that collapses into the native window header; separate title identity from Markdown H1, use existing safe rename behavior.
- Optional metadata and breadcrumb: breadcrumb above title, optional edited/save times, compact sync status when applicable, tags/origin/statistics in Info. Local save and remote sync are distinct; failures/conflicts remain visible.
- Independent focus controls, disabled by default: hide surrounding chrome, sentence/paragraph emphasis and typewriter scrolling; access through View, document options and configurable shortcuts. Preserve clear exit, selection and text.
- Visual inline images and compact file attachment cards; safe asset storage, resize/caption representation and native preview contract still open.
- Resizable docked full-height inspector with native compact adaptation, sharing Search/Outline/Info/Appearance; no floating desktop inspector.
- Native customizable toolbar with permanently visible, fixed rightmost Search, including when other controls are hidden or reordered.

**Additional owner direction:** Customizable shortcuts with a searchable settings page like Obsidian; keyboard-first interaction for relevant tasks; prominently visible keyboard guidance where helpful, inspired by Arc. Apply this principle across Commonplace, including future application/library/canvas slices, without expanding W1 into their implementation. Writing actions must be usable without a mouse.

**Reference check:** [Obsidian Hotkeys](https://obsidian.md/help/hotkeys) and [Settings](https://obsidian.md/help/settings) document searchable shortcut settings, assigning/removing shortcuts and filtering assigned commands. Its [Command palette](https://obsidian.md/help/Plugins/Command%2Bpalette) supports fuzzy command matching. Arc's [2022 release notes](https://resources.arc.net/hc/en-us/articles/20498417809815-Arc-for-macOS-2022-Release-Notes) describe shortcut-revealing tooltips and action discovery; its [Windows release notes](https://resources.arc.net/hc/en-us/articles/22513842649623-Arc-for-Windows-2023-2026-Release-Notes) explicitly confirm displaying shortcuts in command-bar suggestions as on Mac. Apple's [keyboard guidance](https://developer.apple.com/design/human-interface-guidelines/keyboards/) emphasizes standard shortcuts and Full Keyboard Access; [context menu guidance](https://developer.apple.com/design/human-interface-guidelines/context-menus) discourages adding shortcut labels to native context menus. Documentation-based references, not hands-on tests.

**Proposed refinement (awaiting owner confirmation):** one semantic command catalog with stable command identifiers, labels/aliases, category, availability, default per-platform binding and current user binding. Native menu bar, Aa, slash/command search, toolbar tooltips, inspector and shortcut settings consume the same state/actions. Searchable native Settings → Keyboard Shortcuts page with fuzzy command-name search, assigned/unassigned filters, current/default bindings, recording, clearing, per-command reset, reset all with confirmation and conflict checks (distinguish contexts; reject reserved OS shortcuts where identifiable). Preserve standard text navigation, IME and accessibility; do not map every action by default. Prefer shortcuts in native menu items, command search results and relevant tooltips, and concise contextual key hints during keyboard-oriented workflows; no permanent badges on every toolbar button or custom labels in native context menus. Arrow/Tab/Shift-Tab/Enter/Escape semantics follow native controls and preserve editing focus/selection when dismissed. No global key interception or new shortcut framework by assumption. Windows/Android external keyboards get platform conventions; persistence, sync scope and cross-platform mappings remain open. Later app slices can add library/canvas/quick navigation commands to the same catalog without W1 implementing those screens.

**Scope:** design only. No code, new dependencies, asset acquisition/bundling, storage or bridge format, sync, merge or release authorized. Remaining work: settle keyboard interaction details and technical contracts for appearance, section anchors, assets, editor integration and acceptance criteria.

Model: GPT-6.2

#### Session 12.2 — keyboard-first interaction (owner-approved design scope, 2026-12-14)

The owner explicitly approved all ten proposed keyboard-first decisions, with no exceptions or additional comments:

- Searchable native keyboard shortcut settings inspired by Obsidian, including filtering commands by name/alias and assigned/unassigned state.
- Fuzzy search across available commands.
- Current shortcut labels alongside command search results, revealed in toolbar tooltips and accessible focus descriptions, plus concise contextual keyboard navigation hints for keyboard-oriented interfaces.
- Conflict detection when assigning shortcuts; individual and global reset. Preserve native editing, accessibility and reserved OS behavior.
- Full keyboard navigation throughout writing controls, preserving editor focus and selection when dismissing menus, popovers and inspectors. Use native keyboard conventions and accessible alternatives.
- One shared semantic command registry for future application features; platform-specific default shortcuts and a single current-binding source for menus, tooltips, command search and settings. Do not implement future library/canvas actions in W1.

These decisions confirm the Session 12 refinement above. Exact key assignments, persistence, cross-device shortcut mapping, contextual conflict resolution, and platform adapters remain engineering/design details to specify. No global keyboard interception, new framework, dependency, storage format, implementation, merge or release authorized.

Next: Session 13 — safe technical contracts and final implementation scope.

Model: GPT-6.2

#### Search proposal to refine

- Native inspector opened with Command-F, searchable current-note content, contextual excerpts with matched text and nearest heading where applicable, match count and keyboard navigation. A compact floating Find control is a candidate adaptation for narrow windows, not a separate default experience.
- Exact matches first, fuzzy matching enabled by default; exact-only mode available. Case/accent-insensitive matching proposed for English and Spanish, with optional case, accent and whole-word controls. Decide fuzzy ranking, typo tolerance, ordering and no-match behavior.
- Highlight matching visible text in the editor without changing the document or losing the existing editing position unnecessarily. Map rendered text ranges to authoritative Markdown, including mixed-format phrases; hidden syntax searchable in source mode only (proposed).
- Proposed Mac bindings: Command-F Find, Command-G next, Shift-Command-G previous, Command-E use selection, Escape close; Option-Command-F Find and Replace proposed, verify system conflicts. Keep library search separate (Shift-Command-F proposed); formatting/slash search is a third distinct function.
- Find and Replace proposed, exact replacement by default; fuzzy matches require explicit review rather than automatic replace-all. Preserve formatting and ordinary undo. Regex is an advanced candidate only.
- A shared native inspector for results and future document outline is a candidate; no new generalized panel framework authorized.

#### Evaluation findings and acceptance blockers

Earlier owner feedback: mispositioned click/caret and drag selection, line skips with arrows, formatting toolbar appearing during drag, non-native controls, intermittent Command-Delete no-op, italic/code marker accumulation, fuzzy slash search. The stabilized build reports measured-line layout corrections, release-based toolbar timing, fuzzy search, parsed formatting and native window toolbar/Writing menu; PR #15 records tests and limitations. Do not reopen these as all unfixed or declare all accepted.

New owner observations after the stabilized build:
- Floating formatting controls still look non-native and animate oddly during scrolling; title/toolbar background is visually separate; command menus still look non-native.
- A sentence selection sometimes appears to extend into the next sentence/line. The supplied screenshot shows a highlighted rectangle beyond the selected line and below it. Root cause not established: distinguish actual text-range error, selected newline and selection painting; compare copied text/underlying range against visual bounds. Fix and verify on actual foreground macOS WebKit, including both drag directions, wrapped lines, hidden markers and list prefixes. The screenshot also shows low dark-mode selection contrast; system accent with legible foreground is a proposed default.
- Right-click screenshot already shows a native WebKit/system menu, alongside the floating HTML toolbar. Extend the existing native behavior where supported; do not build a fake context menu. Dismiss competing formatting UI while contextual menu is active (proposed).
- Reported tests at 96e69d2: 26 Node tests, five browser suites, 78 click checks, native Mac smoke and API 36 emulator. Foreground held-pointer drag, native system clipboard, intermittent delete path, native input methods, VoiceOver, physical Pixel/Gboard/TalkBack, API 37 and Windows remain open per PR. No claim of physical acceptance or independent verification of the evaluation build by this documentation author.

#### Reference inventory — owner-provided Apple Notes and W1 screenshots, December 14

Apple Notes reference shows native grouped toolbar (format, checklist, table, attachment and other system actions), integrated window chrome, legible accent selection, and right-click actions for Look Up, Translate, system web search, cut/copy/paste, Paste and Match Style, Paste as Markdown, paragraph styles, Font, checklist/check state, Move Item, Attachments, Share, spelling, substitutions, transformations, speech, light note background, AutoFill and Services. W1 screenshot shows the existing system menu (including spelling, substitutions, transformations, Font, speech, direction, share and Services), but the app-specific Markdown commands are missing and the floating toolbar remains visible.

Proposed: preserve supported system actions; add paragraph/inline styles and Markdown-aware clipboard actions, links and list commands as supported. Audit native Font and text transformations so they cannot bypass the Markdown state or undo. Attachments, sharing real notes and other library operations are separate scopes. System AI actions are under OS control, not a requirement for a Commonplace AI feature. More owner app screenshots are expected; keep this inventory extensible. No screenshots or private note text copied to the repository.

#### Completion backlog — proposals, not authorized scope

| Area | Current state / remaining choices |
| --- | --- |
| Formatting | Existing bold, italic, inline code, basic headings, paragraph, bullet/number lists, quote. Candidates: strikethrough, checklists, link editing, nested lists/indentation, horizontal dividers, fenced code blocks, tables. Footnotes optional; highlighting/underline require dialect/representation decision. Images/attachments now included in owner-approved W1 design scope (Session 09); safe asset contracts and implementation sequencing remain open. Preserve literal/unsupported syntax; no proprietary Markdown by assumption. |
| Native UI | Final top toolbar contents and overflow, Aa popover contents, slash/explicit command interface, context menu inventory, selection-toolbar stable slots, platform keyboard/accessibility, scroll-edge treatment. Prefer SF Symbols and platform controls, no arbitrary hardcoded values. |
| Search | Fuzzy default confirmed; finalize inspector/compact presentation, matching, excerpts, keyboard navigation, source mapping, exact mode and replacement semantics. |
| Typography and layout | D-040/D-041 already approve editable presets, semantic roles and scoped overrides, adaptive column, density, collapsing title and optional metadata. Remaining: default font pairing/catalog, quick/advanced panel composition, title vs H1, metadata and layout details. No arbitrary inline font styling. |
| Appearance | D-042/D-043 already approve Wada/custom palettes, three treatments, independent app/document colors, derived dark, stable title-informed palette assignment, optional decoration and composable focus. Remaining catalog/provenance, initial presets, assignment/regeneration algorithm, UI placement, persistence/anchors/sync contracts and font licensing/fallback. |
| Writing utilities | Owner-approved Session 10 utilities above, including customizable keyboard shortcuts. Automatic URL detection and editable links approved in Session 09.2; Find and Replace approved in Session 10. |
| Engineering | Foreground selection/caret and clipboard correctness, undo/redo and source fidelity, native shortcuts, IME/accessibility, large document responsiveness, dark/contrast/reduced motion, audit hardcoded values and custom workarounds. Test interactions, not only unit logic. Shared commands/state and native adapters rather than duplicated platform editor logic. |
| Real note integration | Separate gate after editor acceptance: minimal secure bridge, save/reopen, conflicts/recovery and note switching. See PR #15 editor README before M2 integration; no PSC/AL-5 changes or real-data access in the practice app. |

#### Next design checkpoint

Finish reference review and approve the exact formatting/utility inventory, toolbar and search/formatting presentation, appearance controls and initial scope. Then consolidate one bounded completion assignment with clear acceptance criteria and an isolated runnable Mac evaluation (Android compatibility preserved). The owner wants substantial independent work, not repeated tiny prompts. Routine engineering choices may be made independently within approved scope; no new dependency, framework, format, storage contract, merge or release without approval. Full inherited/synchronized appearance, imported font handling and persistent paragraph/section overrides need explicit contracts before implementation; do not silently drop earlier commitments or assume they are part of the next batch.

Model: GPT-6.2

### Implementation sequence — Batch 1 approved

Use existing W1 prototype and native shells; no architecture replacement. Deliver small coherent product batches rather than build the whole appearance system first. Batch 1 is authorized by D-044 (2026-12-13); all later scope boundaries are proposals only.

**Batch 1 — W1 editor (authorized):** stabilize continuous visual Markdown (including source access, contextual transformations/continuation, structural editing, ordinary undo, hidden-marker boundaries, literal/escaped/unsupported syntax), desktop/mobile formatting controls and contextual slash activation. Add the approved nearby-caret and subtle motion behavior where feasible using maintained existing facilities. Use a minimal reusable role typography/spacing/color foundation, adaptive writing width and automatic margins; simple title/header composition and secondary source action. Preserve native shell and existing approved resizing. A working Mac harness and isolated Android preview with synthetic notes are the feedback checkpoint; reuse existing code and report actual constraints. Do not block this batch on the full preset editor, palette catalog, library panes, sync or new metadata.

**Everyday notes and document presentation:** after owner approves the editor batch, plan safe native save/reopen integration, accessible collapsing title and optional metadata (actual local-save versus sync evidence), density and basic appearance settings, real curated palette samples with provenance and a limited automatic-color study. Keep navigation tied to existing product slices; no new organization subsystem solely for the editor.

**Extended personalization:** progressively deliver editable/reusable presets, inherited collection/page/section/paragraph styling, safe font import, Wada/custom palettes and all treatments, automatic assignment/regeneration, optional covers and composable focus. Full cross-device appearance is a product requirement, not a prerequisite for basic writing. Specify persistence, anchors, conflict semantics, licensing, fallback and PSC boundary separately before implementing them. Do not defer the approved features indefinitely or quietly reduce them to local-only preferences.

### Batch 1 acceptance criteria

- Opening a note, moving caret, selecting text and viewing/changing presentation without edits never rewrite Markdown. Completed formatting remains visually stable; secondary source editing is reversible in ordinary undo history.
- Typed Markdown, toolbar actions and shortcuts produce equivalent supported Markdown operations. Completed expressions, explicit format toggles, list continuation/exit and Backspace behave as approved. Preserve literal text, unknown metadata, unsupported syntax, Unicode, line endings and existing save/conflict safeguards.
- Selection, insertion point, logical scroll anchor and undo history survive supported view changes, keyboard opening and resize. Focus and native selection/IME remain usable. Smooth caret movement is interruptible; distant movement and reduced-motion paths are immediate.
- Controls have accessible labels/keyboard alternatives; mobile positioning is configurable in the approved design, with a safe fallback under screen constraints. Slash menu does not intercept URLs, paths, ordinary slashes or code, and dismissal does not erase text.
- Targeted fixture/editor checks and Android emulator/device feedback validate the changed interactions, including source round-trip, clipboard/selection boundaries, IME and rotation. Keep all existing security/data-safety coverage and required release checks; no real notes/credentials or PSC integration in the isolated preview.
- If a chosen behavior is not feasible with current CodeMirror/native host, document the limitation and propose the smallest alternative for owner review. No custom editor framework, new dependency, data format or architecture change without separate approval.

### Remaining decisions and feasibility questions

- Automatic colors: reconcile title-informed choice with stable identity. Candidate: use existing explicit/inferred title locally at initial assignment, associate the result with the stable ID; preserve palette on rename unless regenerated. This is a proposed interpretation, not a final algorithm. Determine fallback for untitled notes, same titles, renamed/duplicated notes, legacy IDs and catalog revisions. No remote title classification or additional content scanning assumed.
- Final font/palette catalog, Wada provenance, exact design tokens, icon placement, timing/easing, title/metadata composition and compact/default mobile control placement remain refinable.
- Appearance persistence, section anchors, inheritance precedence, font file rights and cross-device synchronization require explicit contracts. Keep appearance separate from authoritative Markdown; no new schema approved.
- The owner has approved Batch 1 and these acceptance criteria (D-044). Codex owns the editor/product batch, Sonnet continues independent AL-5 work, Opus coordinates shared boundaries; existing agent/CI/merge/release rules apply. No later batch, new dependency, schema, sync contract, merge or release is authorized.

## Cross-platform writing review

20 December 2026 · Model: GPT-6. Research against GitHub main `c573c4a`. These are recommendations and source findings for owner review. The W1 brief above and later decisions govern. No device tests in this pass. The [Windows alpha](../apps/windows/README.md) currently edits plain Markdown. Compare outcomes there without assuming it has the shared visual editor.

### From a blank page to the first sentence

Keep the title separate from the first Markdown heading. [Bear](https://blog.bear.app/2023/07/get-started-with-bear/) uses the first line as a title. That saves one step, but Commonplace already lets people name a file independently of its contents. Keep ordinary writing out of the filename. The [capture comparison](LIST_AND_CANVAS.md#where-does-a-new-note-go) covers title-first and body-first entry.

**Recommendation.** Request initial focus once, only for the note the person just created. If they tap the body, begin dictation or move to another field while the document loads, honor their later action. Reopening an existing note should restore the reading place. On touch, wait for an editing action before raising the keyboard. A hardware keyboard user should be able to reach both fields directly. While the title is active, body formatting must never change a previous body selection.

### What will the next formatting action do?

[Word’s Mini toolbar](https://support.microsoft.com/en-us/word/use-the-mini-toolbar-to-format-text) brings frequent commands close to selected text. Preserve the desktop selection bar and manual keyboard access. On Android keep the existing docked trial and floating option, with room for native handles and clipboard actions. [Compose semantics](https://developer.android.com/develop/ui/compose/accessibility/semantics) let an accessible state describe the same choice a sighted reader sees.

| Starting point | Expected outcome when choosing Bold | Feedback |
|---|---|---|
| Insertion point in plain prose | The next text is bold. Cancelling before typing leaves no empty markers. | Show the pending state immediately. |
| Plain selection | Format the selected words once. | On, with the range still available. |
| Partly bold selection | Extend bold across the eligible selection. A second activation removes it. | Distinguish Mixed from On and Off before the first press. |
| Title, unavailable command or protected source region | Leave the previous body selection untouched. | Hide or disable actions that cannot apply. |

**Evidence.** The [editor regression](../editor/test/format.test.mjs) already covers extending bold across a mixed range. The [Mac floating bar](../apps/macos/Sources/App/Floating.swift) announces Mixed but draws it as On. [Android’s writing toolbar](../apps/android/app/src/main/kotlin/org/commonplace/android/ui/WritingScreen.kt) exposes mixed semantics but draws the same icon for active and inactive commands. Recommend a distinct non-color mixed indicator and visible active state. Undo and Redo are actions and should never appear selected. Check a backward selection and native text composition before changing shared editor behavior.

### Copy and paste without surprises

[Pages](https://support.apple.com/en-gb/guide/pages/tan6f943622b/mac) separates ordinary paste from matching the destination style. Keep Commonplace’s explicit Markdown and plain-text actions discoverable. A user should be able to predict a paste from the current clipboard and the command they chose.

**Priority source finding.** [Clipboard.markdownFor](../editor/src/clipboard.mjs) compares incoming plain text with the last internal copy after normalizing line endings. [The paste handler](../editor/src/editor.mjs) can then insert the earlier Markdown. Equal visible words do not establish that it is the same copy. A later external copy could regain a previous link or formatting.

**Discriminating check.** In a synthetic note copy a formatted link labeled “Trip”. Paste once into ordinary prose to check internal fidelity. Then copy plain “Trip” from a different app and paste into an empty paragraph. Inspect source for an unexpected link. Repeat with the explicit plain-text action and Undo. If the current clipboard cannot establish the origin, prefer its present content. Do not read the clipboard in the background. This risk needs reproduction before choosing a fix.

### Focus without losing the writing position

[iA Writer](https://ia.net/writer/support/editor/focus-mode?tab=focus-mode-mac) offers sentence and paragraph focus. For Commonplace, recommend one **Emphasis** choice with Off, Sentence and Paragraph. Leave Hide Interface and Typewriter Scrolling independent. Preserve D-082’s entry defaults and D-089’s reachable exit. A change to the approved Mac menu or remembered choices needs owner review.

The [shared editor](../editor/src/editor.mjs) already treats sentence and paragraph as mutually exclusive. [Mac Settings](../apps/macos/Sources/App/SettingsWindow.swift) shows independent toggles that run editor commands directly. The [window controller](../apps/macos/Sources/App/WindowController.swift) remembers paragraph as a Boolean. Its calculation can clear sentence emphasis when an unrelated focus option changes. Compare Settings and the View menu by choosing Sentence, toggling Typewriter, then leaving and re-entering Focus. Verify what remains selected and where typing resumes. Keep source text and the selection unchanged.

### Return to the same words

Use one synthetic note with two identical paragraphs, a list and an image. Select the second occurrence, open and dismiss Find without navigating, then resize. Preserve the logical range and the same nearby passage even when lines wrap differently. A deliberate jump to a match should remain at that match. When reopening after a document change, avoid silently selecting another identical phrase by text alone.

On Android include keyboard dismissal and a cancelled Back gesture. On desktop include the transition between keyboard and pointer. On Windows, [ShowDocument](../apps/windows/Commonplace.App/MainWindow.xaml.cs) restores a caret offset after replacing text. Verify a nonempty selection separately when a save inserts metadata. Distinguish refreshing the same note from opening another. Preserve line endings, Undo and save safeguards. See [Android writing behavior](ANDROID_A2_MODERN.md) and the [editor host contract](specs/EDITOR_HOST.md).

## Rich content and attachments

20 December 2026 · Model: GPT-6 · Cross-platform research. D-046, D-050, D-051 and D-053 in the [decision log](DECISIONS.md) cover the writing direction and local handling. The [current sync scope](specs/SYNC_CONTRACT.md#2-folders-and-scope) is Markdown notes only. The transfer, presentation and export choices below are proposals.

### One trip, from capture to another device

Imagine adding a station photo and a ticket PDF to Trip, then placing the photo on a travel moodboard. At the station, the phone is offline. The useful question is “Can I open my ticket?” A saved note alone cannot answer it.

| Moment | Recommended experience |
|---|---|
| Add | Keep **Attach File…** as the single explicit action. Support paste and drop on desktop and a native picker on touch. Show the insertion point. Keep typing possible while copying. If copying fails, preserve the draft and offer Retry without inserting a broken link. |
| Read | Show pictures inline, centered at the approved Automatic size. Keep alt text distinct from a visible caption. Use a compact card for other files with name, type, size and a clear Preview or Open action. Preserve the filename at larger text sizes. Return from preview to the same sentence. |
| Reuse | Let people choose an existing library file for a board. A note and a moodboard can reference the same photo. Resizing changes its presentation in that location. Removing it from either surface leaves the original and other references intact. |
| Check before leaving | In the sync summary, show “Trip · 1 of 2 attachments available on this device” when known. Name the missing file and explain what to do. Leave ordinary writing free of repeated success badges. |
| Arrive offline | Open any downloaded file locally. If a file is known to be remote, show **Available after sync** and offer **Sync Now** when connected. For an excluded type explain “PDFs don’t sync yet.” For an unresolved reference say **File unavailable** and offer **Locate File**. Never infer a remote copy from a link alone. |

The [editor contract](specs/EDITOR_HOST.md#attachments) already requires a durable local copy before inserting a relative link. The [core contract](specs/CORE_API.md#looks-and-attachments) uses one shared attachments folder, unique readable names and a 10 MiB import limit. Explain a refusal before changing the note. Keep the original unchanged. A move between folders can change the relative path even when a rename within one folder does not.

### What should sync through PSC?

[Obsidian](https://obsidian.md/help/attachments) shows how a pasted image becomes a regular file. Its [sync settings](https://obsidian.md/help/sync/settings) distinguish categories. [Joplin](https://joplinapp.org/help/apps/attachments/) separates attaching a file from when it downloads. For Commonplace, favor predictable offline access after a successful manual sync over extra download settings in the first release.

| Option | What someone can count on | Cost |
|---|---|---|
| Notes only, current scope | Text travels. A link may point to a file on another device. | A photo or ticket can be absent even after a successful note sync. |
| Notes plus supported images, recommended first expansion | Photos used by notes and approved boards can travel with the library. Keep downloaded originals available offline. | PDFs still need clear local-only treatment. Board files require their own scope approval. |
| Add PDFs, then consider other categories | A trip can include a readable ticket on another device. | Requires provider, file size, preview and recovery checks for each category. Avoid silently adding every locally accepted type. |

**Scope and consent.** Keep the whole-library connection. Before widening an existing connection, preview eligible files, total size and exclusions. Explain that original photos can carry metadata. Offer to keep the current scope. Start with supported managed images actually referenced by eligible notes or boards. Never upload unrelated images, abandoned imports or local history just because an extension matches. If this boundary cannot be enforced, defer the expansion. Removing the last visible link must not trigger file deletion. Explain separately how to remove previously uploaded copies and what may remain in provider history.

**Limits and recovery.** The [pinned PSC study](https://github.com/INFORMATION89/Personal-Systems-Coordinator/blob/1107ca2fa17bf3e9d57a6f9c6a2564a5dd33ff2c/docs/INTEGRATION_COMMONPLACE.md) suggests images first. [PSC’s configuration](https://github.com/INFORMATION89/Personal-Systems-Coordinator/blob/1107ca2fa17bf3e9d57a6f9c6a2564a5dd33ff2c/spec/CONFIG.md) lists image extensions and provider limits. Local acceptance does not guarantee transfer. Keep the lower applicable limit. Report skipped or interrupted files by name. Distinguish “Notes synced · 1 image pending” from a fully available library. Retry without duplicate insertions. When two devices attach different files called ticket.png offline, preserve both and verify that each note and board still opens its intended picture. If uncertain, show both previews for review.

**Scope check before broader sync.** The [local type list](../core/crates/commonplace-core/src/config.rs) accepts Markdown attachments. The [Windows](../apps/windows/Commonplace.Notes/AppConfig.cs) and [Android](../apps/android/app/src/main/kotlin/org/commonplace/android/AppConfig.kt) extension lists include Markdown and their ignore lists do not explicitly name the attachments folder. Verify with a synthetic attached Markdown file that the intended exclusion holds end to end. This is an open question, with no observed upload.

### Keeping rich content portable

- **Links.** Keep ordinary Markdown destinations. Offer Open, Edit, Copy Link and Remove Link without sacrificing caret placement. Keep ⇧⌘K for Add Link on Mac under D-057. A pasted web address stays a link unless the person explicitly imports content. Avoid automatic network previews.
- **Tables and code.** Follow [GitHub Flavored Markdown](https://github.github.com/gfm/) for supported tables and fenced code. On phones, scroll the wide element independently and keep the active cell visible. Preserve literal code, indentation and language when copying. Offer to attach a source file when a spreadsheet contains features a Markdown table cannot represent.
- **Import and export.** Preserve unfamiliar Markdown and original files. Offer **Markdown Only** with a warning for dependencies and **Include Attachments** with a review of exactly which files leave the library. Copy only intended assets and adjust relative links in the exported copy. Apply the same review to [portable moodboards](LIST_AND_CANVAS.md#one-json-file-per-board). Keep local paths, unrelated notes and history private. Never silently substitute a lower-resolution preview.

**Proposed walkthrough, not run.** Use invented station photos, a PDF, a table and a code sample. Try keyboard and touch insertion, screen reader labels, a nested folder move, Undo, removal from a board and offline reopening after interrupted transfer. Include one unrelated image and one attached Markdown file. Check the remote contents and correct image references after a filename collision. Open an exported copy elsewhere with the original library unavailable. Verify text, alt text, links, attachments and code survive.

### Small destination icons on links

Model: GPT-6.2 Sol · Owner-requested design proposal. In Live Preview, display a small icon before the linked words. Keep the words and destination as ordinary Markdown. Preserve a person’s hyperlink label, such as “Check the train schedule.” For a pasted URL with no custom label, suggest the page title when it is available and let the person edit it. Fall back to the domain when the title is unknown, with the full address still available for inspection and copying.

| Destination | Proposed icon |
|---|---|
| Website | A bundled monochrome symbol for a recognized destination, otherwise a globe. |
| Commonplace note or notebook | The matching note or open-notebook icon |
| Local attachment | Its file type icon. The existing attachment card keeps its own preview. |
| Email address | An envelope |

Keep the icon small enough to sit within a line without changing its height. Follow the current interactions for editing and opening links. Include the destination in the edit control and accessible link information. Show the domain on hover or keyboard focus and in the link actions on touch. Keep the actual destination visible there even when the label is a page title.

Use the [approved offline collection](#link-display-and-offline-icons) across notes and libraries.

## Inline menus and editing follow-up

Model: GPT-6.3 Astra · Pending owner release. Source review of Mac integration `ed3b08e` and the owner’s screenshot. The menu crosses the note-list divider and covers part of Saved. The editor closes slash suggestions on scroll or resize and attempts to reopen them after 150 ms. The selection toolbar skips small positional updates, then hides after a scroll threshold. The screenshot alone cannot identify the triggering event.

- [ ] **E1 · Shared placement and movement.** The formatting bar follows the visible selection and slash suggestions follow the caret. Share visibility, placement, dismissal and motion rules. Keep one active menu. Reposition the existing surface during scrolling, resizing, inspector changes and text reflow. While its anchor is visible keep opacity steady. For a long selection use its visible portion. On scroll hide once when the anchor leaves the unobscured editor. Restore once on return only while the original interaction is active. Preserve keyboard highlight and query. Cancel pending appearances on dismissal, focus change or note switch.
- [ ] **E2 · Edges.** Prefer below the slash caret and above a selection. Flip when needed, inset horizontally within the writing pane and scroll the command list internally when height is limited. Keep the active line readable. Exclude the top toolbar, sidebar, note list and inspector from usable bounds. Avoid repeated flipping near an edge. Reproduce at the first visible line with both side columns open, then test the last line, narrow windows, short trackpad nudges, momentum, Reduce Motion and keyboard navigation.
- [ ] **E3 · Slash intent.** Proposed default. Clicking elsewhere or pressing Escape dismisses suggestions and keeps literal text. Clicking back alone stays quiet. Typing another query character at the end of that same eligible slash line reopens suggestions. Retyping a fresh slash on an empty line also works. Avoid reopening on mere focus, paste, Undo, ordinary paths or code. A click inside a menu runs its command once. Scrolling away and back differs from deliberate dismissal.
- [ ] **E4 · Paste a web address.** In Live Preview a single HTTP(S) URL over selected words opens a small choice anchored to the selection. **Link Selected Text** (Return) keeps the words. **Replace with Link** replaces them with the linked title or short label. Show a preview of each outcome. Escape or clicking away cancels before any edit. Recheck the note and selection before applying. One Undo restores the original selection and text. At an empty caret insert the compact link directly. Avoid nesting links. Preserve ordinary paste for mixed text, code, Markdown Source and unsupported schemes.
- [ ] **E4a · Paste a domain without a scheme.** Pasting `google.com` on its own in Live Preview should create a link to `https://google.com`. Use the same paste flow and label preference as for a full URL, including the paste choices over selected words. Recognize clear public web addresses with optional paths, queries and fragments. Keep filenames, ordinary text, mixed content, code and Markdown Source on the normal paste path. Verify no accidental conversion of examples like `notes.md`, Undo restores the original content in one step and no network requests are made during paste. Model: GPT-6.2 Sol.
- [ ] **E5 · Checkbox.** Proposed interpretation of the fade request. Keep the outline still and fade the inner mark in on completion and out on reopening. Remove the current scale pop. Update checked state immediately. Repeated toggles reverse cleanly. No line shift, replay on scroll or extra animation during load. Respect Reduce Motion. Verify pointer, keyboard, Undo and saved Markdown.
- [ ] **E5a · Keep the clicked checkbox in place.** Owner reports a jump almost to the end of the note. In Batch 2 at f2d1d43, ordinary inline clicks use toggleTasks with the default scrollIntoView request while leaving the caret at its previous position. Suspected cause, pending live confirmation. In a long synthetic note leave the caret near the end, scroll to the top without clicking text, then check and uncheck a box. Repeat with the caret above the viewport and with a repeating task. Keep the clicked line at the same visible height and preserve the selection. Suppress caret following for inline checkbox clicks only. Verify keyboard toggles, Undo and intentional navigation from Tasks still work. Model: GPT-6.

- [ ] **E6 · Selected strikethrough color.** Owner screenshot shows dark selected letters in a pink Heading 2 with a pink line still crossing them. In `writing.css` selection changes the foreground to the writing ink while the strike uses the original text decoration. Make the line follow the visible foreground over just the selected characters. Select the middle of a struck heading, extend across plain and colored text, then clear selection. Verify both unselected ends retain their original color, no doubled stroke, and the original line returns throughout. Check light and dark palettes, active and inactive selection and the Mac editor. Keep the formatting button’s active state independent.

### Link actions and selection priorities

Model: GPT-6.3 Astra · Pending design for E4 and E7–E10 under D-039. Mac integration `47f79b0` already supports Remove Link, including the context menu. Preserve this action. The current paste handler immediately links selected text. Opening currently requires Command-click. The editor provides an address tooltip, and production notes use a globe because only the practice editor supplies a site image.

- [ ] **E7 · One menu at a time.** A right-click on a link targets the clicked link and temporarily replaces the selection bar with the native menu. Lead with Open Link, Copy Link, Edit Link… and Remove Link, then applicable native text actions. Dismissal leaves the bar hidden until a new selection or explicit request. Never move an unrelated selection or open the site on secondary click. Edit Link replaces both surfaces. Use Text and Address fields with a trailing Copy Address icon and accessible label. Put Remove Link at lower left and Cancel and Save at right. Allow wrapping at narrow widths. Keep Open in the context menu. Verify full labels, long addresses, keyboard navigation and the screenshot case with a link inside a bullet.
- [ ] **E8 · Follow and inspect.** In Live Preview a completed primary click on a web link opens the validated destination once in the default browser. Dragging to select, right-clicking and interacting with the editor popover must never navigate. Preserve Command-click and provide an explicit editing route with Shift-Command-K. Hover or keyboard inspection reveals the actual destination, with the host visible first and full address available to inspect and copy. Suppress the tooltip while another surface owns the interaction.
- [ ] **E8a · Link hover preview.** Replace the tiny system tooltip with one readable, compact glass pill near the link on Mac. Use a brief delay to avoid flashing while passing over links. Lead with the real destination host, show a shortened address when needed and keep the full address available through keyboard inspection and link actions. Keep the pill inside the writing pane. Dismiss on pointer exit, scroll, Escape or when another editor menu opens. Preserve the current selection and click behavior. Compare light, dark, Reduce Transparency, narrow layouts and wrapped links. Model: GPT-6.2 Sol.
- [ ] **E9 · Compact labels and site identity.** Preserve custom labels. For a bare paste prefer a trustworthy title already on the clipboard or available locally, then a readable final path segment with the host, then the host alone. Omit query strings from generated labels. Keep the original address for navigation, editing and copying. Offer an explicit Clean Link preview for recognized tracking parameters only after agreement on the rules. Skip signed, ambiguous and access-bearing URLs. Never silently change a destination. Use a local monochrome site icon when available, otherwise a globe. Remote title retrieval requires a separate privacy decision. Test offline and verify paste and hover generate no requests.
- [ ] **E10 · Contextual formatting.** Keep common controls in predictable positions. Change the leading group according to the most specific selection. A link inside a heading, quote or list takes precedence. Mixed selections offer only actions valid throughout. Keep other applicable formatting one step away. Test mouse, keyboard, VoiceOver, narrow width and rapid selection changes with E1–E3.

| Selection | First controls | Secondary controls |
|---|---|---|
| Body text | Body menu, Bold, Italic | Strike, Code, Link |
| Single link | Edit Link, Copy Link, Open | More with Remove Link and text formatting |
| Heading | Heading level, Convert to Body | Inline formatting and Link |
| Quote | Quote options, Convert to Body | Inline formatting and Link |
| List item | List type, Indent, Outdent | Inline formatting and Link |

### Link display and offline icons

**Batch boundary · Model: GPT-6.** Recommend starting with Title for new automatic labels, applying the global display preference prospectively and preserving custom text. Keep the actual destination unchanged. Include local label generation, globe fallback and existing icon rendering in the editor trial. Hold Clean Link and remote titles. Use only bundled icons.

**Curated icons · Model: GPT-6.** Prioritize GitHub project links. Compare github.com, www.github.com and an unknown site on a clean offline install. Use one small mark before the first visible word, a narrow gap and no badge. Start around 0.85 em and compare against the globe at reading size. Keep the mark legible in colored headings and selected text. Match link ink where permitted. For restricted palettes use an allowed monochrome variant or the globe. Do not distort a mark to equalize weight.

[GitHub’s brand guide](https://brand.github.com/foundations/logo) describes project and profile links and limits logo colors. Check the specific inline use before inclusion. [Simple Icons](https://raw.githubusercontent.com/simple-icons/simple-icons/develop/DISCLAIMER.md) is a candidate source with individual brand terms. Next review GitLab, YouTube, Wikipedia, Reddit, Figma and Stack Overflow. Keep a record of source, version, allowed treatment and required notices for each included asset. There is no minimum count.

Model: GPT-6.3 Astra · E9 detail under the [D-039 addendum](DECISIONS.md#d-039-addendum--link-labels-and-offline-site-icons). The following controls and defaults are proposals. Keep the existing E4 paste choice quick.

- [ ] **E11 · Choose a label.** In Add Link and Edit Link, place a compact display menu beside Text. Preview **Title** (iPhone 18), **Site / Title** (Apple / iPhone 18), **Simplified Address** (apple.com/iphone-18) and **Custom** using the actual link. Show which format is the default. Start on Custom for existing words. Picking a format previews the result in Text. Cancel restores the original. A single Save is one edit.
- [ ] **E19 · Global link display.** Owner approved the global choice. Recommend Settings → Writing → Links → Default Display with Title initially selected and a live example for each automatic format. Simplified Address shows the host and readable path, omitting the scheme, query and fragment visually. Keep the full destination available on hover, edit and copy. Apply the preference to newly generated labels, including Replace with Link. Link Selected Text keeps the selection. Test two notes, an individual override, changing the default and relaunch. Recommend leaving saved labels intact because existing Markdown cannot reliably distinguish authored words from generated labels.
- [ ] **E12 · Preserve the person's wording.** Link Selected Text always keeps the selection. Offer E11 for Replace with Link through Edit Link. Recommend saving the chosen visible words as ordinary Markdown link text. Reopen in Source, copy into another editor and undo. Fetching an icon or a title later must never silently relabel existing links.
- [ ] **E13 · Make labels readable offline.** Prefer an available page title, then a readable final path component, then the host. Avoid repeated site names, opaque IDs and noisy parameters. Use the actual hostname when the site name is uncertain. Test a home page, international text, long paths, duplicated site suffix and a link with a fragment. Keep the true destination available on hover and by keyboard.
- [ ] **E14 · Keep destination and label independent.** Check that simplification preserves query parameters, signed URLs and anchors for opening and copying. A separate Clean Link action requires approved removal rules and a before/after preview. Exclude it from ordinary paste.
- [ ] **E15 · Match the destination.** Use one shared registry keyed by normalized HTTP(S) hostname. Accept only exact hosts and listed aliases. Test uppercase, optional www alias, a renamed link, github.com.example.org, github.com@other.example and a github.com string in a query. Unsupported hosts get a globe. Never infer a logo from link text.
- [ ] **E16 · Bundle the marks.** Use reviewed local artwork and existing rendering. Keep fixture icons confined to tests. No web requests, third-party runtime package, persistent cache, new settings, PSC data or editor bridge extension. Check the packaged editor can locate assets on a fresh offline launch during the combined evaluation.
- [ ] **E17 · Inline behavior.** Check raw addresses and custom labels in prose, lists and headings. Show one decorative mark per link, including wrapped links. Preserve line height, selection, caret, Undo, copied text and Markdown Source. Announce the link once. Verify the globe fallback for a missing asset and keep the destination available on hover and keyboard focus.
- [ ] **E18 · Exercise the whole flow.** Paste over a selected phrase in a bulleted item, try both choices, change the display, right-click, edit and undo. Only one editor surface appears. A delayed result after switching notes must never change the new note. Repeat offline with a bundled mark and an unknown host. Include mixed-direction text, narrow windows and VoiceOver.

## How writing should feel

Open a page and start typing. Markdown formatting appears as you write, without making the document look like code. Completed formatting stays visually stable as the caret moves through it. When you need raw Markdown, open it through a secondary document action and return without losing your place. Select text for a small formatting toolbar or use a slash command to insert something. A clean writing surface should be comfortable to read without a separate reading mode.

| Agreed | Meaning |
| --- | --- |
| Writing surface | Continuous visual Markdown; raw Markdown editing via secondary document action. No prominent mode switch. |
| Caret motion | Explore smooth, brief caret movement; respect reduced motion, native selection and immediate input. |
| Formatting | Contextual toolbar, slash commands, keyboard and touch alternatives. |
| Typography | Curated adjustable defaults, more options than Notion, and both content-role fonts and section overrides. |
| Focus | Optional writing environment, not another editor view. |
| Development | Sessions 01–07 consolidated; W1 Batch 1 approved (D-044); later batches remain separate decisions. |

## Typography: the direction we chose

**A + B** is the preferred combination. A applies a font to a kind of content automatically; B lets a particular section look different from the rest of the page. C, arbitrary inline font changes for selected words, is not selected.

| Example | A — content role | B — section override |
| --- | --- | --- |
| Research note | Serif title, sans body, serif quotations, monospaced code. | Make a personal reflection section literary while technical observations stay in the normal body font. |
| Everyday page | Use a readable default combination without touching settings. | Change the appearance of a paragraph or heading-defined section when needed. |

A preset is a starting point, not a restriction. D-040 approves editable reusable presets, application/section/notebook/page inheritance and both text-under-a-heading and individual paragraph overrides. Reset restores inherited settings. Individual heading-level controls and exact nested scope boundaries remain open; captions do not imply new Markdown syntax.

### Stronger default typography

#### Everyday first visual pass

**Archivo selected for the first pass · Owner direction · Model: GPT-6.2 Sol.** Use the [Archivo family](https://www.omnibus-type.com/fonts/archivo/) at normal width across Mac, Windows and Android. Use 800 for the Everyday title, 700 for notebook and sticky titles, and 400 for Everyday body. Preserve explicit font choices and language fallback. Keep platform menus and small controls native. Earlier font comparisons below are research. This selects the design face; app integration and accessibility checks remain pending.

**Shared typeface comparison · Proposed · Model: GPT-6.2 Sol.** Use the Kyoto note, Japan notebook and sticky in the same light and dark composition to compare [Bricolage Grotesque](https://fonts.google.com/specimen/Bricolage+Grotesque), [Plus Jakarta Sans](https://fonts.google.com/specimen/Plus+Jakarta+Sans), and [Space Grotesk](https://fonts.google.com/specimen/Space+Grotesk). Keep paper, spacing and sample text fixed. Start with Bricolage at 800 for the Everyday title and 700 for notebook and sticky titles. Compare a version using the same family at 400 for Everyday body text against the platform body baseline. Keep menus and small controls native. If adopted, share the chosen family across Mac, Windows and Android for these roles. Editorial, Journal and Technical keep distinct faces. Check a long title, punctuation, Japanese and Arabic fallback, and small or enlarged text before approval. No font or dependency is selected by this proposal.

Model: GPT-6.2 Sol · Proposed preview values at 100% text size. Compare against the current Everyday on the same note. Keep D-109’s Regular width, line spacing and paragraph spacing selections and the existing manual overrides.

| Role | Preview target |
|---|---|
| Note title | Archivo ExtraBold, 2× body size, 1.1 line height. Align to the prose edge. Start 32 pt below the usable editor top on a roomy Mac pane and 20 pt when compact. Leave 20 pt from the title box to the first body block. Let long titles wrap without clipping or an added title rule. |
| Body | Archivo Regular, 17 pt at the preview baseline with about 27 pt line height. Follow the existing Regular column and responsive gutters. Use 12 pt between prose paragraphs. A blank title and the first keystroke should preserve the baseline and writing position. |
| Headings | Archivo Bold (700), owner decision 22 December 2026, Model: Claude Opus 5.5. Use about 24, 20 and 18 pt for the first three levels. Leave more room above than below, starting at 24 pt above and 8 pt below the first level. Keep the note title visually dominant and use the existing hierarchy for deeper levels. |
| Quotes, lists and images | Give quotes one slim accent rule and 12 pt inset. Keep the text readable in the page ink. Use regular prose leading inside lists and images aligned to the writing column. Preserve existing large-table and code overflow behavior. |

Use the effective paper and ink in both appearances. Keep ordinary pages plain apart from the [approved grain](#everyday-paper-and-grain), with the Wada accent available for meaningful details such as quotes and links. Use named existing or shared tokens for preview values. Scale type with Text Size and verify explicit overrides and narrow wrapping before adopting them as defaults.

##### Everyday paper and grain

**Owner decision · 22 December 2026 · Model: Claude Opus 5.6.** [D-109 addendum](DECISIONS.md#d-109-addendum--built-in-typography-updates). The owner chose Quiet paper over the poster and ink looks, with a subtle grain at the middle of three strengths. Everyday and notebook pages both carry it, in light and dark. Drawn in the last Everyday row of the [visual identity canvas](https://claude.ai/artifact/Ne1XDubkKug392cqmAwiun).

- **Where it goes.** On the writing page, behind the text. The toolbar, note list and sidebar stay flat, and [stickies](LIST_AND_CANVAS.md#sticky-paper) have no grain.
- **What it is.** Fine, still specks drawn by code. No photograph or generated art.

**Proposed values.** These come from the boards. Tune them in a real window and keep them in one token place per component.

| | Light | Dark |
|---|---|---|
| Paper | `#fbf8f1` | `#1b1a18` |
| Ink | `#1f1d1a` | `#ebe5d8` |
| Secondary text | `#6c6862` | `#a19d96` |
| Links and quote rule | `#064f6e` | `#86bfd6` |
| Grain color | `#544224` | `#fff4de` |
| Strongest speck | 11% | 8% |

The preview grain repeats every 128 pt. Secondary text averages 5.1:1 over it in light and 6.3:1 in dark. The darkest specks in light lower that to 4.4:1 at single points.

**Still open.** Check the grain on a non-Retina display, where it looks coarser, and while scrolling a long note. Removing it under Increase Contrast and in print and export is proposed. Whether it appears under a person’s own paper color, or in Editorial, Journal and Technical, is undecided.

Model: GPT-6.2 Sol · Owner-requested design exploration. [Current presets](../editor/src/appearance.mjs) use the system family for both the Everyday title and body, with a title weight of 700. The title already has a bold weight. Compare a more distinctive face and clearer hierarchy before increasing weight everywhere.

| Surface | First comparison |
|---|---|
| **App interface** | Keep platform fonts. Give the selected section or notebook title and the list heading more presence. Keep note titles semibold and dates, paths and previews quieter but legible. Leave the toolbar and Settings controls at their native weights. |
| **Everyday** | Try a bold IBM Plex Sans title with the current system body. Compare it against the current bold system title on the same page. |
| **Editorial** | Try a stronger Source Serif 4 title with its current serif body. Check long titles before increasing size. |
| **Journal** | Try a semibold IBM Plex Serif title with IBM Plex Sans body. Keep the open paragraph spacing that gives Journal its pace. |
| **Technical** | Try a bolder IBM Plex Sans title over the current monospaced body. Preserve clear code and table typography. |

Compare with families already in the app first. Set the same short note, long two-line title and dense reference note in all four styles. Check contrast and reading comfort in light and dark, narrow phone width and large text. Preview a real title and one body line in the style chooser so differences are visible before selection. Keep D-109’s layout defaults and manual choices in the comparison. The owner approved applying revised built-in typography to existing notes that inherit it. Check one note that follows the preset and one with an explicit override matching the old default. [Decision record](DECISIONS.md#d-109-addendum--built-in-typography-updates).

### Stronger default typography

Model: GPT-6.2 Sol · Owner-requested design exploration. [Current presets](../editor/src/appearance.mjs) use the system family for both the Everyday title and body, with a title weight of 700. The title already has a bold weight. Compare a more distinctive face and clearer hierarchy before increasing weight everywhere.

| Surface | First comparison |
|---|---|
| **App interface** | Keep platform fonts. Give the selected binder or book title and the list heading more presence. Keep note titles semibold and dates, paths and previews quieter but legible. Leave the toolbar and Settings controls at their native weights. |
| **Everyday** | Try a bold IBM Plex Sans title with the current system body. Compare it against the current bold system title on the same page. |
| **Editorial** | Try a stronger Source Serif 4 title with its current serif body. Check long titles before increasing size. |
| **Journal** | Try a semibold IBM Plex Serif title with IBM Plex Sans body. Keep the open paragraph spacing that gives Journal its pace. |
| **Technical** | Try a bolder IBM Plex Sans title over the current monospaced body. Preserve clear code and table typography. |

Compare with families already in the app first. Set the same short note, long two-line title and dense reference note in all four styles. Check contrast and reading comfort in light and dark, narrow phone width and large text. Preview a real title and one body line in the style chooser so differences are visible before selection. Keep D-109’s layout defaults and manual choices in the comparison. The owner approved applying revised built-in typography to existing notes that inherit it. Check one note that follows the preset and one with an explicit override matching the old default. [Decision record](DECISIONS.md#d-109-addendum--built-in-typography-updates).

### Font ideas (not a final library)

| Family direction | Candidates |
| --- | --- |
| Neutral sans | Inter, Source Sans 3 |
| Expressive sans | Archivo, Space Grotesk |
| Reading serif | Literata, Source Serif 4 |
| Editorial serif | Fraunces, Newsreader |
| Matched families | IBM Plex Sans / Serif / Mono |
| Code | JetBrains Mono |

The approved direction includes an offline catalog, installed fonts where the platform permits and optional local import after license/safety review. Consider family, size, weight, line height, paragraph spacing and writing width; optional variable axes only where supported. Pairing previews, reset and inheritance indicators should keep settings approachable. Test English/Spanish glyphs, bold/italic, missing fonts, contrast and system scaling. Keep native UI fonts separate from document styles. No remote font requests or downloads are approved; verify licenses and notices before bundling any font.

## What we learn from other apps

| App | What works | What to study for Commonplace |
| --- | --- | --- |
| Bear | Clean Markdown editing, individual text/heading/code fonts, folding and formatting controls | Everyday comfort and typography roles |
| Notion | Selection toolbar and slash commands | Easy formatting; its three page styles are too restrictive |
| Obsidian | Live Preview, source, CSS and customizable shortcuts | Portable Markdown and cursor/selection behavior; do not copy its primary view switch |
| Typora | Directly edited rendered Markdown and configurable themes | Smooth cursor and table editing without asking users to write CSS |
| Ulysses | Custom editor fonts, themes and separate export styling | Separate writing comfort from export presentation |
| iA Writer | Focus by sentence/paragraph and typewriter scrolling | Optional focus tools |
| Craft | Attractive documents, typography and quick formatting | Presentation without slowing capture |
| Octarine | Local Markdown with visual editing | Compare editing approaches; detailed verification still open |

This is documentation-based research, not a hands-on benchmark. The community feedback is anecdotal; it is not a representative survey.

## Writing design session 01 — approved direction (2026-12-13)

- Continuous visual Markdown: typing Markdown remains natural, completed formatting is presented visually without paragraph-wide marker revelation. Source stays authoritative and unsupported syntax remains preserved.
- Secondary raw Markdown document action; preserve place, selection and undo where feasible. Exact placement and label remain open.
- Smooth animated caret is an owner-preferred refinement inspired by Word. Explore a short, interruptible visual transition for nearby movement; actual insertion position and input must update immediately. Long jumps, scrolling, touch handles, IME composition, screen readers and reduced-motion fallback require investigation. No duration, easing or implementation approach approved.
- Existing W1 prototype is a feasibility reference. Design here first; implement consolidated approved changes later. No architecture replacement or application changes authorized.

## Session 02 — approved text interaction direction (2026-12-13)

- [Typora writing](https://docs.typora.io/guide/writing-markdown), [editing](https://docs.typora.io/guide/editing) and [settings](https://docs.typora.io/guide/settings): typed Markdown becomes formatting, source remains accessible, current-block source visibility can be controlled. Study inline format boundaries without exposing unrelated syntax.
- [Bear Markdown](https://bear.app/faq/how-to-use-markdown-in-bear/): formatting via typed syntax, toolbar and shortcuts with optional hidden style characters. [Lists](https://bear.app/faq/lists-and-todos-in-bear/) illustrate continuation/exit conventions.
- [CodeMirror reference](https://codemirror.net/docs/ref/): decorations, atomic ranges and drawSelection are feasibility candidates, not proof of correct behavior on mobile. Validate hidden markers, deletion, selection, Unicode and IME against actual pinned versions before implementation.
- [W3C animation from interactions](https://www.w3.org/WAI/WCAG22/Understanding/animation-from-interactions): nonessential motion should be disableable. Respect platform motion preferences.
### Approved behaviors (D-038)

| Interaction | Decision |
| --- | --- |
| Markdown input | Transform valid structural prefixes on the completing space; transform inline formatting only when the expression is complete. Preserve literal/escaped/code text and unsupported syntax. |
| Formatting continuation | Typed closing delimiters exit style; edits inside a formatted span retain it; explicitly toggled formatting continues until disabled. |
| Lists and structure | Enter continues a list; Enter on an empty item exits it. Backspace at the start of an empty heading, quote or item removes its formatting. |
| Caret | Smooth nearby movement on typing, arrow keys and backspace; immediate distant repositioning. Logical insertion and input never lag; native touch/IME and reduced-motion fallback take precedence. |

Exact boundary navigation, mixed selections, nested lists, link editing, clipboard behavior, animation parameters and mobile feasibility remain open. Preserve source fidelity and ordinary undo. No implementation authorization.

## Session 03 — approved formatting control direction (2026-12-13)

- [Bear editor](https://bear.app/faq/how-to-use-bears-editor/) and [Markdown](https://bear.app/faq/how-to-use-markdown-in-bear/): on-demand formatting bar on desktop and formatting keyboard on mobile, alongside typed Markdown.
- [Notion writing and editing](https://www.notion.com/help/writing-and-editing-basics) and [shortcuts](https://www.notion.com/help/keyboard-shortcuts): selection menu, searchable slash commands, keyboard navigation and dismissal. Do not adopt its proprietary block model.
- [Craft quick text styling](https://www.craft.do/getting-started/b/4AECB2AC-447F-4E06-BA03-040007D74E8D/Quick-Text-Styling---Markdown-): familiar Markdown typing shortcuts remain independent of visual tools.
- [Android ActionMode](https://developer.android.com/reference/android/view/ActionMode) and [accessibility actions](https://developer.android.com/reference/android/view/accessibility/AccessibilityNodeInfo.AccessibilityAction): retain platform selection, clipboard and assistive behavior.
### Approved behaviors (D-039)

| Area | Decision |
| --- | --- |
| Desktop | Contextual floating toolbar plus manual access without selecting text. |
| Actions | Adapt to content type, retain stable common action positions. |
| Mobile | Both keyboard-adjacent and floating selection arrangements, configurable. Preserve native selection/clipboard/IME. Default and settings placement remain open. |
| Slash commands | At the start of an empty paragraph or through explicit invocation; searchable supported Markdown actions. Escape/dismissal must not lose typed text. Avoid ordinary slashes, paths, URLs and code. |
| Motion | Subtle coordinated transitions, reduced-motion fallback, no delayed input or lost focus. |

Exact icons, overflow, default mobile placement and constrained-screen fallback remain open. No implementation authorization.

## Session 04 — approved typography direction (2026-12-13)

The previously selected A + B direction (semantic-role typography plus section overrides, no arbitrary per-word fonts) remains intact. Explore a layered style system without rewriting Markdown or turning the application into a word processor.

- [Bear typography](https://bear.app/faq/typography-options/): separate text, heading and code fonts from installed families; useful precedent for role-based controls.
- [Ulysses editor customization](https://help.ulysses.app/editor-customization-guide) and [export styles](https://help.ulysses.app/customize-an-export-style): writing comfort and export typography are distinct.
- [Notion page styles](https://www.notion.com/help/customize-and-style-your-content): three page-level typography options and width settings demonstrate simplicity but are too limited for the owner's goals.
- [Craft customization](https://www.craft.do/customize): document-level visual identity without altering content structure.
- [Google Fonts licensing requirements](https://googlefonts.github.io/gf-guide/onboarding.html) and [metadata](https://googlefonts.github.io/gf-guide/metadata.html): an offline curated font catalog is feasible in principle; review actual family files, version, license and notices before bundling. Installed/local imported fonts need platform feasibility, permission and fallback checks.
- [W3C text spacing guidance](https://www.w3.org/WAI/WCAG22/Understanding/text-spacing.html): permit larger text and spacing without content or control loss; do not treat accessibility test values as mandated visual defaults.
### Approved behaviors (D-040)

| Area | Decision |
| --- | --- |
| Presets | Curated, fully editable and reusable. |
| Inheritance | Application, section, notebook, page; reset to inherited values. |
| Local overrides | Both heading-defined sections and individual paragraphs; semantic-role defaults retained. |
| Font sources | Curated offline catalog, installed system fonts where accessible and optional local imports after review. |
| Controls | Quick settings and advanced typography controls. |
| Appearance sync | Synchronize all Commonplace appearance preferences, including defaults and document-specific styles; preserve platform accessibility settings and responsive layout. |

The sync decision approves the product goal, not storage design. Do not infer automatic upload or redistribution of imported/system font files. Missing fonts require fallbacks; persistent anchors, metadata, conflict semantics, catalog, licensing and export remain open. No implementation authorization.

## Session 05 — approved document composition (2026-12-13)

Explore a responsive, scrollable document surface rather than fixed print pages. References: [Notion page customization](https://www.notion.com/help/customize-and-style-your-content) (content width); [Bear typography](https://bear.app/faq/typography-options/) (line width, line/paragraph spacing); [iA Writer settings](https://ia.net/writer/support/basics/settings) (reading comfort); [W3C reflow](https://www.w3.org/WAI/WCAG22/Understanding/reflow.html) and [visual presentation](https://www.w3.org/WAI/WCAG22/Understanding/visual-presentation.html) (accessible wrapping and line-length considerations; the latter is AAA guidance, not a mandated default).

### Approved behaviors (D-041)

| Area | Decision |
| --- | --- |
| Writing column | Centered, adjustable, screen-adaptive continuous surface. |
| Title | Expressive title in document, compact header on scroll; separate title identity from Markdown H1; use safe rename. |
| Density | Compact, comfortable, spacious editable presets; independent of fonts. |
| Margins | Fully automatic responsive margins; no manual margin controls selected. |
| Wide content | Contextual breakout for supported images, tables and code; fit or local scroll on narrow screens. |
| Metadata | Optional; explore collapsing with title. Breadcrumb path, last saved time and possible sync status are owner suggestions; details open. Date/tags/origin remain optional. |

Treat last successful local save and remote synchronization as separate states. Keep save errors and conflicts accessible even when metadata is collapsed. No implementation authorization.

### Quiet — product reference (2026-12-13)

[Quiet website](https://quiet.md/) · [official README and release history](https://github.com/s1dashu/quiet-md/blob/main/README.md). Website unavailable through research browser; official repository reviewed, not hands-on tested. The README reports native Rust/GPUI rendering, in-place Markdown files alongside DocxXML rich documents, visual Markdown shortcuts, slash commands, folder stacks, boards, theme and font selection, version snapshots, focus/typewriter/paragraph focus. Its 0.2.4–0.2.7 notes (Dec 9–11) describe document info row, tabs/split panes, default page width and sync/conflict refinements. Useful precedents for Commonplace's editor, collapsing metadata, sections and future recovery UI. Keep Commonplace's existing native shells, Markdown-first format, PSC boundary and approved organization. Do not equate self-reported benchmarks with measured Commonplace performance; do not copy proprietary Nucleo assets or other third-party resources. Code MIT; inspect third-party notices before any reuse. No architecture changes or feature scope expansion approved.

## Session 06 — approved visual identity and focus (2026-12-13)

- [Wada color combinations archive](https://colorcombinations.org/books/a-dictionary-of-color-combinations/) and [Sanzo Colors](https://sanzocolors.com/) provide digital references for actual numbered combinations. Choose original combinations, retain provenance and derive accessible surface/text/accent roles rather than blindly using every pigment as UI text/background. Digital transcriptions may vary; verify source and license before bundling.
- [iA Writer focus](https://ia.net/writer/how-to/write-with-focus) and [Windows focus settings](https://ia.net/writer/support/editor/focus-mode?platform=windows) show sentence/paragraph emphasis and typewriter scrolling as useful independent writing aids; Quiet also offers focus and typewriter modes.
- [Craft contrast adjustment](https://www-staff.craft.do/blog/craft-update-3-6-0) illustrates keeping personalized document colors legible. Explore independent application chrome and document palettes, light/dark adaptation, inheritance under D-040, optional covers/decoration, and composable focus settings.
### Approved behaviors (D-042)

| Area | Decision |
| --- | --- |
| Palette source | Verified Wada combinations plus custom user palettes. |
| Treatments | Accent-only, tinted, expressive. |
| Scope | Independent app and document palettes, with optional inheritance. |
| Dark appearance | Derived dark palettes, optional manual refinement. |
| Decoration | Optional covers, images and restrained details. |
| Focus | Composable chrome hiding, sentence/paragraph emphasis and typewriter scrolling. |

**Automatic document palettes:** Owner wants visually diverse files by default without manually choosing colors; title-based or another automatic assignment is a design direction. Compare deterministic title mapping (renaming may change color, same titles may share palettes), deterministic stable note-identity mapping (renames preserve identity), and a one-time initial assignment (requires persistence). Proposed default to evaluate: stable automatic selection from verified curated combinations, an explicit user override, optional inherited palette and reset to automatic. Exact seed, assignment behavior for unsaved/legacy/conflict notes, catalog evolution, rename/reassignment behavior and presentation metadata remain open. Avoid remote classification, content scanning, and changes to authoritative Markdown. Do not claim actual palette diversity is guaranteed; collisions are possible. Sync appearance intent consistently under D-040; no new sync schema approved.

Maintain derived accessible text/surface/accent roles and OS accessibility preferences. Covers and images require actual asset rights; no AI artwork. Focus changes presentation without losing caret, selection, edits or accessibility; explicit exit and reduced motion. No new fonts, images, palette files, formats or implementation approved.

## Session 07 — approved platform adaptation and automatic color direction (2026-12-13)

- [Android adaptive design guidance](https://developer.android.com/develop/adaptive-apps/guides/adaptive-dos-and-donts) and [adaptive apps](https://developer.android.com/develop/adaptive-apps/guides/get-started-with-adaptive-apps): use available window size, support resizing, multi-window and external keyboard/mouse rather than assuming all Android use is touch-only.
- [Apple layout](https://developer.apple.com/design/human-interface-guidelines/layout), [iPadOS](https://developer.apple.com/design/human-interface-guidelines/designing-for-ipados) and [virtual keyboards](https://developer.apple.com/design/human-interface-guidelines/virtual-keyboards): adapt to safe areas, system text scaling and multiple input modes; integrate keyboard layout. Future Apple platforms remain later, not a new app assignment.
- [Windows responsive design](https://learn.microsoft.com/en-us/windows/apps/design/layout/responsive-design) and [breakpoints](https://learn.microsoft.com/windows/apps/design/layout/screen-sizes-and-breakpoints-for-responsive-design): respond to available window size and preserve native Fluent shell.
- Proposed composition: single-pane compact writing view, optional library/navigation pane on medium widths, optional sidebar/list/editor arrangement at expanded widths. Controls adapt to available space and input modality; mobile placement preference D-039 stays configurable. Keep stable document appearance and logical editing state during resize, keyboard opening, rotation and pane changes. Do not introduce new tabs, split editors, pen drawing or platform apps as W1 prerequisites. Distinguish synchronized appearance intent from local layout, input and OS accessibility context.
### Approved behaviors (D-043)

| Area | Decision |
| --- | --- |
| Automatic palettes | Stable document identity, regenerate/manual override, with inferred-title-informed automatic selection (owner comment). Reconciliation and algorithm open. |
| Navigation | Adapt panes to available window space. |
| Input | Adapt to available space/input modality, retaining D-039 user preferences. |
| Appearance settings | Native adaptive panels, sheets and popovers. |
| Compact metadata | Prioritize essential information; reveal additional details on demand. |

Candidate palette interpretation: choose a palette locally from an explicit or inferred title and associate the result with stable document identity. Renaming need not change the color; a regeneration action can choose again. This is not an approved algorithm, title inference feature, or persistence contract. Preserve privacy and existing title/rename semantics. Synchronized appearance intent remains distinct from physical layout and OS preferences. Exact breakpoints, settings placement, compact status and palette behavior remain open. No app implementation authorized.

Model: GPT-6.2

## Interactions worth testing

- Test live preview syntax visibility, combined emphasis, heading editing, cursor movement, selection across formatting, IME composition, undo/redo, text reflow, large documents and scroll stability. Compare Bear/Obsidian/Typora behavior on real devices.
- Contextual formatting: text, headings, lists, images and tables have different actions. Keep selection intact; support keyboard and accessible alternatives, touch-safe placement and no keyboard occlusion. Slash commands should initially map to supported Markdown operations, not arbitrary data blocks. Avoid intercepting slash in code, URLs or ordinary text without a suitable trigger/escape.
- Study list continuation/exit, indentation, link paste over selection, plain versus formatted paste, images/drag and drop, table editing, folding, document outline, word count, paragraph reordering, typewriter scrolling, optional proofreading and page styles. These are candidates, not committed scope.
- Ready-to-type new notes, restore cursor/scroll, hide technical frontmatter in Live Preview without losing source access, preserve unsaved typing on incoming sync. Never silently change bytes just by opening or styling a note; preserve unknown metadata and existing encoding/line endings according to the core contract.
- Focus mode: compare hiding surrounding chrome versus highlighting active paragraph/sentence; maintain accessible contrast, clear exit and keyboard focus. No separate reading mode.
- Test keyboard and touch, large fonts, screen readers, contrast themes and reduced motion. Avoid using formatting alone to convey semantic information.

## Remaining typography and layout questions

- What exact role controls, preset families and font files offer useful variety without clutter? How do Wada palettes and page identity interact with type?
- How are section and paragraph overrides anchored across edits, renames and sync conflicts? How do nested scopes resolve?
- How should unavailable fonts, screen size, OS text scaling and export behave? Which font assets, if any, can be transferred legally? D-040 already decides that Commonplace appearance preferences sync.

## Technical notes for implementation review

### Keep the Markdown portable

[CommonMark reference](https://commonmark.org/help/) explains that font family, color and size are not standard Markdown semantics. Preserve plain Markdown as authoritative content. Do not inject HTML font spans or proprietary markup by default.

Compare:
- Device-local role/preset configuration: useful as an offline cache or fallback, not the final appearance product goal under D-040.
- Page-level style reference in existing approved metadata or a separate app-owned presentation record: candidate only; unknown fields must remain intact; design the approved appearance sync safely before changing any metadata.
- Section-level styles in separate presentation metadata: investigate durable identity or anchoring under rename, inserted/deleted text, external edits, concurrent edits, conflict copies, duplicate IDs and restore. Absolute character offsets alone are unsafe as persistent identifiers. If a style cannot be mapped unambiguously, fall back to inherited style rather than applying it to unrelated text.

Do not change CORE_API, frontmatter schema, D-010 file mapping or the AL-4 approved sync scope during this research. Presentation metadata design and synchronization need a separate decision; no new format is authorized. Fonts themselves should not be silently uploaded. Export appearance is a separate question. An ordinary Markdown reader must always display the complete text even without Commonplace styles.

D-003 already permits CodeMirror 6 in the editor boundary on desktop; [CodeMirror decoration example](https://codemirror.net/examples/decoration/) describes visual decorations separate from document text, a candidate for prototypes, not a proven full implementation. Preserve the native shell, no network in editor, strict content security, vault-bounded assets and accessibility. Validate Windows and Android interaction feasibility before committing to a shared editor approach.

## Sources

- [Bear editor](https://bear.app/faq/how-to-use-bears-editor/), [Markdown controls](https://bear.app/faq/how-to-use-markdown-in-bear/), [typography](https://bear.app/faq/typography-options/)
- [Notion writing and editing](https://www.notion.com/help/writing-and-editing-basics), [page customization](https://www.notion.com/help/customize-and-style-your-content)
- [Obsidian editing modes](https://obsidian.md/help/edit-and-read), [settings](https://obsidian.md/help/settings), [CSS snippets](https://obsidian.md/help/Extending%2BObsidian/CSS%2Bsnippets)
- [Typora settings](https://docs.typora.io/guide/settings), [themes](https://docs.typora.io/guide/themes), [custom CSS](https://docs.typora.io/guide/custom-css)
- [Ulysses editor customization](https://help.ulysses.app/en_US/dive-into-editing/editor-customization-guide), [font options](https://help.ulysses.app/en_US/editor/how-do-i-change-fonts)
- [iA Writer settings](https://ia.net/writer/support/basics/settings)
- [Craft writing](https://www.craft.do/write), [customization](https://www.craft.do/customize)
- Octarine is retained as a comparison candidate from the initial research; detailed feature verification is still open.
- [Notion community discussion about the three-font limit](https://www.reddit.com/r/Notion/comments/1pl78ci/why_cant_we_change_the_textfont/) (anecdotal, not representative).

Original research dated 8 December 2026; layout and wording consolidated 9 December 2026. Model: GPT-6.2.
