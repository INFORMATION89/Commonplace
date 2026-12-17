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
| MSTest | 4.5.3 | MIT (tests only) |
| Microsoft.NET.Test.Sdk | 18.12.0 | MIT (tests only) |

## Android

| Library | Version | Licence |
|---|---|---|
| Jetpack Compose (BOM 2026.09.00): ui, material3 | 1.12.1, 1.4.0 | Apache-2.0 |
| androidx.activity:activity-compose | 1.13.0 | Apache-2.0 |
| kotlinx-coroutines-android | 1.11.0 | Apache-2.0 |
| Kotlin standard library and Compose compiler | 2.2.10 | Apache-2.0 |
| net.java.dev.jna:jna (AAR) | 5.18.1 | LGPL-2.1-or-later OR Apache-2.0; used under **Apache-2.0** |
| PSC Android package | commit `429f89fd` | Apache-2.0 (owner's project) |
| androidx.test: runner, ext:junit, espresso-core | 1.7.0, 1.3.0, 3.7.0 | Apache-2.0 (tests only) |
| Compose ui-test-junit4 and ui-test-manifest | from the BOM | Apache-2.0 (tests only) |
| JUnit | 4.13.2 | EPL-1.0 (tests only) |
| Hamcrest | 1.3 | BSD-3-Clause (tests only) |

The other libraries Gradle pulls in are AndroidX, JetBrains, JSpecify and Guava's
`listenablefuture`, all Apache-2.0. The Rust crates inside the PSC package are
checked in PSC's repository, not here.

Build tools: Android Gradle Plugin 9.2.1 and Gradle 9.4.1 (Apache-2.0), cargo-ndk
4.1.2 (MIT OR Apache-2.0), Android SDK build-tools 36.0.0 and NDK 28.2.13676358
(Android SDK licence).

### W1 isolated preview (2026-12-14)

Model: exact executing model identifier and variant unavailable, version not exposed

Owner approved the five CodeMirror 6 modules in editor/package.json and the build-only esbuild tool. The exact inventory including optional platform binaries is editor/package-lock.json. All direct and transitive package declarations are MIT, compatible with redistribution with copyright and permission notices. The build verifies the [published notices](../editor/THIRD_PARTY_NOTICES.txt) against the installed packages and embeds the complete installed license texts in the HTML template third-party-notices, also shipped inside the APK. Platform-specific esbuild executables are never bundled. Installation uses npm ci --ignore-scripts. The build checks registry, integrity metadata and license declarations. npm audit returned zero known advisories at review time. Recheck on version changes. No CDN, remote fonts, loaded Markdown HTML or network service.

**Completion batch, 2026-12-15.** `@codemirror/lang-css`, `lang-html`, `lang-javascript` and `@lezer/highlight` are now named directly in editor/package.json. They were already locked and bundled through `lang-markdown`, at the same versions, and are MIT. Bundled files, with digests in editor/assets/fonts/SHA256SUMS and licence texts in editor/assets/licenses and inside the app:

| Files | Licence | Note |
| --- | --- | --- |
| Source Sans 3, Source Serif 4 | SIL OFL 1.1, Reserved Font Name “Source” | Unmodified official files. Do not subset or convert under the same name |
| IBM Plex Sans, Serif, Mono | SIL OFL 1.1, Reserved Font Name “Plex” | Same |
| Wada colour combinations | MIT, [mattdesl/dictionary-of-colour-combinations](https://github.com/mattdesl/dictionary-of-colour-combinations) at c142bd0 | A transcription of Sanzo Wada's book. Not compared with the printed book |

Model: Claude Opus 5.5 (claude-opus-5-5)
## Mac build

| Tool | Version | Licence | Use |
|---|---|---|---|
| XcodeGen | 2.49.1 | MIT | Generates the Xcode project at build time; not shipped. |

The Mac app uses no Swift packages.
