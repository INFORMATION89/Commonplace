# Design direction

**Status:** Living reference, started 19 December 2026. It records the aesthetic we design toward; it does not authorize implementation. Confirmed directions stay in [D-031](DECISIONS.md), [D-032](DECISIONS.md) and the [desktop](DESKTOP_DESIGN_RESEARCH.md) and [writing](WRITING_EXPERIENCE_RESEARCH.md) research.

Model: SubQ Savant 1.4 Free

## How this works

- Inspiration pictures live in `docs/design/inspiration/` as small reference copies. Full-size originals can stay in the owner's Drive; the repository only needs copies that people and agents can actually read.
- Every picture has an entry here: what it is, what to borrow, and its source. An uncatalogued picture is noise.
- Entries are references, not requirements. A direction still needs its own approval record before it changes a screen or a decision.
- These images are inspiration only. Nothing here is shipped in the app, and the no-AI-generated-art rule for real assets still applies.

## Adding a picture

1. Resize so the long edge is about 2000 px and compress to under 1 MB (WebP or JPEG preferred).
2. Name it `<area>-<topic>-<nn>.<ext>`, for example `writing-paper-texture-01.webp`.
3. Put it in `docs/design/inspiration/`.
4. Add a row in the matching section below, with the source link when known.

| Field | Meaning |
|---|---|
| Picture | File name, linked to the image. |
| What to borrow | One or two sentences: color, type, spacing, texture, layout or mood. Be specific. |
| Source | Where it came from, when known. Do not commit pictures whose terms forbid reference copies. |

The owner's Pinterest board [Notes App Design](https://www.pinterest.com/infothroaway/notes-app-design/) is the source of the first set (39 pins, catalogued 19 December 2026).

## Design principles

Consolidated from the decision log and the research on 19 December 2026. They apply to every platform. A confirmed decision can override one; nothing else may do it silently.

1. **Markdown is the durable content.** A note stays readable and editable outside Commonplace. Never inject HTML font spans or proprietary markup; preserve unknown metadata, encoding and line endings.
2. **Native by platform.** Material 3 on Android, WinUI 3 on Windows, SwiftUI on macOS. Use the platform's controls, fonts, icons, menus and input model. Shared behavior, not identical pixels.
3. **One library, several arrangements.** List, Home, Binder and Notebook are views of the same notes, never copies. A note without a placement is still in All Notes.
4. **Moving is not filing.** Layout, content and membership are separate operations. A drag never files, duplicates, edits or deletes.
5. **Return people to their place.** Preserve search query, selection, scroll and the open editor across navigation, view switches and resizing.
6. **Keep the writing surface quiet.** Two editable views only: Live Preview and Markdown source. No separate reading mode. Formatting appears as you write; chrome stays out of the page.
7. **Content carries the color.** The interface stays neutral; notes, covers, stamps and images carry the character. Accents are rare, especially in dark mode.
8. **Paper, not glass.** Surfaces should feel like paper and card. Glass belongs to chrome at most, always with a readable fallback; text never sits on blur.
9. **Motion explains something.** Use it for feedback, hierarchy or continuity. Keep it interruptible and provide a reduced-motion behavior. No custom motion runtime is required.
10. **Tokens, not magic numbers.** Use platform standard values. App-specific values live once as design tokens per component, never scattered through screens.
11. **Accessibility is acceptance.** Every control is labeled and reachable by keyboard, screen reader, large text, contrast modes and reduced motion.
12. **Every spatial action has a list path.** Anything the canvas offers must be doable from the keyboard, the list or an explicit command.
13. **Human input first, AI optional.** The product works fully without AI; AI never silently rewrites, moves or shares a note.

## Typography and color

- UI type follows the platform: SF Pro on Apple, Segoe UI Variable on Windows, Roboto Flex/Material on Android. Document type is a separate, user-adjustable system.
- Document typography uses two mechanisms: **A** semantic content roles (title, body, quote, code, caption) and **B** section overrides. Arbitrary inline font changes for selected words are not selected.
- Font direction (not a final library): neutral sans (Inter, Source Sans 3), expressive sans (Archivo, Space Grotesk), reading serif (Literata, Source Serif 4), editorial serif (Fraunces, Newsreader), matched families (IBM Plex), code (JetBrains Mono). No remote font requests; verify licenses before bundling.
- Color comes from system accents and contrast themes first. Document palettes, page tints and Wada-inspired pairings are appearance choices, checked in light, dark and high contrast. Never encode meaning in color alone.

