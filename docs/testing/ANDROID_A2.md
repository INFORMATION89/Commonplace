# Android A2 evaluation

Model: GPT-6.2-sol · 2026-12-18 · `codex/android-a2`

[Build and install the preview](../../apps/android/README.md#a2-writing-preview).
A2 starts from A1 `3a2eae067a16d53fd05db57a84fe8e6361fac871`, with the shared
editor at the M2 base `042dc66`. The Android transport adapts the same editor
and existing message contract. A2 installs as `org.commonplace.android.a2` with
its own synthetic library. A1 keeps its own package and data.

## Build

| Component | Resolved version |
| --- | --- |
| AndroidX WebKit, A2 only | 1.18.0 |
| Android Gradle Plugin and Gradle | 9.3.1 and 9.5.0 |
| App compile SDK, target SDK, minimum SDK | 37.1, 37, 26 |
| Compose BOM, Material 3, Animation | 2026.12.00, 1.5.0, 1.13.1 |
| Kotlin, Roboto Flex, Haze | 2.4.21, 3.200, 2.3.0 |
| CodeMirror state, view and commands | 6.7.6, 6.44.3, 6.11.2 |

The offline artifact comes from the locked shared build. AndroidX WebKit injects
the message listener before loading one exact HTTPS origin. A2 serves only the
packaged main document, denies navigation and blocks network, file and content
access. Android also reports that backup is disabled. The Android bridge accepts
events from the main frame and matches the active session for document events.
The main page retains the build-generated content security policy and embedded
third-party notices.

## Saving and editing

The page holds the live text, title, selection and history. Snapshots go through
the existing single writer and hash-checked Rust save path. The host acknowledges
the revision taken and uses the page's `leaving` check before showing the library.
An outside edit results in a separate conflict copy. A page that fails to reply
cannot supply text for a save. On renderer restart A2 recovers the last durable
version and warns about recent changes. The process can be killed before a
snapshot or asynchronous background save completes.

A2 exposed a shared line-ending bug when Undo restored a separator snapshot
taken before the first save inserted front matter. The fix preserves breaks
that remain in the document and maps history's separator positions through
the insertion. Added exact byte tests for formatting, deleting a mixed break
and undoing a grouped deletion after the first save.

## Limits for independent review

- Typed slash stays literal. An invisible armed command could consume Enter
  after dismissing a native popup. A future native slash menu needs a separately
  approved dismissal message with a device regression check. More remains available.
- The title owns editing while its field is active. Body commands check this
  boundary even if the toolbar still shows the last body state.
- Adding attachments is unavailable. Existing links stay in Markdown. Android
  does not serve the Mac attachment URL scheme. Appearance changes after an
  unreadable or externally changed looks file cannot overwrite that file.
- An external update while the note is open is resolved by the save conflict
  path or picked up on reopening. Live reload and durable undo after process death
  remain outside this preview.
- Android 17 is the device check for A2. TalkBack speech, Gboard composition,
  predictive Back cancellation, Android 15, 16 and 18, and the floating toolbar
  across window sizes remain review items. Minimum SDK and existing CI lanes
  remain in place. Remote CI and independent review are pending.

