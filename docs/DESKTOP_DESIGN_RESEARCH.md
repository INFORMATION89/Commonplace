# Commonplace desktop design research

**7 December 2026 · Design research; Home and List direction owner-confirmed, remaining proposals for review**

Commonplace’s owner-confirmed desktop Home is a navigable canvas for quick capture and active work. A binder leads to notebooks and pages. The same Markdown notes should be reachable through a standard list and keyboard search. The safest first design to evaluate is a Home that presents the existing library and loose notes while file organization continues to follow D-010. The Windows and Android private sync alpha follows D-014 and AL-1–AL-5. This proposal carries no implementation, release, or migration approval. [Decisions](DECISIONS.md) · [Active development plan](DEVELOPMENT_PLAN.md#first-milestone--private-commonplace-sync-alpha-active-plan) · [Existing product research](RESEARCH.md)

## Owner-confirmed Home vision (2026-12-07)

The owner explicitly approved the personal-desk concept in design review, including the reference layout with Architecture and Personal binders, a manually arranged “This week” group, two loose stickies (a task list and a reminder), and a saved reference card. This is the visual and interaction north star, not a pixel specification or a new implementation milestone.

- Home is the primary desktop canvas: pan/zoom, loose notes and stickies, manually arranged groups, and access to durable collections through binders. The whole library need not be rendered on Home. Capture should be immediate, with no required destination selection.
- Binders organize notebooks; notebooks organize pages. Keep layout operations (moving cards or grouping them) distinct from filing content. Tasks and reminders can exist in loose notes or pages. A rich reference may appear on Home as a later capture feature.
- Sticky-note appearance may be personalized later, but **do not offer user-controlled sticky size as a default design feature**. Prefer a consistent footprint, readable preview and opening the note for full content. Exact sizing and zoom behavior remain design details.
- **Canvas and moodboard export is an explicit future product requirement**, motivated by the owner's existing workflow. Provide visual export independent of the original Markdown files. Explore PNG/image and PDF output, exporting an entire board or selected region/group, export resolution, and inclusion of backgrounds or labels; these specifics are proposals, not approved format commitments. Exclude app chrome by default in design exploration. Keep exports local and preserve original content; handle large boards without silent clipping. A portable editable canvas format is a separate question.
- Keep tag-based stacks undecided; prioritize search and tag retrieval. Direct-to-Home notebooks remain a candidate, not a confirmed hierarchy change.
- Preserve the Craft-inspired customization, actual Wada combinations as the desired palette source, exploratory stickers, later duotone/halftone, and Motion-UI as a cross-app design-language reference rather than a required runtime.

Approval covers the Home design direction and export requirement, not a change to D-010's file semantics, AL-1–AL-5 scope, implementation authorization, or a merge.

## List mode — owner-confirmed design direction (2026-12-07)

List is a full alternative presentation of the same library, optimized for retrieval, scanning, sorting and keyboard navigation rather than spatial arrangement. It is not a second content model or an independent copy of notes.

| Decision | Owner-selected direction |
| --- | --- |
| Default layout | Full library list with optional split editor; retain the list when opening a note in split mode. |
| Default grouping | Last-edited date, with chronological sections (Today, Yesterday, earlier dates as appropriate). |
| Default note presentation | Title, short content preview and organizational path. |
| Navigation | Collapsible sidebar. |
| Relationship with Home | Global and scoped lists with Show on canvas selected; the owner requested a visual explanation of alternatives before detailed behavior is finalized. |
| Rich thumbnails | Consider later: small, primarily decorative document previews that add recognition and personality. They are not required for the first List experience. |

### Home/List relationship — interaction proposal for clarification

1. **Global and scoped lists with Show on canvas (selected direction):** Home remains the personal desk. All notes opens the library-wide list, including pages inside notebooks. Browse in list from a binder or notebook opens a list scoped to that collection, including descendants where applicable. Show on canvas focuses an existing note/card or collection on Home, preserving the spatial arrangement. A page without its own Home card should offer its containing collection or Open in notebook, not invent a new card or imply that every note exists on Home. Returning to List should restore its scope, filters and selection where practical.
2. **List only as an alternate Home:** a Canvas/List toggle changes the presentation of Home's existing objects; nested pages still require opening their collection or searching. Simpler, but weaker for browsing the whole library and scoped discovery.
3. **Separate library browser:** Home and All notes are separate destinations without explicit contextual navigation between them. Useful for retrieval, but weaker spatial continuity.

These are alternative navigation patterns, not storage architectures. The exact toggle placement, scope controls, return behavior and focus transitions remain for design review; grouping and filtering never alter paths, identity or canvas positions. Do not automatically add or reposition canvas objects when switching modes.

Consider grouping by binder/notebook, tag or creation device in addition to last-edited date, independent sorting, and keyboard-accessible scope changes. Multiple-tag grouping semantics and saved views remain open. Later decorative thumbnails should be optional, locally generated/cached, not a requirement to render each document live in a list row, and should not alter Markdown or require network access.

Next design exploration: prototype the Binder bookshelf with binder-level sticky notes, then the bounded Notebook canvas with page cards and sticky-note overlays; validate view defaults and keyboard switching. Keep unresolved storage/identity semantics separate from the visual model. No implementation authorization, D-010 file-format changes, dependencies, merge or alteration of AL-1–AL-5 scope.

## Hybrid container and canvas model — owner-confirmed direction (2026-12-07)

The owner selected **A: a bookshelf** as the primary way a Binder opens. They then clarified that the spatial/sticky-note interaction model should extend inside containers rather than stop at Home.

- **Home:** the primary, freer personal canvas with loose notes/stickies, manual groups and binders.
- **Binder:** opens to a structured bookshelf of notebooks (selected design). Sticky notes, tasks and reminders can also live in the binder's context. The precise composition of the bookshelf and binder-level stickies is still a layout question; do not silently turn the binder into a second unrestricted Home canvas.
- **Notebook:** opens into a more restricted, notebook-scoped canvas. Pages are its primary objects, but users can also place sticky notes, tasks and reminders within it. This retains spatial organization while keeping the collection legible and bounded.
- **Page:** sticky notes can be pasted/placed visually on top of a page as well as beside it. Treat this as an intentional overlay/attachment experience to design, not as permission to rewrite or flatten the page's Markdown. Whether an overlay is anchored to a page position, a particular content region, or simply layered over the page preview remains unresolved.
- Sticky notes are allowed throughout the hierarchy: Home, Binder, Notebook and Page. Their visual placement must not automatically file, duplicate or move the underlying note. Tasks and reminders should be usable in binder and notebook contexts as well as in loose notes and pages; the existing D-011 contract and storage semantics must be reviewed before changing what is persisted.
- Keep the distinction between spatial placement, collection membership and document content explicit. Dragging a sticky changes its position in its current context; filing or moving it to another context is a separate deliberate action. Cross-context references versus a single movable object, and how duplicate/linked appearances behave, are open technical/product questions.
- The Binder bookshelf and Notebook canvas are different levels of spatial freedom. Do not implement every container as an unrestricted infinite canvas. Prefer bounded/contained notebook workspaces with pages as the visual anchors.

### View modes, defaults and shortcuts — proposed interaction principle

Users should be able to choose a default presentation for a context and switch views quickly without changing content or organization. Keep a visible view picker as the discoverable route, and provide keyboard shortcuts as a fast alternative. Candidate contexts include Binder bookshelf/list and Notebook canvas/list; Home remains canvas-first with a connected global/scoped List route. Exact available modes per context, persistence scope (global default versus per-container preference), and shortcut assignments remain open for design review.

The owner's example of number keys 1, 2 and 3 is illustrative, not an approved mapping. Do not bind bare number keys while a text editor has focus. Any shortcuts must be conflict-checked on Windows and Android keyboard use, discoverable in a shortcut reference, and customizable where appropriate. Preserve the current context, selection and navigation state when switching modes.

### Research comparison supporting the hybrid

- **OneNote** is a strong precedent for content placed directly on a page: note containers can hold text and media, be moved around, and be cut/copied to another page. This demonstrates the utility of movable annotations on a page, but OneNote's freeform note containers and effectively unbounded pages are not necessarily the right default for Commonplace's Markdown-first editor. [Microsoft: note containers](https://support.microsoft.com/en-us/onenote/onenote-help-and-learning/work-with-note-containers) · [Microsoft: type or write notes on a page](https://support.microsoft.com/en-us/onenote/take-and-format-notes) · [Microsoft: organize notebooks, sections and pages](https://support.microsoft.com/en-gb/onenote/organize-your-notes)
- **Milanote** demonstrates nested boards that contain notes, images, links, to-do lists and columns; its own Home-board guidance describes mixing project shortcuts, to-do lists and inspiration. It supports the idea that a container can have its own visual workspace and hierarchy. Its unsorted notes also validate quick capture before filing. [Milanote: first project](https://help.milanote.com/en/articles/112349-creating-your-first-project) · [Milanote: Home board](https://help.milanote.com/en/articles/6978839-organizing-your-home-board) · [Milanote: to-do lists](https://help.milanote.com/en/articles/10486983-to-do-lists) · [Milanote: unsorted notes](https://help.milanote.com/en/articles/111399-unsorted-notes)
- **Apple Freeform** demonstrates freeform boards containing sticky notes, photos, files and other objects, with grouping, layering and PDF export. It is useful for studying canvas manipulation and moodboard output, but it does not define Commonplace's binder/notebook/page semantics. [Apple Freeform guide](https://support.apple.com/guide/freeform/welcome/mac) · [Apple: position items](https://support.apple.com/guide/iphone/iph5e1a18c04/ios)
- **Notion Calendar** is a useful interaction reference for quick view configuration, but the exact keyboard example needs care: its current documentation describes choosing 1, 2 or 3 visible days on mobile; desktop shortcuts are discoverable with `?`, include navigation keys such as T/J/K, and can be customized. The docs do not establish bare 1/2/3 as desktop view-switch shortcuts. Borrow the discoverable, configurable shortcut system and per-view configuration, not an assumed exact key mapping. [Notion Calendar settings](https://www.notion.com/help/notion-calendar-settings) · [Notion Calendar shortcuts](https://www.notion.com/help/notion-calendar-keyboard-shortcuts) · [Notion Calendar navigation](https://www.notion.com/help/guides/getting-started-with-notion-calendar)

### Open design questions (not decisions)

1. How do binder-level stickies coexist visually with the bookshelf: a dedicated pinned area, a small canvas strip, or a toggle between bookshelf and binder canvas?
2. Does a notebook's default canvas show all pages as cards, selected pages, or a mixture of page cards and loose stickies? What is the bounded workspace's scrolling/zoom model?
3. When a sticky is placed on a page, is it a movable overlay on the page preview, an anchored annotation that follows a page region, or a linked note opened alongside the page? Test the simplest legible behavior before choosing persistence.
4. Are view defaults global, per Binder/Notebook, or both with inheritance and overrides? What modes make sense at each level?
5. How should a sticky be moved between contexts: move, pin/reference, or duplicate? Avoid accidental duplication and ambiguous task/reminder completion state.

No change to D-010 file semantics, D-011 task/reminder contracts, PSC sync schema, accepted scope, dependencies, implementation authorization or release sequence is implied. This remains a design direction for review, not implementation approval.

## Home, binders, notebooks and pages

| What the user sees | Example | Intended behavior |
| --- | --- | --- |
| Canvas Home | A sticky reminder, loose research notes, and an Architecture binder | Pan and zoom. Capture in place without choosing a folder. Open an equivalent list or use search from anywhere. |
| Optional manual group | This week’s studio work | Arrange selected loose notes or stickies visually. Grouping and ungrouping leave note identity, paths, and tags intact. |
| Folder or binder | Architecture | Open a durable collection. Breadcrumbs and a direct route Home keep deep navigation predictable. |
| Notebook | Material studies | Browse an ordered set of pages. A later cover or palette can make the notebook recognizable. |
| Page | Concrete construction | Write in live-rendered Markdown, add tasks and reminders, and return through a breadcrumb or search result. |

A sticky is a proposed compact presentation of a loose note. Ordinary Markdown remains the durable content. D-011 already permits checkbox tasks and timed reminders in both loose notes and pages. Home can surface a task’s status and due time, with a direct route to its context. Location reminders remain later under D-011. Start tag discovery in global search with tag suggestions, result snippets and path context. Provide the same note through the list and canvas and use a direct focus command when a search hit is already on Home. Keep tag-based stacks undecided. Manual groups should work without tags. Tags used for retrieval carry no permission to expose notes to external AI. [D-011 and related decisions](DECISIONS.md#d-011--tasks-with-timed-reminders-and-links-in-v1-location-reminders-in-v2-2026-11-28-accepted) · [Bear search](https://bear.app/faq/how-to-search-notes-in-bear/)

### D-010 and file mapping

D-010 defines top-level folders as **Books**, folders within them as **Sections** with nesting allowed, Markdown notes as **Pages**, and Markdown notes at the vault root as **Loose notes**. It also places moodboards later as a canvas page type. A spatial Home is now the owner-confirmed desktop design direction; the file mapping and implementation remain open. Its relationship to those later moodboards needs a product decision. [D-010](DECISIONS.md#d-010--organization-books--sections--pages-plus-loose-notes-2026-11-28-accepted)

| Option | Example on disk | Trade-off |
| --- | --- | --- |
| Present the existing hierarchy with friendlier labels | `Architecture/Material studies/Concrete construction.md`, with Architecture shown as Binder and Material studies shown as Notebook | Lowest migration risk and retains one-to-one portability. Requires an owner decision about UI labels and how to show deeper sections or pages directly under an existing Book. |
| Give binder and notebook distinct responsibilities while keeping both as directories | Same example path, with explicit rules for each level | Makes the levels predictable for new users. Changes how some existing folder trees are interpreted and may require a compatibility policy even if the example path stays the same. |
| Allow virtual binders or notebooks | Physical paths remain, while app metadata determines membership | Supports cross-folder collections. Requires a separate portable metadata and sync contract with recovery and conflict behavior. Tags and links already cover many cross-folder use cases. |

Recommend testing the first option in design review. Keep root loose notes at the root. Leave Home positions and manual groups as layout state for the design exercise, with durable storage and PSC sync for that state open. Preserve identity and links across rename or move. Moving a card around Home is a layout operation. Filing a loose note into a notebook would be an explicit operation with rename, conflict and recovery behavior inherited from the approved storage rules.

Owner questions before adopting a new information architecture:

1. Should Binder and Notebook be display names for Books and Sections, or distinct levels with their own rules? How should direct pages and nested sections open in the new UI?
2. Is there one Home per library, and should its positions, groups and viewport follow users between devices or stay local? Should later moodboards use the same canvas interactions and remain separate pages?
3. Is a sticky simply a visual style for a loose Markdown note? When filing it in a notebook, should Home offer to keep a reference to that page? Can a notebook appear directly on Home as a shortcut?

Record any change to accepted organization in a new, owner-approved decision before changing file semantics or adding migrations. [Decision log](DECISIONS.md) · [Project rules](../AGENTS.md)

## Windows desktop foundation

| Area | Direction carried forward |
| --- | --- |
| Window chrome | Use native WinUI 3 with content extending into the system title bar. Preserve the caption controls, system menu, drag regions, sizing and Snap. Review DPI, narrow windows and hit targets for interactive title-bar areas. Microsoft's `TitleBar` control requires Windows App SDK 1.7 or later. Confirm the shell’s pinned version before choosing the API. [Microsoft title bar guidance](https://learn.microsoft.com/en-us/windows/apps/develop/title-bar?tabs=winui3) |
| Window material | **Mica** is the recommended default for persistent chrome. It uses a wallpaper-derived tint. Offer **Acrylic** as an optional frosted window material via `DesktopAcrylicBackdrop`, subject to legibility and performance checks. Microsoft generally uses Acrylic for transient surfaces. `AcrylicBrush` is for in-app effects. Offer **Solid** as a selectable opaque appearance and use system-appropriate solid colors where effects are unavailable or suppressed. Keep writing surfaces opaque and readable in all three modes. [System backdrops](https://learn.microsoft.com/en-us/windows/apps/develop/ui/system-backdrops) · [In-app Acrylic](https://learn.microsoft.com/en-us/windows/apps/develop/ui/in-app-acrylic) |
| Theme and native controls | Default to System appearance, with Light and Dark overrides as a proposal. Keep material and theme independent. Use WinUI theme resources, system accent and contrast colors, Segoe UI Variable, Fluent icons, and standard controls for navigation, lists, menus, dialogs, settings and shortcuts. Use native WinUI or Composition animation where useful. The existing plan lists CommunityToolkit.Mvvm. Use the standard libraries and versions approved through the plan’s dependency work. [XAML theme resources](https://learn.microsoft.com/windows/apps/develop/platform/xaml/xaml-theme-resources) · [Development plan](DEVELOPMENT_PLAN.md#6-design-guidelines) |
| Editor and storage | Default to Obsidian-style live Markdown rendering in the eventual CodeMirror 6 editor. WebView2 is confined to the editor area under D-003, with strict content security policy, vault-bounded assets and no network in the editor. Keep the surrounding shell and canvas native. The approved shared Rust storage direction and PSC sync carry forward. The private alpha uses the pinned PSC SDK for GitHub under D-014. Google Drive or iCloud Drive wishes do not establish current provider support or change the active alpha. [D-003 and D-014](DECISIONS.md) · [Obsidian editing modes](https://obsidian.md/help/edit-and-read) |
| Accessibility | Verify keyboard-only capture, open, search, move, group and ungroup. Give canvas cards accessible names, roles, selection and focus, with a usable list view and explicit commands as alternatives to spatial gestures. Check Narrator, focus order, contrast themes, text scaling, reduced motion and transparency disabled. Preserve focus across zoom and view changes and verify handoff between native controls and the editor. [Microsoft accessibility overview](https://learn.microsoft.com/en-us/windows/apps/design/accessibility/accessibility-overview) |

## Spatial and writing references

| Reference | Observed design pattern | Commonplace implication |
| --- | --- | --- |
| Obsidian Canvas | A separate canvas file can organize text cards, existing file cards, web cards and groups. The open JSON Canvas model distinguishes a reference to a file from text held in a canvas node. | Use references for durable note content and keep visual arrangement independently recoverable. JSON Canvas is a precedent. The Commonplace layout format is open for review. [Canvas documentation](https://obsidian.md/help/Plugins/Canvas) · [JSON Canvas](https://jsoncanvas.org/) |
| Milanote | Visual boards collect notes, links and images. Nested boards provide breadcrumbs. Link cards surface image and description, and the clipper can send items to Home or recent boards. | Study quick visual capture and an explicit destination. Give every depth a simple way back and a search route. A community thread describes getting lost in nested boards. [First project](https://help.milanote.com/en/articles/112349-creating-your-first-project) · [Board navigation](https://help.milanote.com/en/articles/491831-moving-content-between-boards) · [Link cards](https://help.milanote.com/en/articles/1722065-links) · [Community account](https://www.reddit.com/r/Milanote/comments/1xi2uoq/lost_in_boards/) |
| Allume, formerly Muse | Boards can contain more boards. The Apple apps demonstrate spatial navigation, breadcrumbs, and zoom that accommodates accessibility text size. | Make entering and exiting a binder feel continuous, and provide breadcrumbs and keyboard commands. Evaluate the pattern with Windows mouse and keyboard before borrowing gesture behavior. [Allume](https://allume.com/) · [Release notes](https://allume.com/updates/) |
| Craft | Documents, subpages and visual cards carry identity through covers, page backgrounds and text colors, typography and decorative touches such as washi tape. Folders can carry icons and colors. [Customization](https://www.craft.do/customize) · [Folder and document appearance](https://www.craft.do/blog/craft-update-3-4-4) · [Colors and contrast](https://www.craft.do/pt-BR/blog/craft-update-3-6-0) | Later, try a small set of notebook covers and palettes with optional page-level overrides. Keep a ready-to-write default and review readability in light, dark and contrast themes. Craft’s folders and nested documents are references for the proposed notebook experience. |

## What people value in paid note apps

These are qualitative signals from a small, self-selected set of public threads. Some writers identify themselves as subscribers or users of paid bundles. Plan, platform, app version and the share of users who agree are generally unknown. Vendor documentation establishes advertised behavior. The threads help identify trade-offs, with no basis here to rank features, estimate willingness to pay, or treat historical complaints as current bugs.

- **Polished writing and presentation.** Some Craft users describe its formatting and attractive documents as reasons to stay, including one who values its inclusion in Setapp. Others describe time spent styling cards or prefer Apple Notes for immediate capture. Give quick notes one clear entry point and keep visual personalization optional. [Craft retention discussion](https://www.reddit.com/r/CraftDocs/comments/1oukzxj/have_you_quit_or_thought_about_quitting_craft/) · [Craft and Apple Notes workflows](https://www.reddit.com/r/CraftDocs/comments/1lnhw3b/do_people_use_apple_notes_and_craft_docs_i_like/)
- **Finding the specific thing again.** A Bear-to-Craft discussion values filtering with multiple tags. An Evernote migrant reports paying for Craft while missing in-PDF search. Treat note snippets, tag filters and a direct jump to the match as useful design checks. OCR remains a distinct possible later capability. [Bear-to-Craft discussion](https://www.reddit.com/r/CraftDocs/comments/1ihjvvs/considering_moving_from_bear_to_craft_things_to/) · [Evernote migration discussion](https://www.reddit.com/r/CraftDocs/comments/1rxkij3/any_evernote_migrants_around/)
- **Confidence across devices and in saved references.** Offline access matters to some users evaluating paid alternatives. A Craft and NotePlan subscriber looking to leave Evernote expects clipped article text to remain searchable and found the capture options unclear. Evaluate offline reopen and whether people can tell what was actually saved. PSC validation belongs to the active alpha. [Cross-app discussion](https://www.reddit.com/r/macapps/comments/1y0zrpp/choosing_a_notes_app/) · [Clipping discussion](https://www.reddit.com/r/CraftDocs/comments/1sfvy50/can_i_clip_full_articles_into_craft_trying_to/)

## Rich links and web clipping

The earlier conversation identifies the uploaded screenshot as a reference for rich link capture and a web clipper. The image itself was unavailable in the retrieved conversation, so its visual details and specific controls remain unverified.

- **Rich link on paste.** Craft advertises immediate previews on URL paste. Its API documents a rich URL with title, description and layout options. For Commonplace, save a normal Markdown link immediately and evaluate an optional card showing the title, source domain, short description and thumbnail when available. Provide plain paste. An offline or failed preview still leaves an openable link. [Craft writing](https://www.craft.do/write) · [Rich URL API](https://connect.craft.do/api-docs/space/)
- **Browser capture.** Craft’s official extension advertises capturing articles and images, retaining the source link and choosing where to save. Milanote emphasizes visual pieces and a Home destination. Obsidian Web Clipper saves content into local Markdown, and Evernote labels bookmarks, articles, selections and screenshots as distinct modes. One Craft user reported landing on a link when expecting searchable article text. Their report illustrates the feedback the capture UI needs to provide. [Craft release](https://www.craft.do/blog/craft-update-3-1-9) · [Craft extension listing](https://chromewebstore.google.com/detail/craft-web-clipper/mdjgmfbmbedkhcmhknnjnlohbelcjckp) · [Milanote clipper](https://help.milanote.com/en/articles/1015930-milanote-web-clipper-for-chrome) · [Obsidian Web Clipper](https://obsidian.md/clipper) · [Evernote formats](https://help.evernote.com/hc/en-us/articles/209125827-Clip-formats) · [Community clipping report](https://www.reddit.com/r/CraftDocs/comments/1sfvy50/can_i_clip_full_articles_into_craft_trying_to/)
- **Suggested order for D-013 follow-up.** Study a bookmark with dependable fallback first. Evaluate selected-text capture with source URL and destination next, followed by readable-article capture if users need searchable offline copies. Try a destination picker with Home as the quick route and a page as an explicit alternative. Clearly identify whether the result is a link, excerpt, or article. Keep preview retrieval and clip ingestion outside the offline editor and core. Fetching remote metadata, browser permissions, ownership of cached thumbnails and sync of durable attachments remain separate approval questions. [D-013](DECISIONS.md#d-013--v2-research-link-saving-2026-11-28-accepted)

## Future visual direction

- **Personalization.** Explore notebook covers and labels, a small set of page palettes and optional overrides. Use Sanzo Wada color combinations as inspiration for paired accents or covers. Let system contrast and readable text lead where palettes touch active controls. [Craft customization](https://www.craft.do/customize) · [Seigensha’s Wada catalogue](https://en.seigensha.com/catalog/seigensha_en_catlog.pdf#page=33)
- **Tactile interactions.** Explore the feel of picking up a sticky, moving it into a group and opening a binder. Motion-UI is evolving into a shared aesthetic and design-language reference across apps, with native platform components and motion APIs as the implementation direction. Motion-UI carries no runtime dependency requirement.
- **Exploratory decoration.** Pasting stickers remains an open experiment. Duotone and halftone treatments are much later ideas for decorative assets. Preserve an uncluttered writing surface and predictable capture while evaluating personalization.

## Design review handoff

Review a focused flow after the active batch’s scope allows it. From Home, capture a loose note with a checkbox and timed reminder, group and ungroup stickies, open Architecture as a bookshelf, enter Material studies as a bounded canvas, place a sticky beside and on a page preview, and switch between canvas/list with the view picker and keyboard. Then retrieve the page from global search and the list. Review filing and breadcrumb behavior against a vault with root notes, pages directly under a Book, and deeper Sections. For references, review a pasted URL offline and a clip that saves text with its source. Judge whether the workflow is understandable with keyboard, Narrator and reduced motion before choosing a canvas technology or storage format.

This is desk research. Competitor apps and extensions were reviewed through documentation and community reports. Windows SDK compatibility, runtime behavior and physical-device accessibility remain for the appropriate future verification. This design handoff lives here so the active alpha handoff still serves the ongoing implementation batch.
