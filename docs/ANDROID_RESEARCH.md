# Commonplace on Android

18 December 2026 · Model: GPT-6 · Research and recommendations for review

**Current scope · Model: GPT-6.** [A1](ANDROID_A1.md) covered the library, [L1](ANDROID_LIST_L1.md) its group headings and [A2](ANDROID_A2.md) the editor. D-106 through D-108 in [Decisions](DECISIONS.md) supersede the historical dependency baseline below. Read [mobile design](DESIGN_MOBILE.md) for current interaction guidance.

**Start with the trip from a search result into a note and back.** On a phone, every trip replaces the list with the editor. Keeping the query, selected note and scroll position makes the library feel continuous. On a wider screen the same selection can stay beside the list. This is a useful first test of navigation, typography and motion together.

The original A1 comparison considered native Material 3 Expressive, local Roboto Flex, Android motion and Haze. Later preview results and approval limits are recorded in the [handoff log](HANDOFF_LOG.md).

See [A2 writing research](ANDROID_A2.md) for the follow-up to A1, including keyboard behavior, the shared editor connection and saving. The [modern Android supplement](ANDROID_A2_MODERN.md) prioritizes Android 15–18 and records what the platform can handle. The owner approved A2 and AndroidX WebKit.

See [Android Home](ANDROID_HOME.md) for the freeform canvas comparison and proposed phone interactions. Home remains research outside A2.

## Where the requirements come from

Read the [active roadmap](DEVELOPMENT_PLAN.md), [desktop direction](DESKTOP_DESIGN_RESEARCH.md) and [writing research](WRITING_EXPERIENCE_RESEARCH.md) alongside the newer M2 work. The main checkout at `badcaf2` predates several owner decisions. The following links preserve the combined Mac and editor revision `042dc66` so a later session can reproduce this comparison.

