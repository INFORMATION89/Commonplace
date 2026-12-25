# Android Home · A freeform desk on a phone

18 December 2026 · Model: GPT-6 · Design research for owner review

**Keep the arrangement. Change how much of it is visible.** A phone should open on a useful, readable part of the desk. Give people a one-handed way to jump to another part and an easy way back. They should never have to rearrange the desk just to read it.

[Desktop direction and D-032](DESKTOP_DESIGN_RESEARCH.md) establish a personal Home canvas, a structured Section bookshelf, a contained Notebook canvas and connected library lists. The [active roadmap](DEVELOPMENT_PLAN.md) allows a separate feasibility prototype after approval. The phone interaction below is a proposal. A2 remains the writing assignment. No layout format, sync model, new dependency or production Home implementation is authorized here.

The owner confirmed that [List and Canvas](LIST_AND_CANVAS.md) both remain available on Android and desktop. Continue developing All Notes alongside this research. The word “List” in the sketch opens the full library.

## What the phone would show

See [Home across devices](LIST_AND_CANVAS.md#home-across-devices) for shared choices and the [desktop comparison](DESKTOP_DESIGN_RESEARCH.md#desktop-canvas-controls). Model: GPT-6.

Imagine Architecture and Personal at the top of the desk, a manually arranged group below them and a loose reference farther right. The outlines show the same content at two scales. The user chose these positions. They are not mandatory sections.

~~~text
Overview of the whole desk                Phone focused on This week

  [Architecture]      [Personal]          ┌────────────────────────────┐
                                          │ Home ▾       Search   List │
  ┌─ This week ─────────────┐             │                            │
  │ [Site visit]            │             │  This week                 │
  │             [Materials] │  [Photo]    │  ┌──────────────┐          │
  └─────────────────────────┘             │  │ Site visit   │          │
                                          │  │ Bring plans │          │
  [Loose thought]                         │  └──────────────┘          │
                                          │         ┌───────────────┐  │
                                          │         │ Materials     │  │
                                          │         │ Oak or ash?   │  │
                                          │         └───────────────┘  │
                                          │                            │
                                          │ Fit desk        + New note │
                                          └────────────────────────────┘
~~~

The earlier sectioned Home sketch made the sections and notes look like a fixed feed. This proposal preserves empty space, uneven placement and the relationship between nearby items. **All Notes** remains the complete, searchable library. A separate Tasks tab, fixed section row and permanent miniature map are unnecessary for the first comparison.

## How the references handle small screens

These are documented behaviors, not hands-on tests. Apple examples inform interaction design. They do not establish Android support.

| Reference | What the source establishes | What to take into Commonplace |
| --- | --- | --- |
| [Obsidian Canvas on mobile](https://obsidian.md/help/Plugins/Canvas) | Drag pans, pinch zooms, hold enables manipulation. Tapping selects a card and reveals actions including zoom to selection and edit. | Keep familiar movement and a visible way to focus an item. Compare direct opening with selection first. Commonplace users may open notes more often than they edit the layout. |
| [Milanote on iPhone and Android](https://help.milanote.com/en/articles/2966365-milanote-iphone-android-apps) | Double-tap opens a board. Holding and dragging repositions content. Quick Notes lets people postpone organizing. Its mobile guide says board editing requires connectivity. | Make ordinary capture work offline through the existing notes workflow. Avoid requiring a precise drop or a second tap to start writing. |
| [Allume](https://allume.com/) and [updates](https://allume.com/updates/) | Nested boards and an Inbox separate collecting from arranging. Long breadcrumb trails can collapse into a menu of hidden steps. | Let the current title expose the path Home → Architecture → Material studies. Keep Section and Notebook distinct. A collapsed path avoids a long horizontal strip on a phone. |
| [Craft on iPhone](https://www.craft.do/blog/craft-update-3-4-2) and [folder identity](https://www.craft.do/blog/craft-update-3-4-4) | Optional Home sections can be hidden. Folder icons and colors help distinguish places. | Let a section keep a recognizable icon and name at different scales. Keep color secondary to text. Craft's evidence here concerns navigation and identity, not mobile whiteboard gestures. |
| [Apple Freeform scenes on iPhone](https://support.apple.com/guide/iphone/navigate-and-present-scenes-iphbe64aa259/27/ios/27) | Named views let people return to selected board regions. | Use the names people already gave groups and sections as jump targets. Avoid asking them to create or maintain a second set of bookmarks. |
| [Miro mobile](https://help.miro.com/hc/en-us/articles/360017572834-Mobile-app) | Boards open in a browsing state to prevent unintended moves. It offers one-finger zoom with a double tap and vertical drag. | Give panning priority over movement. Expose Fit desk and a destination picker for one-handed use before adding less discoverable gestures. |

## Three options, judged on the same tasks

| Phone presentation | Find a familiar neighbor | Reach a distant object | Read with large text | Risk |
| --- | --- | --- | --- | --- |
| Fit the entire canvas on every visit | Strong overview | Often needs repeated zoom | Small labels compete | An outlying object can shrink the useful area to a dot. |
| Reflow everything into a vertical feed | Loses spatial cues | Scroll or search | Strong | Two arrangements to learn. A move in the feed has no clear spatial meaning. |
| **Readable region with Fit desk and named jumps** | Keeps familiar positions | One menu and a destination tap | Native destination list and full editor | Needs clear cues for objects beyond the screen and a predictable return. |

Try the third option first. The existing library already answers “Which notes do I have?” Home should answer “Where did I leave the things I was working with?”

## Five interactions worth testing

### 1. Start somewhere recognizable

- Use the [empty desk choices](LIST_AND_CANVAS.md#home-across-devices). On a phone keep New note in thumb reach, Place from library in the empty area and All Notes available from the top bar.
- For the first visit to an existing desk, show the whole arrangement if readable. Otherwise show an overview with legible group and section targets and a visible invitation to choose a place. Never guess that the cluster nearest the coordinate origin is the most important.
- On return, keep the last useful location on that device. During rotation or a fold, preserve the item under the center of the unobscured area and adapt the surrounding view. Do not stretch the canvas or reset to Fit. For a prototype, hold this in memory only.
- A distant stray card must not reduce the default reading scale. Fit desk is a deliberate action. Offer **Return to previous view** after Fit or a jump. Ordinary pans do not create a long Back history.

### 2. Get across a large desk with one hand

Tap **Home ▾** for a native sheet with Fit desk, named groups, sections and loose objects already placed here. Use visible names and types. When there are no named groups, loose objects still provide destinations. Tapping a destination centers it. The sheet locates objects on this desk. **All Notes** searches the library, including notes never placed on Home.

A person who remembers the name but not the location can use A1 search → **Show on canvas**. If the page only lives in a notebook, offer **Open in notebook** or show the existing container. If there is no placement, say so and keep Open available. Returning restores the query, selected result and list position. No search, jump or view change may create a card.

### 3. Zoom without making the desk unreadable

| What fits | Render | Tap behavior |
| --- | --- | --- |
| Whole desk | Prioritize named group outlines, section icons and names. Preserve positions of smaller items as shapes. | Tap a labeled region to frame it. For crowded objects offer the destination sheet. |
| Working area | Show recognizable note titles and section covers. Hide preview lines before labels collide. | Tap an individually targetable note to enter the A2 editor. Tap a section to open its shelf. |
| Close view | Add the available preview and relevant context, keeping the sticky's footprint consistent. | Open the same note. Edit in the existing full-size editor so the keyboard never has to resize a tiny text field on the canvas. |

Use the space available at the current text scale to choose detail. Keep controls and labels at accessible sizes. Do not scale every text glyph and touch target down with the artwork. Avoid inventing hardcoded zoom breakpoints or silently grouping objects. A labeled region looks and acts differently from an actionable card. If people hesitate about tapping, compare a consistent selection-first approach with an explicit Open action.

### 4. Pan confidently, arrange deliberately

| Input | Expected result |
| --- | --- |
| Drag from the background or across a note before holding | Pan the desk. No accidental move, opening or text selection. |
| Pinch over an object | Keep that point under the fingers. Ignore rotation. A second pointer cancels a pending hold. |
| Hold an item, then drag | Give standard feedback when movement begins. Preview its new position. Commit once on release and offer Undo. Cancellation restores the starting position. |
| Hold and release without dragging, or use the item's actions | Offer Open, Focus and Move. A non-dragging alternative lets a person select Move, navigate and confirm **Place here**. Make Cancel available throughout. |
| Drag over a section or across a group outline | Only change visual position. Filing, membership, duplication and deleting a note require explicit decisions. |
| Commit Android Back | Dismiss a sheet or pending move, then return from a focused detour or child destination. Preserve the previous view. A cancelled Back gesture changes nothing. |

**A difficult case:** move a sticky from one end of a large desk to the other. Holding it while panning and zooming is awkward on a phone. Try **Move → This week → Place here** using the same destination picker. The target is a view of the desk. The action does not automatically join a group or file the note. For TalkBack, add named directional adjustments and an announced confirmation. This also serves people using one hand.

### 5. Capture without disturbing the arrangement

Keep **New note** within thumb reach. Start writing through the existing editor immediately, without a folder dialog. On return, keep the previous view and offer a distinct **Place on desk** action. A note left unplaced is still in All Notes. A later **New sticky here** action could make location intentional from the start. That requires agreement on sticky identity and how references work.

This is a decision for the owner. Automatic placement makes every new note visible but can cover an existing arrangement. Explicit placement adds a step for people who want everything on the desk. **Recommendation:** ordinary New note captures to the library and offers placement. Only an explicit spatial action places directly. No separate Inbox, file format or synced location is needed to compare the two experiences with synthetic examples.

## Native Android feasibility and boundaries

A1 reports Compose BOM 2026.12.00, UI 1.13.1 and Material 3 1.5.0. Confirm the resolved Foundation version before implementation. Compare [custom layout](https://developer.android.com/develop/ui/compose/layouts/custom) with the [TalkBack traversal order](https://developer.android.com/develop/ui/compose/accessibility/traversal) for overlapping cards.

- Start with Compose [transform gestures](https://developer.android.com/develop/ui/compose/touch-input/pointer-input/multi-touch) and its [centroid-aware state](https://developer.android.com/reference/kotlin/androidx/compose/foundation/gestures/rememberTransformableState.composable). The library detects motion. Commonplace must still decide which gesture wins, what stays under the fingers and where objects appear. Keep one transform for positioning and hit testing. Test these decisions before evaluating another library.
- Prefer actual Compose controls for objects and actions. Keep the top bar, sheet and capture control outside the zoomed surface. Expose [accessibility actions](https://developer.android.com/develop/ui/compose/accessibility/semantics) for complex gestures and a descriptive destination list. TalkBack users must be able to locate, open and reposition an item without pinch or drag. Respect [system edge gestures](https://developer.android.com/develop/ui/views/touch-and-input/gestures/gesturenav) and reduced motion.
- Start with stock Material surfaces. Try Haze only for a small stationary control if contrast and frame timing justify it. Avoid a moving blur layer per card. Keep the WebView confined to the editor.
- Keep shared object positions conceptually separate from temporary local view position. Switching devices should never rearrange anything. Storage, synchronization, conflict resolution, coordinate units and which placements are shared remain open. Preserve D-010 and D-011. Layout Undo and text Undo must have distinct effects.

## Smallest useful experiment after approval

Use one synthetic desk and the same notes across comparisons. Include Architecture and Personal sections, a This week group, overlapping notes, a far-away reference, two notes with the same title and one note without a placement. Keep the arrangement in memory. Start with the existing A1 list and A2 editor as workflow references. Do not integrate writes into either branch.

1. **Find and return.** Locate a far-away reference using the overview and then using the named destinations. Record repeat pinches, wrong openings and whether the person can return to the prior view.
2. **Open versus move.** Compare tap-to-open against tap-to-select on the same crowded desk. Record unintended moves and unexpected openings. Reject any behavior in which a normal pan changes placement.
3. **Capture and place.** Try both capture choices. Ask the person where a note should appear before returning from the editor. Check that it remains findable and that no duplicate was created.
4. **Reach without gestures.** Use the destination sheet, TalkBack and large text to open and reposition a note. Resize mid-task. Confirm Undo restores its original location and filing remains unchanged.

A short phone walkthrough and one wider-window comparison should settle the first design questions. Report observed behavior separately from these hypotheses. Defer saved scenes, an always-on minimap, multi-select, board export, advanced decoration and persistent layouts until the basic interaction has evidence.

## Follow-up · Where else is this note?

[Board search in Miro](https://help.miro.com/hc/en-us/articles/360018109534-Searching-text-on-the-board) takes a result directly to the matching object. [Milanote synced notes](https://help.milanote.com/en/articles/5147264-synced-notes) expose the other boards where related copies appear. These patterns suggest a way to make the connection between List and Canvas understandable without asking someone to remember where they arranged a note.

**Proposed experiment.** Use one synthetic Work/Trip note with three scenarios. With zero placements, keep Open available and offer placement only as an explicit action. With one, Show on canvas jumps directly there. With several, show a short native list of locations, such as Home › This week and Work › Travel. On return, restore the original search. Search should still show one result for the note, however many locations the experiment displays.

Compare two actions in the same walkthrough. **Move on desk** changes the current placement only. **Remove from desk** leaves the note visible in All Notes and any other placement. Keep Delete note out of the placement menu in the experiment. Ask the participant what will remain before they act, then verify that List and the other location match that expectation. If a rename, conflict or missing identity makes the target ambiguous, do not bind by title. Stable identity and persistence remain separate design decisions. This test uses invented data in memory only and is outside L1 and A2.
