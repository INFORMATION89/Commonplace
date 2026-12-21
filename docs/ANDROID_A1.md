# Android A1 · Find a note and return to your place

18 December 2026 · Model: GPT-6 · Owner-approved implementation batch, including the dependency upgrades below

**Deliver one separately installable Android preview.** Search a synthetic library, distinguish two similar notes, open one in the existing Android editor and return to the same place. Show the actual app on a phone-sized screen. Keep the editor integration and PSC tracks independent.

**Historical brief · Model: GPT-6.** See the [A1 results](testing/ANDROID_A1.md) and [current mobile guide](DESIGN_MOBILE.md). The original upgrade list below records the preview baseline. D-108 now sets the minimum at Android 12.

## Assignment for the Android coding session

Use a separate worktree and branch from **`042dc667dc8c7538f73c098fe0e37b9d78673312`** (combined M2 batch 6). This revision descends from the main checkout examined here and contains the required core exports. The research branch alone lacks them. Read the [Android research](ANDROID_RESEARCH.md) and this brief in the worktree. Read the base revision's project rules, handoff, active roadmap, Android notes, library spec and known mistakes. Preserve the other sessions' checkouts and history. Sign your own work with your actual model.

One session owns the Android app, Android build pins, Android CI provisioning, focused tests and corresponding docs. Keep the W1 harness, editor, Mac app, Rust core, PSC revision, file format and bridge untouched. The base is an integration snapshot, with no implied authorization to merge M2.

### 1. Establish the build and isolation

- Keep the existing Android project and application. Give the evaluation APK a distinct application ID and visible preview label, separate from the regular, W1 and instrumented apps. Verify the installed identity before launching. Use invented notes only in its private storage. Keep test fixtures out of production and never reseed over edits. Preserve existing test isolation and backup protections.
- Use [Android build instructions](../apps/android/README.md) and the pinned PSC package built by the Android job in [CI](../.github/workflows/ci.yml). Keep generated Kotlin and native outputs in a separate build directory. Verify generated names and types from this base. Do not hand-edit bindings or copy another branch's generated code.
- Upgrade compile SDK provisioning to 37.1 for the app. Keep minimum 26, target 37 and existing emulator coverage. The current integer-only Gradle setting cannot express the minor release. Use the supported minor SDK selector with catalog values. Keep SDK 37.0 available for other builds that need it.
- Google's [compatibility table](https://developer.android.com/build/releases/about-agp?hl=en) requires Android Gradle plugin 9.3.1 or newer for 37.1. The [9.3 release notes](https://developer.android.com/build/releases/agp-9-3-0-release-notes) require Gradle 9.5.0 or newer. Current pins are 9.2.1 and 9.4.1. Start with the minimum supported pair, retain wrapper checksum verification and check Kotlin compiler alignment. Prefer the stable Compose BOM. Inspect actual resolved Animation, Material and Haze versions against the research table before adding overrides.
- Use only the requested Haze blur artifact for the header experiment. [Haze's module list](https://chrisbanes.github.io/haze/latest/) separates blur from other effects. Avoid optional glass, adaptive navigation or font-provider libraries. Bundle Roboto Flex with its license and update dependency notices. If Haze blocks the build, retain the stock Material comparison and report the precise incompatibility while completing the workflow.

### 2. Reuse the existing list and session

| Existing code at the M2 base | Implementation boundary |
| --- | --- |
| `Theme.kt`, `NotesScreen.kt` | Keep existing dynamic colors, light/dark fallbacks, Material list, New Note and Recently Deleted access. Introduce Material Expressive motion and Roboto Flex weight and optical size through theme roles. Keep flexible text scaling. Use resource strings, standard controls and existing configuration. |
| `NoteStore.kt`, `core/crates/commonplace-ffi/src/lib.rs` | Consume exported `search_notes`, `list_pinned` and `group_notes`. Use the device time and local offset. Rows already expose ID, title, path, modification time and a preview through NoteHit. No search index, duplicated date logic or new pin writes. |
| `NotesSession.kt` | Hold one query and publish only current results. Coalesce pending input so obsolete scans cannot pile up ahead of saves. Keep file work on the existing writer. Search must never hold the busy flag while someone types in the editor, cancel a save or replace a newer query with a late result. |
| `NotesApp.kt` | The list leaves composition when a note opens. Retain its position above this switch. Restore by stable identity and offset where possible. Retain a surviving neighbor if the row moved out of the results. Keep existing Back and save-failure handling. |

**Preservation case.** In M2, `vault.rs` skips unreadable text in search even with an empty query. Keep the full metadata list authoritative when unfiltered. Preserve entries without previews, including the existing error path when opened. Avoid scanning all files twice per keystroke. Keep query and text out of logs.

**Visible behavior.** Search title and body using the core's every-word rule. Show pinned and date sections, a one-line preview and distinguishing folder when titles collide. Use the accessible row description for the path if space is limited. Offer Clear on zero matches. Clear search on successful creation. Preserve the user's query when creation fails. Keep the existing menu actions. Defer changed swipe semantics, new delete behavior, adaptive panes and selection toolbars.

**Motion and surfaces.** Compare the same scrolling list under a stock Material header and a Haze header. Use library defaults and reduced-motion behavior. Keep the plain header where contrast or performance suffers. No settings screen for this comparison, custom shaders, screenshots of notes or handmade gesture tracking.

### 3. Demonstrate and stop

1. Seed two synthetic notes called “Trip” in different folders, with the same opening line and “charger” later in each. Include enough other matching rows to scroll. Search, open the intended note, return and verify query and position. Edit away one match and confirm the refreshed list stays usable.
2. Extend existing session and screen tests for rapid query replacement, clearing zero results and retaining a non-text entry in All Notes. Check that opening while a search finishes accepts the first typed character. Reuse existing save and recovery coverage.
3. Run the documented Android build, lint and device tests. Check the preview at large text size, with TalkBack, dark and light appearance, reduced motion and rotation in the same walkthrough. Record the device or emulator and disclose anything untested. Preserve all required CI jobs. Avoid duplicate full runs.
4. Return the separate preview APK, short comparison evidence, exact revision, checks and limitations. Update the handoff on the implementation branch. Stop for independent review. No sync, real libraries, merge or release.

## Local setup findings

This Mac has PowerShell, JDK 21, SDK platforms 37.0 and 37.1 and build tools 36.0.0. At inspection the default SDK lacked NDK 28.2.13676358, the default Rust toolchain listed only the Mac target, cargo-ndk was missing from the default Cargo bin directory and the default PSC AAR was absent. Check existing configured paths first. Provision missing prerequisites per the Android README or use the existing Android CI environment. These findings are from inspection only. The upgraded build and APK have yet to be tested.
