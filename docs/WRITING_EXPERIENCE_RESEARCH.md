# Writing in Commonplace

**Design status:** direction agreed 8 December 2026 ([D-031](DECISIONS.md)). Research and detailed design are still open. No implementation milestones, font list, data format or sync changes are approved.

## How writing should feel

Open a page and start typing. Markdown formatting appears as you write, without making the document look like code. When you need the underlying text, switch to Markdown source; switch back without losing your place. Select text for a small formatting toolbar or use a slash command to insert something. A clean writing surface should be comfortable to read without a separate reading mode.

| Agreed | Meaning |
| --- | --- |
| Two views | **Live Preview** (default, minimal visible syntax) and **Markdown source**, both editable. |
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
| Obsidian | Live Preview, source, CSS and customizable shortcuts | Portable Markdown and cursor/selection behavior; keep only our two views |
| Typora | Directly edited rendered Markdown and configurable themes | Smooth cursor and table editing without asking users to write CSS |
| Ulysses | Custom editor fonts, themes and separate export styling | Separate writing comfort from export presentation |
| iA Writer | Focus by sentence/paragraph and typewriter scrolling | Optional focus tools |
| Craft | Attractive documents, typography and quick formatting | Presentation without slowing capture |
| Octarine | Local Markdown with visual editing | Compare editing approaches; detailed verification still open |

This is documentation-based research, not a hands-on benchmark. The community feedback is anecdotal; it is not a representative survey.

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
