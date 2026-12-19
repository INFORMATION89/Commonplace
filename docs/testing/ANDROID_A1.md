# Android A1 review

Model: GPT-6 · 2026-12-18 · `codex/android-a1` from `042dc667dc8c7538f73c098fe0e37b9d78673312`

**Ready for independent review with synthetic notes.** [Build and walkthrough](../../apps/android/README.md#a1-evaluation-preview).
The APK identifies as `org.commonplace.android.a1` and installs beside both existing apps.
The signed APK and the Pixel installation have matching SHA-256
`101e5b65dc11203a471b90454a83d7d155876068afef6ac528c1009c165f58f4`.

## Behavior

- The preview starts with 26 invented notes, including two pins. Rust supplies previews and groups.
  All Notes preserves metadata without readable text. A query uses the core's single Results
  section with every-word matching. Folder names are visible for nested notes and each row
  exposes its full path to accessibility services.
- A newer query cancels only the list read. A native scan already running can finish on the
  single writer. Obsolete replies are discarded. Saves remain independent of cancellation.
  Back refreshes the same query and preserves the visible row and offset where possible.
  The viewport falls back to a surviving neighbor if the row disappears.
- The existing plain editor still shows Markdown and the ID block after first save.
  Search and position survive switching screens and rotation within the process.
  A cold start opens All Notes. No pin commands, new swipe behavior, sync, shared editor
  changes, migrations or real-library clearance.

## Verified build

The Gradle build environment, A1 runtime dependency report and lint model confirmed these versions.
The [Compose BOM](https://developer.android.com/develop/ui/compose/bom) needed no Animation or Material overrides.
[Haze](https://github.com/chrisbanes/haze/releases/tag/2.3.0) brought Kotlin 2.4.21, so the Compose plugin
also selects 2.4.21 over AGP's 2.2.10 default, within [Kotlin's compatibility table](https://kotlinlang.org/docs/gradle-configure-project.html).

| Component | Verified version |
|---|---|
| Gradle and [Android Gradle plugin](https://developer.android.com/build/releases/agp-9-3-0-release-notes) | 9.5.0 with distribution checksum, 9.3.1 |
| App compile / target / minimum | 37.1 / 37 / 26 |
| JDK, Build Tools, NDK, cargo-ndk, Rust | 21.0.13, 36.0.0, 28.2.13676358, 4.1.2, 1.100.1 |
| Kotlin plugin, Compose compiler, Kotlin standard library | 2.4.21 |
| Compose BOM, UI, Animation, Material 3 | 2026.12.00, 1.13.1, 1.13.1, 1.5.0 |
| Haze Blur, Haze, Haze Utils | 2.3.0 with JetBrains Compose 1.13.0 Android dependencies |
| Roboto Flex | 3.200, local weight and optical size from Material roles |
| Activity Compose, coroutines, JNA | 1.13.0, 1.11.0, 5.18.1 |
| PSC | Unmodified CI revision `429f89fd7a04ff78d994207c207cf1015c13c795`, load check only |

## Checks and evidence

The owner prioritizes recent releases around Android 15–18. This is an approximate
evaluation range. Minimum SDK 26 and target SDK 37 stay unchanged. CI still covers
Android 8 and 17. Consider adding a modern lane at the next CI review.
On an Android 16 ARM64 emulator, the revised APK opened with the keyboard hidden
and returned 21 matches after tapping Search and typing charger. Android 15 and
18 were not tested. No local images for those versions were installed.


- Built native libraries for arm64-v8a and x86_64 and generated fresh Kotlin bindings.
  `build.ps1 -A1 -Test -DeviceTest -Serial <serial>` passed both builds and both lint targets.
  Pixel 7, Android 17 beta, API 37. All 21 tests passed, including rapid replacement, immediate
  input, failed creation, non-text entries, empty search, losing a match, saves and recovery.
  `test-core-on-device.ps1` passed all 96 tests across seven programs.
- Initial packaging added attribution and normalized licence whitespace. Rebuilt offline, linted
  both variants and compared APK entries. Only notices and five credited drawable XML files
  changed. Verified APK signature, no network permission, backup disabled and the final Pixel launch.
  The debug APK excludes the seed pins. The only Kotlin warning came from generated UniFFI code.
- Pixel 7, light dynamic colors. Searching **charger** returned 21 matches. Work/Trip opened the
  conference packing list. Screenshots before and after Back matched byte for byte.
- API 37 arm64 emulator, dark, 160% text and animation scale zero. Checked rotation during editing,
  both Trip folders, clearing, and removal of the Work match. Family stayed visible, 20 matches
  remained, and a fresh launch followed by the same search still found 20. TalkBack 17.2 was bound
  for keyboard navigation, opening a result and returning. Focus was visible. Speech and a full
  touch exploration review remain unverified.
- In the same warm Pixel scroll exercise, Haze had 7 late frames in 314 and the opaque header
  had 7 in 323. Median frame times were 10 and 8 ms respectively. Both had a 15 ms 95th percentile.
  This is a short debug sample. Cold startup and typing produced more missed frames.
  Haze was subtle and readable over the list. Keep the comparison preview-only and check a slower
  phone before wider use. The stock surface remains the fallback.

## Follow-up on the same batch

The owner confirmed Pixel search. On the initial APK, the API 37 local backup transport
refused A1 and neither marker was found for cloud backup or simulated transfer. Used
the existing CI script on a disposable emulator with only the package and APK path
changed. This test has no positive control and does not exercise a physical transfer.

On Android 8.0 ARM64 (API 26), all four existing screen tests passed. The keyboard
appeared on launch, obscuring the list. Added Android's [stateHidden](https://developer.android.com/guide/topics/manifest/activity-element)
alongside adjustResize. The updated preview opened with the keyboard hidden. Tapping
Search opened it and charger returned 21 results. Both lint targets passed. Only the
manifest differed between the two APKs. Verified the signature and installed checksum
on the Pixel. The full device suite and backup check preceded this manifest-only change.

Remote CI, x86_64 execution and independent review remain open. Existing CI coverage is retained. Do not merge or use real notes.

## Self-review follow-up · 2026-12-19

Model: SubQ Savant 1.4 Free

The core was measured on the owner's Mac (release build, 10,000 synthetic notes):
`list_notes` 354 ms, `search("")` 599 ms, `search("charger")` 576 ms,
`grouped_notes("")` 697 ms and `grouped_notes("charger")` 610 ms. One search reads
every note (D-050), so typing now waits 250 ms (`SEARCH_DELAY_MILLIS`) before the
latest query runs; earlier queries are cancelled. The list also reports `searching`
while any refresh runs, and the folder line is bounded to two lines. Starter
seeding now has an instrumented test, and its staging folder is removed if seeding
or the atomic move fails. A phone measurement with 10,000 notes remains open.
