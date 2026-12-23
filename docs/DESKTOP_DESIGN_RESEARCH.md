# The Commonplace desktop experience

**Design status:** Home, List and hybrid container direction agreed 7 December 2026 ([D-032](DECISIONS.md)). The precise layouts, technical implementation and storage mapping still need review. This is the design direction, not authorization to build it during the private alpha.

## A personal desk, with a library behind it

**Corrected 23 December 2026 · Model: Claude Opus 5.6.** This section is the earlier study, with the old names binder and notebook. The owner has since said that [the desk is the main view](DECISIONS.md#d-032-addendum--the-desk-is-the-main-view) and is always populated, and that a loose note dropped on a section is filed there. Where the text below says otherwise, those decisions win. The bookshelf is under review: the [newer desk proposal](LIST_AND_CANVAS.md#how-the-desk-looks-on-the-mac--proposal) moves away from it and is not final.

Use [List and Canvas](LIST_AND_CANVAS.md#home-across-devices) for shared behavior, placement identity and sync questions. This study covers desktop presentation, input and filing alternatives. Model: GPT-6.

Imagine opening Commonplace and seeing two binders — Architecture and Personal — a small “This week” group, a task sticky, a reminder and a saved reference. Capture a thought immediately, arrange it where you want, or find an older note through the library.

**Visual direction to compare.** Use the [existing paper and sticky references](DESIGN_DIRECTION.md#home-and-canvas). Try upright covers with a named spine for binders, a distinct face for notebooks, short excerpts for notes and paper tints for stickies. Give a group a label and quiet boundary. Compare overlap with a clear reading order. Keep names recognizable without color. See [Freeform scenes](https://support.apple.com/guide/freeform/navigate-and-present-scenes-frfm7cc55b64/mac) for jumping between areas and [Milanote shortcuts](https://help.milanote.com/en/articles/2110465-create-a-shortcut-to-a-board) for reaching a notebook from Home without changing its filing.

| Where you are | What you see and do |
| --- | --- |
| **Home** | Freer canvas with pan/zoom, loose notes and stickies, manual groups and binders. Capture without choosing a folder. |
| **Binder** | A structured bookshelf of notebooks. Stickies, tasks and reminders can also appear here; this is not another unrestricted Home canvas. |
| **Notebook** | A contained canvas with pages as anchors, plus stickies, tasks and reminders. |
| **Page** | Write in live Markdown. A sticky may sit beside or on top of the page; it must not rewrite the underlying note. |

Example: Home → Architecture binder → Material studies notebook → Concrete construction page. A breadcrumb and a direct route Home should make deep navigation predictable. Manual groups are for arranging things visually, not changing a note's location or tags. Moving a card is different from filing a note. The same note must be accessible through the canvas and the list.

Stickies can appear throughout the hierarchy. Prefer a consistent, readable footprint and open the note for its full content; **manual sticky sizing is not a default feature**. Tag-based stacks and direct-to-Home notebook shortcuts remain undecided. D-011 already supports checkbox tasks and timed reminders in ordinary notes; location reminders are later. Showing these in a binder or notebook must not silently change their storage or completion semantics. Tags never grant external AI access. [Bear search reference](https://bear.app/faq/how-to-search-notes-in-bear/)

## List mode — owner-confirmed design direction

Use a full library list when you want to find something rather than arrange it spatially. The list is another view of the same library, not a second copy of notes.

| Default | Agreed direction |
| --- | --- |
| Layout | Full list, optional split editor; retain the list while editing in split mode. |
| Grouping | Last edited: Today, Yesterday, earlier dates. |
| Rows | Title, short preview and path. |
| Navigation | Collapsible sidebar. |
| Scope | Global and binder/notebook-scoped lists, with **Show on canvas**. |

Show on canvas focuses an existing card or collection; if a page is inside a notebook, offer that notebook instead of adding a new card. Restore list scope, filters and selection where practical. Filtering, grouping and view switching must not move notes or create cards.

Other approaches considered were a list limited to Home objects (too narrow for the library) and a separate library with no contextual connection (weaker continuity). Exact controls, focus transitions and return behavior remain open. Explore independent sort, tag/binder/notebook/device grouping and keyboard scopes. Saved views, multiple-tag semantics and optional small locally cached decorative thumbnails are later questions.

## Switching views and organizing stickies

Use a visible view picker and quick configurable shortcuts so a binder or notebook can have a preferred presentation without changing its content. Home stays canvas-first. Candidate views are Binder bookshelf/list and Notebook canvas/list. The specific shortcuts, defaults and persistence are open; number keys 1/2/3 were an example, not an approved binding. Never intercept ordinary digits while typing; keep shortcuts discoverable, check keyboard conflicts on Windows/Android and preserve focus and navigation when switching.

Questions for the next design sessions:

- Where do binder-level stickies sit alongside bookshelves — a dedicated area, strip or alternative view?
- Should a notebook show all page cards, selected pages or a mixture with stickies? How bounded is scrolling/zoom?
- On a page, should a sticky be a movable overlay, an annotation anchored to content or a linked note alongside it?
- Are view defaults global, per container or inherited? How can users move, pin/reference or duplicate stickies without creating ambiguous task completion?
- What is a sticky's underlying note identity? Layout and membership must remain separate; cross-context references and move semantics require design review.

## Appearance and export

Canvas and moodboard visual export is a confirmed future requirement. Explore PNG/image and PDF, whole-board or selected region/group export, resolution, backgrounds and labels. Keep original Markdown unchanged, export locally without app chrome by default, and avoid silent clipping on large boards. Portable editable canvas formats are a separate question.

- **Personalization.** Explore notebook covers and labels, a small set of page palettes and optional overrides. Use Sanzo Wada color combinations as inspiration for paired accents or covers. Let system contrast and readable text lead where palettes touch active controls. [Craft customization](https://www.craft.do/customize) · [Seigensha’s Wada catalogue](https://en.seigensha.com/catalog/seigensha_en_catlog.pdf#page=33)
- **Tactile interactions.** Explore the feel of picking up a sticky, moving it into a group and opening a binder. Motion-UI is evolving into a shared aesthetic and design-language reference across apps, with native platform components and motion APIs as the implementation direction. Motion-UI carries no runtime dependency requirement.
- **Exploratory decoration.** Pasting stickers remains an open experiment. Duotone and halftone treatments are much later ideas for decorative assets. Preserve an uncluttered writing surface and predictable capture while evaluating personalization.

## Technical choices that remain open

### D-010 and file mapping

D-010 defines top-level folders as **Books**, folders within them as **Sections** with nesting allowed, Markdown notes as **Pages**, and Markdown notes at the vault root as **Loose notes**. It also places moodboards later as a canvas page type. A spatial Home is now the owner-confirmed desktop design direction; the file mapping and implementation remain open. Its relationship to those later moodboards needs a product decision. [D-010](DECISIONS.md#d-010--organization-books--sections--pages-plus-loose-notes-2026-11-28-accepted)

| Option | Example on disk | Trade-off |
| --- | --- | --- |
| Present the existing hierarchy with friendlier labels | `Architecture/Material studies/Concrete construction.md`, with Architecture shown as Binder and Material studies shown as Notebook | Lowest migration risk and retains one-to-one portability. Requires an owner decision about UI labels and how to show deeper sections or pages directly under an existing Book. |
| Give binder and notebook distinct responsibilities while keeping both as directories | Same example path, with explicit rules for each level | Makes the levels predictable for new users. Changes how some existing folder trees are interpreted and may require a compatibility policy even if the example path stays the same. |
| Allow virtual binders or notebooks | Physical paths remain, while app metadata determines membership | Supports cross-folder collections. Requires a separate portable metadata and sync contract with recovery and conflict behavior. Tags and links already cover many cross-folder use cases. |

**Compare two naming approaches before choosing.** The original first option maps names by folder depth. The [navigation review](LIST_AND_CANVAS.md#what-belongs-in-the-sidebar) instead keeps nested binders and reserves Notebook for an explicitly arranged set of pages. Try both on the same tree, including a page directly in Architecture and two nested sections. Ask what moving a folder would change. Keep loose notes at the root, preserve D-010, and leave any migration or new membership rules for owner approval.

Owner questions before adopting a new information architecture:

1. Should Binder and Notebook be display names for Books and Sections, or distinct levels with their own rules? How should direct pages and nested sections open in the new UI?
2. Should the desk's positions and groups follow people between devices or stay local? There is one desk per library. Should later moodboards use the same canvas interactions and remain separate pages?
3. Is a sticky simply a visual style for a loose Markdown note? When filing it in a notebook, should Home offer to keep a reference to that page? Can a notebook appear directly on Home as a shortcut?

Record any change to accepted organization in a new, owner-approved decision before changing file semantics or adding migrations. [Decision log](DECISIONS.md) · [Project rules](../AGENTS.md)

## Desktop canvas controls

Model: GPT-6 · Options for the [shared Home experiment](LIST_AND_CANVAS.md#how-to-build-and-compare-home). Check pinned versions before implementation.

| Platform | Native approach to compare | What to watch |
|---|---|---|
| Mac | SwiftUI controls for cards. Compare [AppKit scroll and magnification](https://developer.apple.com/documentation/appkit/nsscrollview/setmagnification%28_%3Acenteredat%3A%29) for precise trackpad interaction if ordinary SwiftUI scrolling falls short. Reserve [Canvas](https://developer.apple.com/documentation/swiftui/canvas) for decoration because its drawn elements lack individual accessibility. | Zoom around the pointer, preserve window drag areas, VoiceOver navigation and the same focus after closing the note. |
| Windows | WinUI 3 [scroll viewer](https://learn.microsoft.com/windows/apps/develop/ui/controls/scroll-controls) with a positioned surface of native controls. Compare [ItemsRepeater](https://learn.microsoft.com/windows/apps/develop/ui/controls/items-repeater) only if larger fixtures demand it. | Mouse wheel, precision trackpad, touch, keyboard, Narrator and moving a window between displays at different scales. |

Compare click to open with selecting first. Let Return open a focused item, trackpad scroll or background drag pan, and Escape cancel a move. Offer Move, a named destination, arrow adjustments and confirmation as an [alternative to dragging](https://developer.apple.com/design/human-interface-guidelines/drag-and-drop). Keep fixed controls outside the zoomed content.

## Windows desktop foundation

| Area | Direction carried forward |
| --- | --- |
| Window chrome | Use native WinUI 3 with content extending into the system title bar. Preserve the caption controls, system menu, drag regions, sizing and Snap. Review DPI, narrow windows and hit targets for interactive title-bar areas. Microsoft's `TitleBar` control requires Windows App SDK 1.7 or later. Confirm the shell’s pinned version before choosing the API. [Microsoft title bar guidance](https://learn.microsoft.com/en-us/windows/apps/develop/title-bar?tabs=winui3) |
| Window material | **Mica** is the recommended default for persistent chrome. It uses a wallpaper-derived tint. Offer **Acrylic** as an optional frosted window material via `DesktopAcrylicBackdrop`, subject to legibility and performance checks. Microsoft generally uses Acrylic for transient surfaces. `AcrylicBrush` is for in-app effects. Offer **Solid** as a selectable opaque appearance and use system-appropriate solid colors where effects are unavailable or suppressed. Keep writing surfaces opaque and readable in all three modes. [System backdrops](https://learn.microsoft.com/en-us/windows/apps/develop/ui/system-backdrops) · [In-app Acrylic](https://learn.microsoft.com/en-us/windows/apps/develop/ui/in-app-acrylic) |
| Theme and native controls | Default to System appearance, with Light and Dark overrides as a proposal. Keep material and theme independent. Use WinUI theme resources, system accent and contrast colors, Segoe UI Variable, Fluent icons, and standard controls for navigation, lists, menus, dialogs, settings and shortcuts. Use native WinUI or Composition animation where useful. The existing plan lists CommunityToolkit.Mvvm. Use the standard libraries and versions approved through the plan’s dependency work. [XAML theme resources](https://learn.microsoft.com/windows/apps/develop/platform/xaml/xaml-theme-resources) · [Development plan](DEVELOPMENT_PLAN.md#6-design-guidelines) |
| Editor and storage | Default to Obsidian-style live Markdown rendering in the eventual CodeMirror 6 editor. WebView2 is confined to the editor area under D-003, with strict content security policy, vault-bounded assets and no network in the editor. Keep the surrounding shell and canvas native. The approved shared Rust storage direction and PSC sync carry forward. The private alpha uses the pinned PSC SDK for GitHub under D-014. Google Drive or iCloud Drive wishes do not establish current provider support or change the active alpha. [D-003 and D-014](DECISIONS.md) · [Obsidian editing modes](https://obsidian.md/help/edit-and-read) |
| Accessibility | Verify keyboard-only capture, open, search, move, group and ungroup. Give canvas cards accessible names, roles, selection and focus, with a usable list view and explicit commands as alternatives to spatial gestures. Check Narrator, focus order, contrast themes, text scaling, reduced motion and transparency disabled. Preserve focus across zoom and view changes and verify handoff between native controls and the editor. [Microsoft accessibility overview](https://learn.microsoft.com/en-us/windows/apps/design/accessibility/accessibility-overview) |

## Inspiration and evidence

### What other spatial apps teach us

- **OneNote** is a strong precedent for content placed directly on a page: note containers can hold text and media, be moved around, and be cut/copied to another page. This demonstrates the utility of movable annotations on a page, but OneNote's freeform note containers and effectively unbounded pages are not necessarily the right default for Commonplace's Markdown-first editor. [Microsoft: note containers](https://support.microsoft.com/en-us/onenote/onenote-help-and-learning/work-with-note-containers) · [Microsoft: type or write notes on a page](https://support.microsoft.com/en-us/onenote/take-and-format-notes) · [Microsoft: organize notebooks, sections and pages](https://support.microsoft.com/en-gb/onenote/organize-your-notes)
- **Milanote** demonstrates nested boards that contain notes, images, links, to-do lists and columns; its own Home-board guidance describes mixing project shortcuts, to-do lists and inspiration. It supports the idea that a container can have its own visual workspace and hierarchy. Its unsorted notes also validate quick capture before filing. [Milanote: first project](https://help.milanote.com/en/articles/112349-creating-your-first-project) · [Milanote: Home board](https://help.milanote.com/en/articles/6978839-organizing-your-home-board) · [Milanote: to-do lists](https://help.milanote.com/en/articles/10486983-to-do-lists) · [Milanote: unsorted notes](https://help.milanote.com/en/articles/111399-unsorted-notes)
- **Apple Freeform** demonstrates freeform boards containing sticky notes, photos, files and other objects, with grouping, layering and PDF export. It is useful for studying canvas manipulation and moodboard output, but it does not define Commonplace's binder/notebook/page semantics. [Apple Freeform guide](https://support.apple.com/guide/freeform/welcome/mac) · [Apple: position items](https://support.apple.com/guide/iphone/iph5e1a18c04/ios)
- **Notion Calendar** is a useful interaction reference for quick view configuration, but the exact keyboard example needs care: its current documentation describes choosing 1, 2 or 3 visible days on mobile; desktop shortcuts are discoverable with `?`, include navigation keys such as T/J/K, and can be customized. The docs do not establish bare 1/2/3 as desktop view-switch shortcuts. Borrow the discoverable, configurable shortcut system and per-view configuration, not an assumed exact key mapping. [Notion Calendar settings](https://www.notion.com/help/notion-calendar-settings) · [Notion Calendar shortcuts](https://www.notion.com/help/notion-calendar-keyboard-shortcuts) · [Notion Calendar navigation](https://www.notion.com/help/guides/getting-started-with-notion-calendar)

### Other references

| Reference | Observed design pattern | Commonplace implication |
| --- | --- | --- |
| Obsidian Canvas | A separate canvas file can organize text cards, existing file cards, web cards and groups. The open JSON Canvas model distinguishes a reference to a file from text held in a canvas node. | Use references for durable note content and keep visual arrangement independently recoverable. JSON Canvas is a precedent. The Commonplace layout format is open for review. [Canvas documentation](https://obsidian.md/help/Plugins/Canvas) · [JSON Canvas](https://jsoncanvas.org/) |
| Milanote | Visual boards collect notes, links and images. Nested boards provide breadcrumbs. Link cards surface image and description, and the clipper can send items to Home or recent boards. | Study quick visual capture and an explicit destination. Give every depth a simple way back and a search route. A community thread describes getting lost in nested boards. [First project](https://help.milanote.com/en/articles/112349-creating-your-first-project) · [Board navigation](https://help.milanote.com/en/articles/491831-moving-content-between-boards) · [Link cards](https://help.milanote.com/en/articles/1722065-links) · [Community account](https://www.reddit.com/r/Milanote/comments/1xi2uoq/lost_in_boards/) |
| Allume, formerly Muse | Boards can contain more boards. The Apple apps demonstrate spatial navigation, breadcrumbs, and zoom that accommodates accessibility text size. | Make entering and exiting a binder feel continuous, and provide breadcrumbs and keyboard commands. Evaluate the pattern with Windows mouse and keyboard before borrowing gesture behavior. [Allume](https://allume.com/) · [Release notes](https://allume.com/updates/) |
| Craft | Documents, subpages and visual cards carry identity through covers, page backgrounds and text colors, typography and decorative touches such as washi tape. Folders can carry icons and colors. [Customization](https://www.craft.do/customize) · [Folder and document appearance](https://www.craft.do/blog/craft-update-3-4-4) · [Colors and contrast](https://www.craft.do/pt-BR/blog/craft-update-3-6-0) | Later, try a small set of notebook covers and palettes with optional page-level overrides. Keep a ready-to-write default and review readability in light, dark and contrast themes. Craft’s folders and nested documents are references for the proposed notebook experience. |

### What users report valuing

These are qualitative signals from a small, self-selected set of public threads. Some writers identify themselves as subscribers or users of paid bundles. Plan, platform, app version and the share of users who agree are generally unknown. Vendor documentation establishes advertised behavior. The threads help identify trade-offs, with no basis here to rank features, estimate willingness to pay, or treat historical complaints as current bugs.

- **Polished writing and presentation.** Some Craft users describe its formatting and attractive documents as reasons to stay, including one who values its inclusion in Setapp. Others describe time spent styling cards or prefer Apple Notes for immediate capture. Give quick notes one clear entry point and keep visual personalization optional. [Craft retention discussion](https://www.reddit.com/r/CraftDocs/comments/1oukzxj/have_you_quit_or_thought_about_quitting_craft/) · [Craft and Apple Notes workflows](https://www.reddit.com/r/CraftDocs/comments/1lnhw3b/do_people_use_apple_notes_and_craft_docs_i_like/)
- **Finding the specific thing again.** A Bear-to-Craft discussion values filtering with multiple tags. An Evernote migrant reports paying for Craft while missing in-PDF search. Treat note snippets, tag filters and a direct jump to the match as useful design checks. OCR remains a distinct possible later capability. [Bear-to-Craft discussion](https://www.reddit.com/r/CraftDocs/comments/1ihjvvs/considering_moving_from_bear_to_craft_things_to/) · [Evernote migration discussion](https://www.reddit.com/r/CraftDocs/comments/1rxkij3/any_evernote_migrants_around/)
- **Confidence across devices and in saved references.** Offline access matters to some users evaluating paid alternatives. A Craft and NotePlan subscriber looking to leave Evernote expects clipped article text to remain searchable and found the capture options unclear. Evaluate offline reopen and whether people can tell what was actually saved. PSC validation belongs to the active alpha. [Cross-app discussion](https://www.reddit.com/r/macapps/comments/1y0zrpp/choosing_a_notes_app/) · [Clipping discussion](https://www.reddit.com/r/CraftDocs/comments/1sfvy50/can_i_clip_full_articles_into_craft_trying_to/)

### References, rich links and web clipping

The earlier conversation identifies the uploaded screenshot as a reference for rich link capture and a web clipper. The image itself was unavailable in the retrieved conversation, so its visual details and specific controls remain unverified.

- **Rich link on paste.** Craft advertises immediate previews on URL paste. Its API documents a rich URL with title, description and layout options. For Commonplace, save a normal Markdown link immediately and evaluate an optional card showing the title, source domain, short description and thumbnail when available. Provide plain paste. An offline or failed preview still leaves an openable link. [Craft writing](https://www.craft.do/write) · [Rich URL API](https://connect.craft.do/api-docs/space/)
- **Browser capture.** Craft’s official extension advertises capturing articles and images, retaining the source link and choosing where to save. Milanote emphasizes visual pieces and a Home destination. Obsidian Web Clipper saves content into local Markdown, and Evernote labels bookmarks, articles, selections and screenshots as distinct modes. One Craft user reported landing on a link when expecting searchable article text. Their report illustrates the feedback the capture UI needs to provide. [Craft release](https://www.craft.do/blog/craft-update-3-1-9) · [Craft extension listing](https://chromewebstore.google.com/detail/craft-web-clipper/mdjgmfbmbedkhcmhknnjnlohbelcjckp) · [Milanote clipper](https://help.milanote.com/en/articles/1015930-milanote-web-clipper-for-chrome) · [Obsidian Web Clipper](https://obsidian.md/clipper) · [Evernote formats](https://help.evernote.com/hc/en-us/articles/209125827-Clip-formats) · [Community clipping report](https://www.reddit.com/r/CraftDocs/comments/1sfvy50/can_i_clip_full_articles_into_craft_trying_to/)
- **Suggested order for D-013 follow-up.** Study a bookmark with dependable fallback first. Evaluate selected-text capture with source URL and destination next, followed by readable-article capture if users need searchable offline copies. Try a destination picker with Home as the quick route and a page as an explicit alternative. Clearly identify whether the result is a link, excerpt, or article. Keep preview retrieval and clip ingestion outside the offline editor and core. Fetching remote metadata, browser permissions, ownership of cached thumbnails and sync of durable attachments remain separate approval questions. [D-013](DECISIONS.md#d-013--v2-research-link-saving-2026-11-28-accepted)

## Next design review

Review a focused flow after the active batch’s scope allows it. From Home, capture a loose note with a checkbox and timed reminder, group and ungroup stickies, open Architecture as a bookshelf, enter Material studies as a bounded canvas, place a sticky beside and on a page preview, and switch between canvas/list with the view picker and keyboard. Then retrieve the page from global search and the list. Review filing and breadcrumb behavior against a vault with root notes, pages directly under a Book, and deeper Sections. For references, review a pasted URL offline and a clip that saves text with its source. Judge whether the workflow is understandable with keyboard, Narrator and reduced motion before choosing a canvas technology or storage format.

This is desk research. Competitor apps and extensions were reviewed through documentation and community reports. Windows SDK compatibility, runtime behavior and physical-device accessibility remain for the appropriate future verification. This design handoff lives here so the active alpha handoff still serves the ongoing implementation batch.

Original research dated 7 December 2026; layout and wording consolidated 9 December 2026. Model: GPT-6.2.

## Everyday Mac workflow: what reference apps do (2026-12-17)

Read from official help, and for quiet.md its public source documents (0.2.x beta, MIT). Not tested by hand unless stated. No code was copied.

| Question | Apple Notes | Obsidian | Notion | quiet.md | Others | Commonplace |
| --- | --- | --- | --- | --- | --- | --- |
| Where notes live | Its own store | Plain files in a folder [1] | Its own service | Plain files, real folders [2] | Typora, iA Writer: files. Bear: database [3] | **Keep** plain files |
| Title | Not checked | The file name; new notes are named first, then Return to write [4] | Not checked | The file name [2] | Typora proposes title, then first heading or line [5] | **Adopt** title = file name, title first |
| Finding a note | Sort by date, group by Today, Yesterday, Previous 30 Days [6] | File tree | Page tree | Folders, search in titles and lines | iA Writer: optional excerpt, sort by date modified [7] | **Adopt** date groups, title, one-line preview, search |
| Saving | Not checked | Not checked | Not checked | After 500 ms; failure stops switching and quitting, offers a recovery copy [8] | iA Writer saves always; Typora auto-saves on Mac [5][7] | **Keep** autosave; **add** a maximum wait |
| Deleting | Recently Deleted, up to 30 days [9] | Not checked | Trash, 30 days by default [10] | Trash, period chosen by the user | Bear: trash until removed | **Adapt** delete at once with Undo; nothing expires |
| Earlier versions | Not checked | Snapshots every 5 minutes, 7 days, stored outside the notes [11] | Page history | Snapshot of the replaced text, at most one per 5 minutes [8] | Typora: macOS versions | **Already have** 50 versions, 30 days; a screen for it is later |
| Changes from outside | Not applicable | Reloads automatically [1] | Not applicable | Detects them; offers reload or a copy [8] | | **Keep** conflict copies, never overwrite |
| Pictures | Inside the store | Folder is a setting [12] | Uploaded | One hidden shared folder, standard relative links [13] | Typora: off by default, choose a folder | **Adopt** one shared folder, visible |
| Looks | Not checked | Themes | Font, small text, full width per page [14] | App themes; per-page data in an index | | **Keep** our richer per-note looks, stored beside the notes |

**Evidence from others' problems.** Obsidian users reported an inline title showing the previous note's name after switching [15]. Renames here carry the note's session and finish before a switch. quiet.md needed much memory for text kept for search and previews (about 10 KB per note); we keep only list rows.

**Engineering practice.** CodeMirror's forum guidance is one editor state per file, kept so undo stays with its note [16]. Apple's guidance for saving at quit is to answer later and finish within two minutes [17]. WebKit apps must handle the page's process ending, and reloading alone loses content [18]. A safe write is a temporary file, flush, then replace; our core already does this.

**Where our plan was off**

- *Wrong order:* editor polish ran far ahead of storage. Integration comes next, before more writing features.
- *Too much:* two Mac shells, two editors and line-ending code in each app. One of each from now on.
- *Too little:* no maximum autosave wait, no plan for the page process ending, no persistent looks or pictures.
- *Postponed too long:* many unmerged branches reuse decision numbers. Merge in order soon.

Sources: 1 [Obsidian storage](https://obsidian.md/help/Files+and+folders/How+Obsidian+stores+data) · 2 [quiet.md](https://github.com/s1dashu/quiet-md) · 3 [Bear](https://bear.app/faq/where-are-bears-notes-located/) · 4 [Obsidian notes](https://obsidian.md/help/manage-notes) · 5 [Typora files](https://docs.typora.io/guide/files-and-folders) · 6 [Apple Notes view](https://support.apple.com/guide/notes/apd8b73d28be/mac) · 7 [iA Writer settings](https://ia.net/writer/support/basics/settings/settings-mac) · 8 [quiet.md architecture](https://github.com/s1dashu/quiet-md/blob/main/docs/ARCHITECTURE.md) · 9 [Apple Notes delete](https://support.apple.com/guide/notes/delete-a-note-not5585d71a8/mac) · 10 [Notion delete](https://www.notion.com/help/duplicate-delete-and-restore-content) · 11 [Obsidian recovery](https://obsidian.md/help/plugins/file-recovery) · 12 [Obsidian attachments](https://obsidian.md/help/attachments) · 13 [quiet.md format](https://github.com/s1dashu/quiet-md/blob/main/docs/FORMAT.md) · 14 [Notion page style](https://www.notion.com/help/customize-and-style-your-content) · 15 [forum report](https://forum.obsidian.md/t/changed-file-name-remains-as-inline-title-after-clicking-to-open-another-file/57117) · 16 [CodeMirror](https://discuss.codemirror.net/t/preserving-state-when-switching-between-files/2946) · 17 [Apple termination](https://developer.apple.com/library/archive/documentation/Cocoa/Conceptual/AppArchitecture/Tasks/GracefulAppTermination.html) · 18 [Apple forum](https://developer.apple.com/forums/thread/741088)

Model: Claude Opus 5.5 (claude-opus-5-5)
