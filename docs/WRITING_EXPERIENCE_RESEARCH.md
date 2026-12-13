# Writing in Commonplace

**Design status:** Initial writing design sessions 01–07 consolidated, 13 December 2026 (D-037–D-043, refining D-031). Owner-approved design direction; W1 Batch 1 explicitly authorized by D-044. Later batches require separate approval. The earlier two-primary-mode W1 proposal is superseded where inconsistent. The existing Mac/Android prototype remains feasibility evidence, not final UX.

## Consolidated writing design

This is the current design brief. The session records below preserve decisions and research provenance. Where older research conflicts, D-037–D-043 and this summary take precedence. Details remain refinable through owner review.

| Area | Approved direction | Decision |
| --- | --- | --- |
| Editing | One continuous visual Markdown writing surface. Completed formatting stays stable during caret movement. Raw source editing is a secondary action, no separate reading mode. | D-037 |
| Typing | Contextual structural/inline transformation, formatting continuation and smart Enter/Backspace. Preserve literal Markdown, source fidelity and undo. | D-038 |
| Motion | Smooth nearby caret movement, immediate distant repositioning, subtle coordinated controls, reduced-motion fallback. Actual input never waits for animation. | D-038–D-039 |
| Formatting controls | Desktop contextual toolbar plus manual access; adaptive actions with stable common positions; mobile floating or keyboard-adjacent placement configurable. Slash commands at empty paragraph start or explicit invocation. | D-039 |
| Typography | Editable reusable presets, semantic-role typography, application/binder/notebook/page inheritance, section and paragraph overrides. Curated offline fonts, system fonts and optional local imports. Quick plus advanced controls. | D-040 |
| Layout | Adaptive centered column, automatic margins, editable density presets, collapsing title, contextual wide content. Optional metadata; explore collapsing breadcrumbs and save/sync information. | D-041 |
| Visual identity | Curated Wada plus custom palettes, accent/tinted/expressive treatments, independent app/document palettes with optional inheritance; derived dark appearance with manual refinement; optional decoration. | D-042 |
| Automatic palettes | Diverse default note appearances; stable document identity with regenerate/manual override, informed by inferred title. Exact mechanism remains open. | D-043 |
| Focus | Independently configurable chrome hiding, sentence/paragraph emphasis and typewriter scrolling. | D-042 |
| Platform adaptation | Responsive panes, input-aware controls with user preferences, native adaptive appearance panels, prioritized compact metadata. | D-043 |
| Sync | Synchronize all Commonplace appearance preferences, including local appearance overrides, when a supported opt-in appearance-sync contract exists. Adapt geometry locally, respect OS accessibility, handle missing fonts; font binaries not automatically included. | D-040/D-043 |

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

A preset is a starting point, not a restriction. D-040 approves editable reusable presets, application/binder/notebook/page inheritance and both heading-defined section and individual paragraph overrides. Reset restores inherited settings. Individual heading-level controls and exact nested scope boundaries remain open; captions do not imply new Markdown syntax.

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
| Inheritance | Application, binder, notebook, page; reset to inherited values. |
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

[Quiet website](https://quiet.md/) · [official README and release history](https://github.com/s1dashu/quiet-md/blob/main/README.md). Website unavailable through research browser; official repository reviewed, not hands-on tested. The README reports native Rust/GPUI rendering, in-place Markdown files alongside DocxXML rich documents, visual Markdown shortcuts, slash commands, folder stacks, boards, theme and font selection, version snapshots, focus/typewriter/paragraph focus. Its 0.2.4–0.2.7 notes (Dec 9–11) describe document info row, tabs/split panes, default page width and sync/conflict refinements. Useful precedents for Commonplace's editor, collapsing metadata, binders and future recovery UI. Keep Commonplace's existing native shells, Markdown-first format, PSC boundary and approved organization. Do not equate self-reported benchmarks with measured Commonplace performance; do not copy proprietary Nucleo assets or other third-party resources. Code MIT; inspect third-party notices before any reuse. No architecture changes or feature scope expansion approved.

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
