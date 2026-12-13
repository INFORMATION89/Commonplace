# Writing in Commonplace

**Design status:** D-031 revised by D-037 on 13 December 2026. Sessions 01–03 approve continuous visual Markdown, secondary source editing, contextual text interactions, smooth nearby caret motion and adaptive formatting controls (D-037–D-039). Detailed design is open; no implementation authorization for the revision.

## How writing should feel

Open a page and start typing. Markdown formatting appears as you write, without making the document look like code. Completed formatting stays visually stable as the caret moves through it. When you need raw Markdown, open it through a secondary document action and return without losing your place. Select text for a small formatting toolbar or use a slash command to insert something. A clean writing surface should be comfortable to read without a separate reading mode.

| Agreed | Meaning |
| --- | --- |
| Writing surface | Continuous visual Markdown; raw Markdown editing via secondary document action. No prominent mode switch. |
| Caret motion | Explore smooth, brief caret movement; respect reduced motion, native selection and immediate input. |
| Formatting | Contextual toolbar, slash commands, keyboard and touch alternatives. |
| Typography | Curated adjustable defaults, more options than Notion, and both content-role fonts and section overrides. |
| Focus | Optional writing environment, not another editor view. |
| Development | Keep researching before approving the writing milestones; W-1–W-4 is not approved. |

## Typography: the direction we chose

**A + B** is the preferred combination. A applies a font to a kind of content automatically; B lets a particular section look different from the rest of the page. C, arbitrary inline font changes for selected words, is not selected.

| Example | A — content role | B — section override |
| --- | --- | --- |
| Research note | Serif title, sans body, serif quotations, monospaced code. | Make a personal reflection section literary while technical observations stay in the normal body font. |
| Everyday page | Use a readable default combination without touching settings. | Change the appearance of a paragraph or heading-defined section when needed. |

A preset is a starting point, not a restriction. Explore reusable combinations, individual title/heading/body/quote/caption/code settings, and inheritance from application, binder, notebook and page. A section should be able to reset to its inherited style. Whether individual heading levels or entire sections or paragraphs have overrides remains open; captions do not imply new Markdown syntax.

### Font ideas (not a final library)

| Family direction | Candidates |
| --- | --- |
| Neutral sans | Inter, Source Sans 3 |
| Expressive sans | Archivo, Space Grotesk |
| Reading serif | Literata, Source Serif 4 |
| Editorial serif | Fraunces, Newsreader |
| Matched families | IBM Plex Sans / Serif / Mono |
| Code | JetBrains Mono |

Explore an offline catalog, installed fonts where the platform permits and optional local import after license/safety review. Consider family, size, weight, line height, paragraph spacing and writing width; optional variable axes only where supported. Pairing previews, reset and inheritance indicators should keep settings approachable. Test English/Spanish glyphs, bold/italic, missing fonts, contrast and system scaling. Keep native UI fonts separate from document styles. No remote font requests or downloads are approved; verify licenses and notices before bundling any font.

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

## Session 04 — typography research (proposals only)

The previously selected A + B direction (semantic-role typography plus section overrides, no arbitrary per-word fonts) remains intact. Explore a layered style system without rewriting Markdown or turning the application into a word processor.

- [Bear typography](https://bear.app/faq/typography-options/): separate text, heading and code fonts from installed families; useful precedent for role-based controls.
- [Ulysses editor customization](https://help.ulysses.app/editor-customization-guide) and [export styles](https://help.ulysses.app/customize-an-export-style): writing comfort and export typography are distinct.
- [Notion page styles](https://www.notion.com/help/customize-and-style-your-content): three page-level typography options and width settings demonstrate simplicity but are too limited for the owner's goals.
- [Craft customization](https://www.craft.do/customize): document-level visual identity without altering content structure.
- [Google Fonts licensing requirements](https://googlefonts.github.io/gf-guide/onboarding.html) and [metadata](https://googlefonts.github.io/gf-guide/metadata.html): an offline curated font catalog is feasible in principle; review actual family files, version, license and notices before bundling. Installed/local imported fonts need platform feasibility, permission and fallback checks.
- [W3C text spacing guidance](https://www.w3.org/WAI/WCAG22/Understanding/text-spacing.html): permit larger text and spacing without content or control loss; do not treat accessibility test values as mandated visual defaults.
- Proposed hierarchy: application typography defaults → optional binder/notebook defaults → page preset/role overrides → explicit heading-section or paragraph override. Reset restores inherited styles. Presentation remains independent of semantic Markdown; no persistent anchors, sidecar schema, synchronization format or font catalog approved.
- Decisions to explore: curated editable presets versus manual-only setup; scope of overrides; quick controls versus advanced role editor; bundled/installed/imported font sources; device-local defaults versus portable page style intent. Keep export as a separate design decision. No implementation authorization.

Model: GPT-6.2

## Interactions worth testing

- Test live preview syntax visibility, combined emphasis, heading editing, cursor movement, selection across formatting, IME composition, undo/redo, text reflow, large documents and scroll stability. Compare Bear/Obsidian/Typora behavior on real devices.
- Contextual formatting: text, headings, lists, images and tables have different actions. Keep selection intact; support keyboard and accessible alternatives, touch-safe placement and no keyboard occlusion. Slash commands should initially map to supported Markdown operations, not arbitrary data blocks. Avoid intercepting slash in code, URLs or ordinary text without a suitable trigger/escape.
- Study list continuation/exit, indentation, link paste over selection, plain versus formatted paste, images/drag and drop, table editing, folding, document outline, word count, paragraph reordering, typewriter scrolling, optional proofreading and page styles. These are candidates, not committed scope.
- Ready-to-type new notes, restore cursor/scroll, hide technical frontmatter in Live Preview without losing source access, preserve unsaved typing on incoming sync. Never silently change bytes just by opening or styling a note; preserve unknown metadata and existing encoding/line endings according to the core contract.
- Focus mode: compare hiding surrounding chrome versus highlighting active paragraph/sentence; maintain accessible contrast, clear exit and keyboard focus. No separate reading mode.
- Test keyboard and touch, large fonts, screen readers, contrast themes and reduced motion. Avoid using formatting alone to convey semantic information.

## Questions for the next design session

- How much should typography follow global, binder/notebook and page settings? Where do quick controls end and advanced settings begin?
- Should section overrides cover a heading-defined section, individual paragraphs, or both? How do they inherit content-role styles?
- What preset and font choices offer useful variety without clutter? How do Wada palettes and page identity interact with type?
- Does appearance travel with a note, or stay on a device? What should happen when a font is unavailable or the screen size changes? What is exported?

## Technical notes for implementation review

### Keep the Markdown portable

[CommonMark reference](https://commonmark.org/help/) explains that font family, color and size are not standard Markdown semantics. Preserve plain Markdown as authoritative content. Do not inject HTML font spans or proprietary markup by default.

Compare:
- Device-local role/preset configuration: portable content, no document metadata, no cross-device visual guarantee.
- Page-level style reference in existing approved metadata or a separate app-owned presentation record: candidate only; unknown fields must remain intact; decide whether appearance should sync.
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
