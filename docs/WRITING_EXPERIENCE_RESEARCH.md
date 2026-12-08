# Writing experience research

**Status:** Owner-approved initial direction, 2026-12-08; further design research open. Documentation only. No implementation, milestone sequencing, dependency, file-format, sync-scope or release authorization.

Related: [desktop design research](DESKTOP_DESIGN_RESEARCH.md), [decisions](DECISIONS.md), [active alpha plan](DEVELOPMENT_PLAN.md). D-003 and D-014 remain in effect. The AL-1–AL-5 sync alpha is unchanged.

## Owner-approved direction

- Default to live Markdown editing with minimal visible syntax.
- Exactly two editor views: **Live Preview** (editable, comfortable to read) and **Markdown source** (editable raw text). No separate reading mode. Preserve document, selection/cursor and scroll position when switching where feasible; never rewrite the file merely by switching.
- Contextual formatting toolbar and slash commands. Keyboard shortcuts remain important; controls must also work with touch and accessibility tools.
- Curated typography defaults with adjustable typography. The owner explicitly finds Notion's three choices limiting and wants to explore more font choices and different fonts in sections of the same page. The breadth of the font catalog, customization hierarchy and representation of section styles are still open.
- Optional focus/writing mode; this is an environment toggle, not a third editor view.
- Continue research before defining writing development milestones. The earlier W-1–W-4 sequence is not approved.

## Competitive research

This is desk research, not a hands-on benchmark. Product features are references rather than requirements.

| Reference | Useful precedent | Application to investigate |
| --- | --- | --- |
| Bear | Markdown editor, hide/show syntax, formatting bar and keyboard, separate installed fonts for text/headings/code, folding, line height and width | Comfortable daily writing; role-based typography; discoverable mobile controls |
| Notion | Selection formatting, slash commands and page-wide typography limited to three choices | Discoverable formatting without adopting a proprietary block data model; expand font options |
| Obsidian | Live Preview, source and reading modes; editor fonts and CSS snippets | Source-backed formatting and low-friction view switching; keep only the two owner-approved views |
| Typora | Direct visual Markdown editing; body/code font settings and element-specific themes | Study continuity of cursor, table interactions and typography without requiring CSS knowledge |
| Ulysses | Custom writing font and editor themes; separate export styling | Separate editor comfort from presentation/export choices |
| iA Writer | Purpose-designed typography, sentence/paragraph/typewriter focus | Optional focus mode without losing content or navigation |
| Craft | Document presentation, typography, layout and fast formatting | Editorial polish and optional document identity without making capture slower |
| Octarine | Local Markdown with visual editing | Compare direct visual editing and a portable source of truth |

