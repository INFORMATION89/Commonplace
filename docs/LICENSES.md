# Dependencies and licences

Exact versions are pinned in `core/Cargo.toml`, `core/Cargo.lock`, the
`.csproj` files and `apps/android/gradle/libs.versions.toml`. `core/deny.toml` makes CI refuse unknown Rust licences or
sources. This list is a development record, not the notices file a release
would need; no release is planned yet.

## Rust, used directly

| Crate | Version | Licence | Why |
|---|---|---|---|
| blake3 | 1.8.9 | CC0-1.0 OR Apache-2.0 (with LLVM exception) | Detect outside changes |
| tempfile | 3.27.0 | MIT OR Apache-2.0 | Atomic writes |
| thiserror | 2.0.21 | MIT OR Apache-2.0 | Typed errors |
| trash | 5.4.0 | MIT | Recycle Bin |
| uniffi | 0.29.4 | MPL-2.0 | C# and Kotlin bindings |
| rustix | 1.1.6 | Apache-2.0 (with LLVM exception) OR Apache-2.0 OR MIT | Never-replace rename on Android and Linux |
| uuid | 1.29.3 | Apache-2.0 OR MIT | Note ids (UUIDv7) |
| proptest | 1.12.0 | MIT OR Apache-2.0 | Tests only |

Crates pulled in indirectly are under MIT, Apache-2.0, Unlicense/MIT, CC0,
Unicode-3.0 (`unicode-ident`) or MPL-2.0 (the UniFFI crates). The Kotlin binding
generator is built from `uniffi` with its `cli` feature, which adds `clap`,
`anstyle`, `clap_lex` and `strsim` at build time only (MIT and/or Apache-2.0).
They are not in the app.

## Build tool

`uniffi-bindgen-cs` v0.10.0+v0.29.4, revision
`e4f18be96ca812571fd85fc39555646158b06b9c`, MPL-2.0. It generates the C#
bindings at build time; the generated file is not committed.

## .NET

