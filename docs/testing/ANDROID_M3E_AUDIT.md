# Android interface audit · Material 3 Expressive

19 December 2026 · Model: SubQ Savant 1.4 Free

Read-only audit of the Android app's interface code on `main` (`71ce98e`) against
Material 3 Expressive and the Android design docs. Checked by reading the code;
the app builds and tests in CI, and nothing here is a device screenshot.

## What is in place

- **Typography.** Every Material type role is mapped to the bundled Roboto Flex,
  all 15 baseline roles and all 15 emphasized ones (`Typography` in material3
  1.5.0). Weight and optical size come from each role, so system text scaling
  still applies.
- **Spacing.** One named scale in `Spacing` (4, 8, 16, 24, 32 dp, the M3 steps).
  No literal dp or sp outside that file except the `0.dp` initial value, and no
  arithmetic on tokens.
- **Shape, colour and motion.** No inline corner radii, hard-coded colours or
  hand-written durations: the app uses `MaterialTheme` roles and the expressive
  motion scheme. Dynamic colour is always on now that Android 12 is the minimum
  (D-108).
- **Components.** Small top app bar with a subtitle, extended FAB that collapses
  on scroll, `ListItem` rows, `DropdownMenu`, `AlertDialog`, `Snackbar`,
  `SwipeToDismissBox` for row actions, and one shared `EmptyState`.
- **Haze.** Preview-only (`preview_blur` is true only in the A1/A2 previews, per
  the A1 device evidence). It is applied to one small stationary surface, the
  library header, and the scrolling list is its source, so the blur samples real
  content. The stock surface is the fallback when blur is unavailable.
- **Accessibility.** Icon buttons carry content descriptions (the back arrow,
  More, Recently Deleted, New note), group headings use heading semantics, the
  count is a polite live region, and each row's full path is its state
  description.

## Deliberate deviations

- The library search stays an inline search-styled field instead of the M3
  search bar or search view, so the query and results stay visible while typing
  (search continuity in [DESIGN_MOBILE](DESIGN_MOBILE.md)).
- The library list keeps the baseline `ListItem` rather than the expressive
  segmented list: a dense notes library, with dividers allowed for an
  uncontained list.
- The FAB is the extended (labelled) FAB for the single primary action.

## Minor, recorded

- The search field's leading icon is decorative (`null`) and the field relies on
  its placeholder; a semantic label would read better in TalkBack.
- The XML launch theme is a platform theme, not a Material 3 one; it only paints
  the window before Compose draws.
- The Android development plan still said "Maintain API 26" after D-108 raised
  the minimum to Android 12; corrected in the same change as this audit.

## Verification

- `git grep` against `main` for literal dp/sp, token arithmetic, inline shapes,
  colours, durations and unlabelled icons: the only hits are the `0.dp` initial
  value and the decorative search icon.
- The Android build, lint and instrumented tests run in CI on the API 31 and API
  37 emulators; large-text, TalkBack and device appearance checks remain an
  owner device task.