References:
- [Bear editor](https://bear.app/faq/how-to-use-bears-editor/), [Markdown controls](https://bear.app/faq/how-to-use-markdown-in-bear/), [typography](https://bear.app/faq/typography-options/)
- [Notion writing and editing](https://www.notion.com/help/writing-and-editing-basics), [page customization](https://www.notion.com/help/customize-and-style-your-content)
- [Obsidian editing modes](https://obsidian.md/help/edit-and-read), [settings](https://obsidian.md/help/settings), [CSS snippets](https://obsidian.md/help/Extending%2BObsidian/CSS%2Bsnippets)
- [Typora settings](https://docs.typora.io/guide/settings), [themes](https://docs.typora.io/guide/themes), [custom CSS](https://docs.typora.io/guide/custom-css)
- [Ulysses editor customization](https://help.ulysses.app/en_US/dive-into-editing/editor-customization-guide), [font options](https://help.ulysses.app/en_US/editor/how-do-i-change-fonts)
- [iA Writer settings](https://ia.net/writer/support/basics/settings)
- [Craft writing](https://www.craft.do/write), [customization](https://www.craft.do/customize)
- Octarine is retained as a comparison candidate from the initial research; detailed feature verification is still open.
- [Notion community discussion about the three-font limit](https://www.reddit.com/r/Notion/comments/1pl78ci/why_cant_we_change_the_textfont/) (anecdotal, not representative).

## Typography exploration — owner-preferred A + B, details open

On 2026-12-08 the owner confirmed a preference for combining **A — typography by content role** (automatic font choices for semantic elements such as headings, body, quotations and code) and **B — typography by section** (intentional overrides for a section or paragraph). Both are preferred product directions for continued design, not implementation authorization. C — arbitrary inline text-selection font changes — is not selected for the current direction. The exact section scope, inheritance, font picker, persistence and synchronization behavior remain open.

Explore a layered style model rather than a fixed three-font menu or a full word processor. Role-based defaults should continue to apply unless a section has an explicit override; investigate how a section can inherit or reset its style.

1. Curated ready-to-use combinations, e.g. editorial serif headings with a neutral sans body, a book-like serif body, modernist sans with contrast in weight, a technical monospaced style. Presets are starting points, not restrictions.
2. Independent semantic roles: title, headings, body, quotations, captions and code. Explore whether H1–H6 need individual overrides or a common heading family with a coherent size/weight scale. Roles such as captions must not imply new Markdown syntax.
3. Page-level appearance overrides, optionally inherited from notebook/binder defaults. A reset should restore the parent style. This is a proposed presentation hierarchy, not a file hierarchy decision.
4. Explore named section/paragraph styles, e.g. a serif excerpt inside a sans-serif page or a distinct display heading. A section under a heading is one possible scope, not yet a selected anchoring model. Per-word font assignment is a separate, higher-complexity option, not approved.
5. Consider a curated offline catalog plus installed fonts where platform access permits; investigate optional local import only after license and safety review. Candidate families to evaluate: Inter, Source Sans 3, Source Serif 4, Literata, IBM Plex Sans/Serif/Mono, Fraunces, Newsreader, Archivo, Space Grotesk, JetBrains Mono. No final font list, files, downloads or licenses approved. Review actual license of each selected face and preserve notices. No remote font requests in the editor. Provide predictable fallback for unavailable families, missing glyphs and unsupported weights; test English/Spanish, accented characters, bold/italic, system text scaling and contrast. Keep native UI typography separate from document styling.
6. Controls to study: font family, size, weight, line height, paragraph spacing, reading width; optional variable font axes only where supported. Pairing previews, reset and inheritance indicators should make the controls approachable. Avoid arbitrary UI values outside the design system.

### Markdown and sync constraints

[CommonMark reference](https://commonmark.org/help/) explains that font family, color and size are not standard Markdown semantics. Preserve plain Markdown as authoritative content. Do not inject HTML font spans or proprietary markup by default.

Compare:
- Device-local role/preset configuration: portable content, no document metadata, no cross-device visual guarantee.
- Page-level style reference in existing approved metadata or a separate app-owned presentation record: candidate only; unknown fields must remain intact; decide whether appearance should sync.
- Section-level styles in separate presentation metadata: investigate durable identity or anchoring under rename, inserted/deleted text, external edits, concurrent edits, conflict copies, duplicate IDs and restore. Absolute character offsets alone are unsafe as persistent identifiers. If a style cannot be mapped unambiguously, fall back to inherited style rather than applying it to unrelated text.

Do not change CORE_API, frontmatter schema, D-010 file mapping or the AL-4 approved sync scope during this research. Presentation metadata design and synchronization need a separate decision; no new format is authorized. Fonts themselves should not be silently uploaded. Export appearance is a separate question. An ordinary Markdown reader must always display the complete text even without Commonplace styles.

D-003 already permits CodeMirror 6 in the editor boundary on desktop; [CodeMirror decoration example](https://codemirror.net/examples/decoration/) describes visual decorations separate from document text, a candidate for prototypes, not a proven full implementation. Preserve the native shell, no network in editor, strict content security, vault-bounded assets and accessibility. Validate Windows and Android interaction feasibility before committing to a shared editor approach.

## Interaction research backlog

- Test live preview syntax visibility, combined emphasis, heading editing, cursor movement, selection across formatting, IME composition, undo/redo, text reflow, large documents and scroll stability. Compare Bear/Obsidian/Typora behavior on real devices.
- Contextual formatting: text, headings, lists, images and tables have different actions. Keep selection intact; support keyboard and accessible alternatives, touch-safe placement and no keyboard occlusion. Slash commands should initially map to supported Markdown operations, not arbitrary data blocks. Avoid intercepting slash in code, URLs or ordinary text without a suitable trigger/escape.
- Study list continuation/exit, indentation, link paste over selection, plain versus formatted paste, images/drag and drop, table editing, folding, document outline, word count, paragraph reordering, typewriter scrolling, optional proofreading and page styles. These are candidates, not committed scope.
- Ready-to-type new notes, restore cursor/scroll, hide technical frontmatter in Live Preview without losing source access, preserve unsaved typing on incoming sync. Never silently change bytes just by opening or styling a note; preserve unknown metadata and existing encoding/line endings according to the core contract.
- Focus mode: compare hiding surrounding chrome versus highlighting active paragraph/sentence; maintain accessible contrast, clear exit and keyboard focus. No separate reading mode.
- Test keyboard and touch, large fonts, screen readers, contrast themes and reduced motion. Avoid using formatting alone to convey semantic information.

## Next design questions

- Should appearance defaults apply globally, per binder/notebook, per page, or a combination? Which controls are quick and which belong in advanced settings?
- With A + B selected, should section overrides apply to a heading-defined section, individual paragraphs, or both? How should they interact with semantic role defaults?
- Which presets and font sources provide a sufficiently broad choice without a cluttered interface?
- Should document-specific appearance travel with the document, or remain device-local? How should different screen sizes and missing fonts behave?
- How should typography interact with the future Wada palette, page identity, accessibility and export?

Continue design research and owner review before assigning implementation milestones. No code changes authorized.