## Motion

Prefer native primitives: Material motion on Android (expressive motion scheme when the pinned version supports it), WinUI/Composition animation on Windows, SwiftUI animation on macOS. Motion must be interruptible, must not swallow new input, and must have a non-motion alternative for essential information. Haptics are optional feedback, never the only signal.

## Platform design docs

| Platform | Read this | Detailed evidence |
|---|---|---|
| Desktop (Windows, macOS) | [DESIGN_DESKTOP.md](DESIGN_DESKTOP.md) | [DESKTOP_DESIGN_RESEARCH.md](DESKTOP_DESIGN_RESEARCH.md) |
| Mobile (Android) | [DESIGN_MOBILE.md](DESIGN_MOBILE.md) | [ANDROID_RESEARCH.md](ANDROID_RESEARCH.md), [ANDROID_HOME.md](ANDROID_HOME.md) |
| Writing, everywhere | This document + [WRITING_EXPERIENCE_RESEARCH.md](WRITING_EXPERIENCE_RESEARCH.md) | D-031 |
| List and canvas, everywhere | [LIST_AND_CANVAS.md](LIST_AND_CANVAS.md) | D-032 |

## Where the research lives

One source per category, so documents do not compete:

| Question | Source |
|---|---|
| What did we decide? | [DECISIONS.md](DECISIONS.md) — always wins |
| What is being built next? | [DEVELOPMENT_PLAN.md](DEVELOPMENT_PLAN.md) and [HANDOFF.md](HANDOFF.md) |
| What should the app look and feel like? | This document, plus the platform design docs |
| Which mistakes has the owner already caught? | [KNOWN_MISTAKES.md](KNOWN_MISTAKES.md), checked before every evaluation build |
| Why was a design chosen? Detailed evidence and links | [DESKTOP_DESIGN_RESEARCH.md](DESKTOP_DESIGN_RESEARCH.md), [WRITING_EXPERIENCE_RESEARCH.md](WRITING_EXPERIENCE_RESEARCH.md), [ANDROID_RESEARCH.md](ANDROID_RESEARCH.md), [ANDROID_HOME.md](ANDROID_HOME.md), [LIST_AND_CANVAS.md](LIST_AND_CANVAS.md) |
| What did we once propose? | [PREPLAN.md](../PREPLAN.md) (archived), [HISTORICAL_PLAN.md](HISTORICAL_PLAN.md) |

## Inspiration

### Overall aesthetic