| Package | Version | Licence |
|---|---|---|
| Microsoft.WindowsAppSDK | 2.7.0 | Microsoft Software License Terms (in the package) |
| Microsoft.Windows.SDK.BuildTools | 10.0.28000.3231 | Windows SDK licence (build only) |
| CommunityToolkit.Mvvm | 8.4.2 | MIT |
| PersonalSystemsCoordinator (PSC Windows package, built locally) | commit `1107ca2f` | Apache-2.0 (owner's project) |
| MSTest | 4.5.3 | MIT (tests only) |
| Microsoft.NET.Test.Sdk | 18.12.0 | MIT (tests only) |

## Android

| Library | Version | Licence |
|---|---|---|
| Jetpack Compose (BOM 2026.12.00), UI, Animation, Material 3 | 1.13.1, 1.13.1, 1.5.0 | Apache-2.0 |
| Haze Blur with Haze and Haze Utils | 2.3.0 | Apache-2.0 |
| JetBrains Compose Multiplatform Android dependencies of Haze | 1.13.0 | Apache-2.0 |
| Roboto Flex variable font | 3.200 | SIL Open Font License 1.1 |
| Material Symbols Outlined, 24dp | 2026-12-18 snapshot | Apache-2.0 |
| AndroidX WebKit (A2 only) | 1.18.0 | Apache-2.0 |
| androidx.activity:activity-compose | 1.13.0 | Apache-2.0 |
| kotlinx-coroutines-android | 1.11.0 | Apache-2.0 |
| Kotlin standard library and Compose compiler | 2.4.21 | Apache-2.0 |
| net.java.dev.jna:jna (AAR) | 5.18.1 | LGPL-2.1-or-later OR Apache-2.0; used under **Apache-2.0** |
| PSC Android package | commit `1107ca2f` | Apache-2.0 (owner's project) |
| androidx.browser:browser | 1.9.0 | Apache-2.0 |
| androidx.test: runner, ext:junit, espresso-core | 1.7.0, 1.3.0, 3.7.0 | Apache-2.0 (tests only) |
| Compose ui-test-junit4 and ui-test-manifest | from the BOM | Apache-2.0 (tests only) |
| JUnit | 4.13.2 | EPL-1.0 (tests only) |
| Hamcrest | 1.3 | BSD-3-Clause (tests only) |

The other libraries Gradle pulls in are AndroidX, JetBrains, JSpecify and Guava's
`listenablefuture`, all Apache-2.0. The Rust crates inside the PSC package are
checked in PSC's repository, not here (its `deny.toml` and
`THIRD_PARTY_NOTICES.md`); the same applies to the PSC Windows package.

Build tools: Android Gradle Plugin 9.3.1 and Gradle 9.5.0 (Apache-2.0), cargo-ndk
4.1.2 (MIT OR Apache-2.0), Android SDK build-tools 36.0.0 and NDK 28.2.13676358
(Android SDK licence).

### Android A2

Model: GPT-6.2-sol · 2026-12-18

[AndroidX WebKit 1.18.0](https://developer.android.com/jetpack/androidx/releases/webkit)
is an approved Android-only dependency. Google and AndroidX contributors.
[Apache-2.0](https://www.apache.org/licenses/LICENSE-2.0) permits commercial bundling
and changes with the licence and applicable notices retained. A2 uses its
origin-scoped listener with local packaged content. The shared editor's existing
licences and font digests are checked by the same build and embedded in the HTML.

### A1 resources

Model: GPT-6 · Checked 2026-12-18. Allowed with conditions. The APK includes
[notices and both licences](../apps/android/app/src/main/assets/licenses/).

- Christopher Banes and contributors, [Haze 2.3.0](https://github.com/chrisbanes/haze/releases/tag/2.3.0).
  Only the blur module is requested. The [runtime graph](testing/ANDROID_A1.md) includes core and utilities.
- Google [Material Symbols](https://developers.google.com/fonts/docs/material_symbols).
  The [vectors](../apps/android/app/src/main/res/drawable/) come from
  `https://fonts.gstatic.com/s/i/short-term/release/materialsymbolsoutlined/{name}/default/24px.xml`
  using each file stem. Only the tint attribute namespace changed. These and Haze
  allow commercial use, changes and redistribution under [Apache 2.0](https://www.apache.org/licenses/LICENSE-2.0).
  Keep the licence, notices and change attribution. The patent grant has termination conditions.
  No trademark rights or source publication requirement.
- The Roboto Flex Project Authors, [Google Fonts distribution](https://github.com/google/fonts/tree/main/ofl/robotoflex)
  from [3.200](https://github.com/googlefonts/roboto-flex/releases/tag/3.200). Unmodified font SHA-256
  `9b523f7d82593df0107173849ebb8c817471a1df4b4fb2c3cbf40cfd810c8281`.
  [OFL 1.1](../apps/android/app/src/main/assets/licenses/RobotoFlex-OFL.txt) permits commercial bundling
  with copyright and licence. Retain OFL on font derivatives, respect reserved names and never sell the
  font alone. App source disclosure is not required.

No runtime provider, subscriptions, fees or usage quotas for these resources.
Recheck notices and distribution terms before any release.

### W1 isolated preview (2026-12-14)

Model: exact executing model identifier and variant unavailable, version not exposed

Owner approved the five CodeMirror 6 modules in editor/package.json and the build-only esbuild tool. The exact inventory including optional platform binaries is editor/package-lock.json. All direct and transitive package declarations are MIT, compatible with redistribution with copyright and permission notices. The build verifies the [published notices](../editor/THIRD_PARTY_NOTICES.txt) against the installed packages and embeds the complete installed license texts in the HTML template third-party-notices, also shipped inside the APK. Platform-specific esbuild executables are never bundled. Installation uses npm ci --ignore-scripts. The build checks registry, integrity metadata and license declarations. npm audit returned zero known advisories at review time. Recheck on version changes. No CDN, remote fonts, loaded Markdown HTML or network service.

**Completion batch, 2026-12-15.** `@codemirror/lang-css`, `lang-html`, `lang-javascript` and `@lezer/highlight` are now named directly in editor/package.json. They were already locked and bundled through `lang-markdown`, at the same versions, and are MIT. Bundled files, with digests in editor/assets/fonts/SHA256SUMS and licence texts in editor/assets/licenses and inside the app:

| Files | Licence | Note |
| --- | --- | --- |
| Source Sans 3, Source Serif 4 | SIL OFL 1.1, Reserved Font Name “Source” | Unmodified official files. Do not subset or convert under the same name |
| IBM Plex Sans, Serif, Mono | SIL OFL 1.1, Reserved Font Name “Plex” | Same |
| Archivo 2.001, normal width, 400, 700 and 800 with italics, from [Omnibus-Type/Archivo](https://github.com/Omnibus-Type/Archivo) at 2111276 | SIL OFL 1.1 | Unmodified official WOFF2 files, 2026-12-22. Not in the Android build |
| Simple Icons 16.41.0, GitHub and Figma symbols | CC0 1.0 for the files; the marks stay their owners' trademarks | Link destinations only, unmodified, black or white. Rules and sources in `editor/assets/licenses/Simple-Icons-CC0.txt`, read 2026-12-21 |
| Wada colour combinations | MIT, [mattdesl/dictionary-of-colour-combinations](https://github.com/mattdesl/dictionary-of-colour-combinations) at c142bd0 | A transcription of Sanzo Wada's book. Not compared with the printed book |

Model: Claude Opus 5.5 (claude-opus-5-5)
## Mac build

| Tool | Version | Licence | Use |
|---|---|---|---|
| XcodeGen | 2.49.1 | MIT | Generates the Xcode project at build time; not shipped. |

The Mac app uses no Swift packages.
