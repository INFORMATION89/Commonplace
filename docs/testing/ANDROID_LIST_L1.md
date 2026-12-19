# Android List L1 review

2026-12-19 · Model: GPT-6 (version not exposed)

The APK is the synthetic-note **Commonplace A1 Preview** (`org.commonplace.android.a1`).
It updates an existing A1 installation. Install on a dedicated evaluation emulator with
`pwsh apps/android/build.ps1 -A1 -Install -Serial <serial>`. Setup and the stock header
launch command are in the [Android README](../../apps/android/README.md#a1-evaluation-preview).

| Revision | Commit |
| --- | --- |
| A1 base | `3a2eae067a16d53fd05db57a84fe8e6361fac871` |
| L1 implementation and tests | `00083342e13297b80ef869cfd4bb5e63cde7777e` |

The preview APK's SHA-256 is
`96d56bca26829afdaca863cc83fb414c5f7ffe66800fe29821d7285578dd810a`.
The before captures use the checkpointed A1 APK with SHA-256
`101e5b65dc11203a471b90454a83d7d155876068afef6ac528c1009c165f58f4`.

## What to try

1. Scroll through Pinned, Today and the older sections. The heading stays under the
   app bar and search. The next heading pushes it out. Tap a heading and start a drag on it.
2. Search for **charger**, dismiss the keyboard and scroll to the two **Trip** rows.
   **Family** and **Work** appear above the previews. Open **Work**, then go back.
3. In the disposable library, edit Work/Trip to remove **charger** and go back.
   Family/Trip stays in view. Clear the query to return to the beginning of All Notes.

L1 uses Compose Foundation 1.13.1 native sticky headings, Material surface roles and the
app's Roboto Flex typography. Titles and folders can wrap to two lines. Previews use
one line, and the row includes its full path in the accessibility description.
The List preserves the scroll offset for a surviving anchor and uses a nearby visible
note if the anchor vanishes. The header's measured height places the list viewport.
[Compose Foundation 1.13.1](https://developer.android.com/jetpack/androidx/releases/compose-foundation#1.13.1) ·
[LazyListScope](https://developer.android.com/reference/kotlin/androidx/compose/foundation/lazy/LazyListScope)

## Verification

- `pwsh apps/android/build.ps1 -A1 -Test -DeviceTest -Install -Serial <serial>`
  passed. Both ARM64 and x86_64 native libraries were packaged. Debug and A1 lint
  reported zero issues. All 23 app tests passed on Android 17 (API 37, ARM64).
  The two L1 tests cover heading persistence and handoff between sections, tapping a
  heading, duplicate titles, returning to the same search scroll position, a lost
  match and clearing search.
- Android 17 rendered checks used a Pixel 7 profile. The heading tap and Work/Trip
  round trip left the search screenshot byte-identical. The query and Results heading
  survived rotation. Both Haze and stock header modes rendered. At 360 dp, dark theme
  and 160% text, both Trip folders were readable and the final result cleared the
  New note button. Tab followed by Ctrl+F focused the search field at that size.
  At the default size, Tab focused a pinned note, Enter opened it and Back returned
  to All Notes.
- Android 16 (API 36, ARM64), Pixel 5 profile. The same signed A1 APK launched with
  26 notes and showed a single sticky Results heading after scrolling through 21 matches.
  A drag that began on the heading scrolled the results.
- The evidence includes before and after screenshots for the initial List, a scrolled
  date group, and the deep search. Additional L1 captures show the stock surface,
  landscape and narrow dark layout. The screenshots and APK accompany the local review.

## Limits and next review

- Both header modes remain available. The native sticky viewport begins below the
  app bar, which removes A1's scroll-through blur of note rows. Review whether that
  effect is worth revisiting with the coordinator after L1.
- TalkBack touch exploration and speech, real hardware, Android 15 and 18, and x86_64
  runtime behavior remain open. The core and backup test runs were outside this List
  check. Remote CI and independent review remain pending.
- Automatic keyboard focus return to the opened row would involve the navigation
  shell. Review it with A2 alongside the physical-device accessibility pass.