| Picture | What to borrow | Source |
|---|---|---|
| [overall-paper-poster-01.jpg](design/inspiration/overall-paper-poster-01.jpg) | Black canvas, big white grotesk type and a paper collage with stamps and tiny labels. The Home/moodboard look at its boldest. | [Pin](https://www.pinterest.com/pin/867154103305116404/) |
| [overall-contact-sheet-01.jpg](design/inspiration/overall-contact-sheet-01.jpg) | Warm paper and black-and-white contact strips. Good for moodboard or export texture, not the writing surface. | [Pin](https://www.pinterest.com/pin/867154103305108095/) |
| [overall-photobook-01.jpg](design/inspiration/overall-photobook-01.jpg) | Deep navy pages with photo grids and tiny pagination dots. A calm, gallery-like way to show a collection. | [Pin](https://www.pinterest.com/pin/867154103305108093/) |
| [overall-photobook-02.jpg](design/inspiration/overall-photobook-02.jpg) | The same photo book, second spread: mixed image sizes on one page. | [Pin](https://www.pinterest.com/pin/867154103305108088/) |
| [overall-mini-card-01.jpg](design/inspiration/overall-mini-card-01.jpg) | A tiny editorial card with one red accent and small caption type. Useful for empty states and small labels. | [Pin](https://www.pinterest.com/pin/867154103305102440/) |
| [overall-yellow-sticky-01.jpg](design/inspiration/overall-yellow-sticky-01.jpg) | One yellow sticky, handwritten text, soft shadow. The simplest unit of the Home desk. | [Pin](https://www.pinterest.com/pin/867154103305102365/) |

### Writing

| Picture | What to borrow | Source |
|---|---|---|
| [writing-editorial-magazine-01.jpg](design/inspiration/writing-editorial-magazine-01.jpg) | Cream paper, tiny mono labels, generous margins and almost no chrome. The writing surface should feel this quiet. | [Pin](https://www.pinterest.com/pin/867154103305429886/) |
| [writing-symbol-legend-01.jpg](design/inspiration/writing-symbol-legend-01.jpg) | A hand-drawn symbol key on grid paper: a vocabulary for tasks, events, ideas and status. Borrow the idea of a notation language, not the literal icons. | [Pin](https://www.pinterest.com/pin/867154103305429493/) |
| [writing-kraft-notebook-01.jpg](design/inspiration/writing-kraft-notebook-01.jpg) | Kraft cover, yellow index tabs and pasted fragments. Notes can hold mixed material without losing the notebook feel. | [Pin](https://www.pinterest.com/pin/867154103305104592/) |
| [writing-annotation-green-01.jpg](design/inspiration/writing-annotation-green-01.jpg) | Green underline annotations over dense serif text. A model for reading marks that stay in the margin. | [Pin](https://www.pinterest.com/pin/867154103305102820/) |
| [writing-handwriting-dense-01.jpg](design/inspiration/writing-handwriting-dense-01.jpg) | Dense handwriting with real margins and two black pens. A reminder to keep line length and margins comfortable. | [Pin](https://www.pinterest.com/pin/867154103305102811/) |
| [writing-single-color-01.jpg](design/inspiration/writing-single-color-01.jpg) | One saturated color across a whole spread. A reference for a section override that changes mood without changing structure. | [Pin](https://www.pinterest.com/pin/867154103305102802/) |
| [writing-dark-surface-01.jpg](design/inspiration/writing-dark-surface-01.jpg) | A dark writing surface with muted text blocks. Reference for a dark mode that stays quiet. | [Pin](https://www.pinterest.com/pin/867154103305102722/) |

### Home and canvas

| Picture | What to borrow | Source |
|---|---|---|
| [home-paper-collage-01.jpg](design/inspiration/home-paper-collage-01.jpg) | Overlapping paper cards, soft pink and orange, small caps tags. The collage feel for Home. | [Pin](https://www.pinterest.com/pin/867154103305429883/) |
| [home-paper-stack-01.jpg](design/inspiration/home-paper-stack-01.jpg) | A stack of notes in different paper colors. Layering should read as depth, not clutter. | [Pin](https://www.pinterest.com/pin/867154103305426256/) |
| [home-sticky-cluster-01.jpg](design/inspiration/home-sticky-cluster-01.jpg) | Taped sticky notes with arrows and mixed sizes. Manual groups should feel this physical. | [Pin](https://www.pinterest.com/pin/867154103305102800/) |
| [home-pastel-stickies-01.jpg](design/inspiration/home-pastel-stickies-01.jpg) | Four pastel stickies on white with soft shadows. A minimal palette for stickies and cards. | [Pin](https://www.pinterest.com/pin/867154103305102784/) |

### List and library

| Picture | What to borrow | Source |
|---|---|---|
| [list-typewriter-index-01.jpg](design/inspiration/list-typewriter-index-01.jpg) | Yellow index paper, typewriter type, a right-aligned Close. A very legible dense index. | [Pin](https://www.pinterest.com/pin/867154103305429884/) |
| [list-mono-menu-01.jpg](design/inspiration/list-mono-menu-01.jpg) | A mono menu with city headers and a TODAY section. Section dividers and ASCII-like bullets work in lists. | [Pin](https://www.pinterest.com/pin/867154103305429711/) |
| [list-cover-grid-01.jpg](design/inspiration/list-cover-grid-01.jpg) | Colorful cover tiles on black, tagged and dense. A model for browsing a library by cover. | [Pin](https://www.pinterest.com/pin/867154103305429279/) |
| [list-stamp-grid-01.jpg](design/inspiration/list-stamp-grid-01.jpg) | A light gray browser of small colorful stamps. Small previews can carry a lot of character. | [Pin](https://www.pinterest.com/pin/867154103305104288/) |
| [list-folder-icons-01.jpg](design/inspiration/list-folder-icons-01.jpg) | Two-tone folder icons, blue and yellow. A simple, friendly folder language. | [Pin](https://www.pinterest.com/pin/867154103305102390/) |
| [list-folder-cards-01.jpg](design/inspiration/list-folder-cards-01.jpg) | Folder cards on white with note previews. Cleaner than heavy folder chrome. | [Pin](https://www.pinterest.com/pin/867154103305102386/) |

### Android

| Picture | What to borrow | Source |
|---|---|---|
| [android-library-bookshelf-01.jpg](design/inspiration/android-library-bookshelf-01.jpg) | A bookshelf app: warm covers, light gray ground, one pill button. Material can stay plain while the content carries color. | [Pin](https://www.pinterest.com/pin/867154103305434600/) |
| [android-dark-accent-01.jpg](design/inspiration/android-dark-accent-01.jpg) | Dark phone UI with one warm yellow accent. Keep accents rare in dark mode. | [Pin](https://www.pinterest.com/pin/867154103305434555/) |
| [android-library-bookshelf-02.jpg](design/inspiration/android-library-bookshelf-02.jpg) | The animated version of the bookshelf (video). Same lesson: let covers be the color. | [Pin](https://www.pinterest.com/pin/867154103305429303/) |
| [android-folder-counts-01.jpg](design/inspiration/android-folder-counts-01.jpg) | Yellow-and-black folder rows with counts. Strong contrast and counts make organization scan fast. | [Pin](https://www.pinterest.com/pin/867154103305426251/) |
| [android-trail-card-01.jpg](design/inspiration/android-trail-card-01.jpg) | A soft green map card above quiet list rows. A card can carry mood without a heavy frame. | [Pin](https://www.pinterest.com/pin/867154103305108101/) |
| [android-capture-photo-01.jpg](design/inspiration/android-capture-photo-01.jpg) | Photographing a note in the real world. Capture should start with the object, not a form. | [Pin](https://www.pinterest.com/pin/867154103305104195/) |
| [android-dark-list-01.jpg](design/inspiration/android-dark-list-01.jpg) | A dark list with yellow highlights and nested bullets. Reference for hierarchy in a dark note list. | [Pin](https://www.pinterest.com/pin/867154103305102791/) |
| [android-folder-tiles-01.jpg](design/inspiration/android-folder-tiles-01.jpg) | Vivid folder tiles on black. Color can identify folders when the list is short. | [Pin](https://www.pinterest.com/pin/867154103305102655/) |
| [android-folder-cards-01.jpg](design/inspiration/android-folder-cards-01.jpg) | A red All Notes card above purple folder rows. Color-coded organization on a small screen. | [Pin](https://www.pinterest.com/pin/867154103305102377/) |
| [android-settings-page-01.jpg](design/inspiration/android-settings-page-01.jpg) | A calm white settings page with tiny device previews and one yellow pill. A good default for settings screens. | [Pin](https://www.pinterest.com/pin/867154103305102373/) |

### Desktop

| Picture | What to borrow | Source |
|---|---|---|
| [desktop-file-browser-01.jpg](design/inspiration/desktop-file-browser-01.jpg) | A dark file browser with sidebar, thumbnails and a soft purple glow. A reference for desktop density. | [Pin](https://www.pinterest.com/pin/867154103305102420/) |
| [desktop-file-grid-01.jpg](design/inspiration/desktop-file-grid-01.jpg) | A dark grid of folder previews. Previews make a library feel inhabited. | [Pin](https://www.pinterest.com/pin/867154103305102417/) |
| [desktop-glass-folders-01.jpg](design/inspiration/desktop-glass-folders-01.jpg) | Frosted glass tiles on a gray-blue gradient. Use sparingly; glass over text is a readability risk. | [Pin](https://www.pinterest.com/pin/867154103305102410/) |
| [desktop-folder-tree-01.jpg](design/inspiration/desktop-folder-tree-01.jpg) | A light file tree with purple accents. Tree lines and indentation should stay legible at small sizes. | [Pin](https://www.pinterest.com/pin/867154103305102384/) |

### Typography and color

| Picture | What to borrow | Source |
|---|---|---|
| [type-planner-01.jpg](design/inspiration/type-planner-01.jpg) | A cream planner with vertical Japanese type and small stamps. Mixed type sizes and orientations can coexist if the grid is strict. | [Pin](https://www.pinterest.com/pin/867154103305104176/) |
| [type-grid-paper-01.jpg](design/inspiration/type-grid-paper-01.jpg) | A cream card with a faint grid. A sub-1px texture makes a surface feel like paper. | [Pin](https://www.pinterest.com/pin/867154103305102786/) |

### Motion

| Picture | What to borrow | Source |
|---|---|---|
| _none yet_ | | |