- [Library behavior](https://github.com/INFORMATION89/Commonplace/blob/042dc667dc8c7538f73c098fe0e37b9d78673312/docs/specs/LIBRARY_UI.md) defines search, touch actions, keyboard focus, pins and grouping.
- [Editor host agreement](https://github.com/INFORMATION89/Commonplace/blob/042dc667dc8c7538f73c098fe0e37b9d78673312/docs/specs/EDITOR_HOST.md) assigns the open text, selection and undo to the editor, saving decisions to the host and durable writes to Rust. Its approval covers an evaluation library.
- [Decisions through D-092](https://github.com/INFORMATION89/Commonplace/blob/042dc667dc8c7538f73c098fe0e37b9d78673312/docs/DECISIONS.md) refine earlier proposals. Check [previous mistakes](https://github.com/INFORMATION89/Commonplace/blob/042dc667dc8c7538f73c098fe0e37b9d78673312/docs/KNOWN_MISTAKES.md) before each batch. Mac-specific styling and shortcuts stay platform-specific.
- [W1 evidence](https://github.com/INFORMATION89/Commonplace/blob/042dc667dc8c7538f73c098fe0e37b9d78673312/docs/testing/W1_COMPLETION.md) covers simulated Android typing, selection, rotation, dark appearance and source switching. The [preview](https://github.com/INFORMATION89/Commonplace/blob/042dc667dc8c7538f73c098fe0e37b9d78673312/apps/android/w1/README.md) discards edits and has no host bridge. The [existing Android app](../apps/android/README.md) separately has local saves and Recently Deleted. An integrated editor still needs proof.

## What mobile references teach us

These observations come from product documentation and release notes. Craft's iPhone and iPad examples describe Apple platforms. No hands-on comparison was performed.

| Moment | Evidence | Recommendation for Commonplace |
| --- | --- | --- |
| Capture a thought | [Craft 3.2.6](https://www.craft.do/blog/craft-update-3-2-6) highlights creation at the bottom of the phone screen. [Notion mobile](https://www.notion.com/en-us/help/workspaces-on-mobile) keeps navigation available along the bottom. | Give New Note one prominent Material action in the library. Open directly into writing. Clear search on creation as the library spec requires. Avoid an extra destination picker for an ordinary note. |
| Decide where to go | [Craft 3.4.2](https://www.craft.do/blog/craft-update-3-4-2) lets people hide sections on iPhone Home and in the iPad sidebar. | Keep All Notes immediately accessible. Preserve the distinction between the complete library and the future personal desk. Only introduce persistent navigation when there are enough actual destinations to justify the space. |
| Capture from another app | [Craft 3.7.4](https://www.craft.do/blog/craft-update-3-7-4) lets the iOS share sheet target a specific document or day. | Later, evaluate Android sharing into a new note first. Appending to an existing note raises a conflict risk if it is already open. Resolve ownership and attachment handling before promising it. Daily Notes is a reference feature. |
| Find and organize | [Apple Notes on iPhone](https://support.apple.com/en-asia/guide/iphone/ipha61270292/ios) combines pinned notes with row gestures. | Show the pinned group above dates. Keep long press and accessible alternatives for every swipe action. Preserve Undo even if navigation changes. |
| Write with the keyboard up | [Obsidian mobile](https://help.obsidian.md/mobile) switches between navigation and an editing toolbar. Extra actions scroll horizontally. Version [1.16](https://x.com/obsdmd/status/2135502483074281720) moves them into panels that replace the keyboard. Craft offers configurable insertion shortcuts in [3.2.6](https://www.craft.do/blog/craft-update-3-2-6). | Keep common actions in stable positions. Preserve the approved floating or keyboard-adjacent placement choice. Put overflow behind a labeled control so discovery never depends on a sideways swipe. |
| Personalize a workspace | [Craft customization](https://www.craft.do/customize) gives pages and cards distinct identities. | Keep page appearance separate from Android controls. Preserve the future Home, Section and Notebook hierarchy. Changing presentation must leave the note and its location intact. |

### Walking through the proposed app

1. **Find.** Search stays with the list. Use the shared plain-text preview and every-word matching across title and content (D-054). Keep search within a note separate. Show title, one preview line and path when space permits. Use core pin order and date groups (D-056, D-059). Check the selected branch exposes these functions to Android before assigning work. Avoid a Kotlin copy of the rules.
2. **Open and return.** Use Android's [adaptive list-detail pattern](https://developer.android.com/develop/ui/compose/layouts/adaptive/list-detail). Let available width determine how many panes fit, including split screen. Keep one selected note when resizing. Back should dismiss the active overlay or keyboard before leaving the note. Returning to the list restores context. Check any additional adaptive library with the owner before adding it.
3. **Write.** Keep a single editable title in the shared page. The native app bar holds navigation, save status and overflow. Preserve Live Preview and editable Markdown source, selection, and Undo. Under D-107, slash stays literal. Check image and table support against the preview results. Use the shared D-051 appearance choices. For fast style changes use the newest pending choice per property (D-092). Verify the keyboard never covers the caret. Recheck W1's known long-press issue at the edge of styled text.
4. **Focus.** Preserve the three choices in D-082, including paragraph emphasis and typewriter scrolling. D-089 supersedes the floating Mac exit. Try a standard exit action in a stable toolbar slot on Android. Keep errors and Undo available with the rest of the interface hidden.
5. **Organize.** Pinning should move one row. Unpinning returns it to its date. Deletion moves it to Recently Deleted and Undo restores its position. The touch spec calls for revealing Delete and Pin together and full-swipe deletion. D-090 adds Mac preferences. Android customization remains open.

**One unresolved interaction.** Android's [SwipeToDismissBox](https://developer.android.com/develop/ui/compose/touch-input/user-interactions/swipe-to-dismiss?hl=en) documents directional actions. The [two-action reveal control](https://developer.android.com/reference/kotlin/androidx/wear/compose/material3/SwipeToReveal.composable) is for Wear OS. Neither establishes the complete phone interaction above. Keep menu actions available in the first preview. Before implementing gestures, verify a maintained phone option or seek approval for a simpler mapping. Avoid writing our own drag physics or silently changing destructive gestures.

## Where Commonplace can improve the mobile workflow

Proposals for review · Model: GPT-6

**First priority — make a wrong guess cheap.** Two notes can have the same title and nearly identical opening lines. A user may need to open several results before finding the right one. The useful measure is how often they have to repeat a search or scroll back to their place.

### Find the right note on the second try

Try two synthetic notes titled “Trip”, one in Family and one in Work. Both start with “Packing list”. Search for “charger” from well down a long list.

- **Before opening.** When titles collide, give the distinguishing folder priority over generic preview text. Keep the full path available to accessibility services. Use existing row information. Avoid an extra file read on every keystroke. If paths also match or are unavailable, keep the ordinary preview.
- **After opening.** Suppose editing the first note removes its only match. On return, keep the query and show the updated results. Restore the previous visible note by identity if it still matches, otherwise keep a surviving neighbor in view. A numeric row position alone can point to a different note after a save changes date order.
- **If the last match disappears.** Keep the query visible with a clear action. Distinguish an empty result from an empty library. The existing New Note action still clears search. Never turn the search terms into note text automatically.

**Trade-off.** Showing a folder costs preview space on small screens. Compare the existing row with the folder-first variant at large text size. Only use the variant if the two notes become easier to distinguish. Matching excerpts deeper in the note could help later, but D-054 supplies a preview. Defer changes to the core search contract.

### Keep writing through a change of tools

Select a phrase near the bottom of a long note, open formatting, apply emphasis and continue typing. Then repeat with an external keyboard.

- Keep the common actions in the same order in both approved toolbar placements. Move infrequent commands to a labeled overflow menu before shrinking controls or covering the caret.
- Let the system selection menu handle clipboard actions. Avoid presenting a second copy of Cut, Copy and Paste beside it. Preserve the editor selection when opening a native menu and restore editing focus on dismissal.
- When the keyboard closes, retain the current paragraph in view. Reuse the editor's existing position handling. If the host cannot preserve selection through a menu, record that as a bridge limitation before designing a workaround.

**Success means** the user selects the phrase once, the intended range changes, one Undo reverses the formatting and the paragraph stays visible. This single exercise covers the known styled-word boundary issue and the risk of native controls losing editor focus.

### Make a mistake easy to reverse

Try deleting a pinned search result, opening another note and choosing Undo while the keyboard is visible. Keep one native message reachable above the keyboard. Restoring the deleted item should leave the current note and its selection alone. Refresh the list from the core so current pin and search rules determine where the item appears. Verify what the core retains about pins before promising exact restoration. If a save or restore fails, keep the recovery action accessible even after a transient message expires.

### Spend motion and blur where they explain something

| Change | What the user should be able to follow | Simplest treatment to try |
| --- | --- | --- |
| Pin while scrolled far down | The action succeeded without losing the next note | Animate visible rows settling. Keep the viewport steady and announce the change. Avoid scrolling to the top automatically. |
| Open a note on a tablet | Which result owns the visible editor | Keep the selected row highlighted. Change only the detail pane. |
| Scroll under the library header | Where the fixed controls end and the list begins | Compare Material's scrolled surface with Haze on the header. Keep the plain surface if moving text competes with the search field. |
| Change document appearance | How the current paragraph looks with the new setting | Keep the reading position and apply the latest choice per property. Avoid restarting a screen transition for each slider step. |

**Batch boundary.** Start with the two “Trip” notes in the library preview. Reuse the formatting exercise in the editor session. Save deletion and Undo for the independently reviewed integration batch. These are focused scenarios for existing checks, with no new test framework or settings.

## Native tools and versions

Snapshot on 18 December 2026. “Latest” here means stable releases. The [project catalog](../apps/android/gradle/libs.versions.toml) and cached Compose dependency table establish the baseline. The proposed combination has yet to be built.

| Area | Original comparison baseline | Candidate and reason |
| --- | --- | --- |
| Android SDK | Minimum 26, compile 37.0, target 37 | Compile against 37.1, already installed locally. Keep minimum and target unchanged for this experiment. Check CI provision and build tooling together. |
| Compose | BOM 2026.09.00 | Start with Google's [BOM 2026.12.00](https://developer.android.com/develop/ui/compose/bom). Inspect the resolved versions before deciding if a newer table or explicit override is needed. |
| Motion | Animation 1.12.1 | [Compose Animation 1.13.1](https://developer.android.com/jetpack/androidx/releases/compose-animation) for transitions. Use Material's [expressive motion scheme](https://developer.android.com/reference/kotlin/androidx/compose/material3/MotionScheme.html) for timing and springs. |
| Components | Material 3 1.4.0 | [Material 3 1.5.0](https://developer.android.com/jetpack/androidx/releases/compose-material3) brings more Expressive controls to stable status. Check individual annotations. [Google’s release overview](https://developer.android.com/blog/posts/jetpack-compose-november-2026-release?hl=en) covers app bars, toggles and sliders. |
| Surfaces | Haze absent | [Haze 2.3.0 changelog](https://github.com/chrisbanes/haze/blob/main/CHANGELOG.md) requires compile SDK 37.1 or later and minimum 24. Its Compose Multiplatform baseline is 1.13.0. Verify resolved Android artifacts, Kotlin compatibility and licenses before adoption. |

### What we can leave to the libraries

- **Motion.** Start with built-in interactions. Use stable note identities and [list item animation](https://developer.android.com/develop/ui/compose/lists) for insertion, movement and removal. Avoid animating the entire list on pin. Interrupt an old transition when an action reverses. With reduced motion, remove travel and respect disabled animations. Keep the save label in a fixed slot. No separate animation engine or per-screen spring values.
- **Blur and glass.** Try one scrolling list header using Haze's supported blur and tint. Compare with a standard Material surface on the same screen. Haze 2.3.0 already handles Android layer reuse for merged glass and improves fallback rendering during scrolling. Leave shader code, caching and refraction to Haze. Its [performance guide](https://chrisbanes.github.io/haze/2.3.0/performance/) favors small affected areas. Avoid effects on every row.
- **Fallback.** The experimental native window backdrop in [Haze core concepts](https://chrisbanes.github.io/haze/2.3.0/core-concepts/) has a separate full SDK 37.2 runtime requirement. Start with a Compose source. Use an opaque Material surface if contrast, performance or source capture fails. A list header working over Compose does not prove a toolbar can sample the editor WebView. Never capture note screenshots to simulate blur.
- **Typography.** Bundle Roboto Flex locally with its license. [Compose variable fonts](https://developer.android.com/develop/ui/compose/text/fonts) work from API 26. Map weight to Material emphasis and optical size to scaled type. Evaluate grade for selected labels where changing width would shift controls. Leave width at its default until a real layout calls for it. Preserve system text scaling and language fallback. Keep the editor's user-selected fonts independent.
- **Color.** Use Material roles for surfaces, content and selection. The existing Android theme already follows system dynamic color on Android 12 and later. Check both light and dark defaults. D-091's Expressive page tint is a document appearance choice separate from Material 3 Expressive.

## Independent work batches for review

Historical planning options. Use the [Android sequence](ANDROID_DEVELOPMENT_PLAN.md#proposed-delivery-sequence) and preview results before assigning work.

| Batch and owner | Deliverable | Focused evidence |
| --- | --- | --- |
| Android library session | Own Android build settings, theme and list. Verify the version set once, then show search → open synthetic note → return, including an empty result. Compare one Haze header with standard Material. | One phone walkthrough, resize with a selection, large text and TalkBack actions, light/dark contrast and reduced motion. Check scrolling with the effect on a physical device when available. |
| Editor session, in parallel | Use the existing isolated W1 preview to check touch selection, keyboard placement, source round-trip and rotation against the shared editor revision. Keep app files, build pins and bridge unchanged. | Record only gaps beyond existing W1 evidence, especially Gboard composition and styled-word boundaries. |
| Android integration session, after both | Connect the agreed editor revision to the native host in a synthetic library. Check the existing save path before introducing creation, destructive actions or persistent changes. | Open, type, switch notes, reopen and verify preservation. Storage, recovery and sync changes require their full existing regression and independent review gates. |

Use one integration owner for shared files. Before coding, agree on a revision containing the required core and editor work, confirm the dependency changes and identify any missing host capability. Keep PSC work on its own track. Retain required build, test and CI checks. No production libraries or credentials in the previews.
