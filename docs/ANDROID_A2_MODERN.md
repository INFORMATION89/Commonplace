# A2 · Writing on recent Android versions

18 December 2026 · Model: GPT-6 · Research supplement to the [A2 preview](ANDROID_A2.md). The comparisons below concern the original trial. Refer to [mobile design](DESIGN_MOBILE.md#writing-on-the-phone) for the current controls.

**Keep one writing surface and one set of formatting actions.** Open an existing note without raising the keyboard. Tap to write, or create a note and land directly in the body. When the keyboard rises, the same actions should stay within reach. Selecting text should change which actions are active without changing their order.

Prioritize Android 15–18 for evaluation. The original A1 baseline supported API 26. D-108 raised the minimum to Android 12 (API 31). See the [current versions](../apps/android/gradle/libs.versions.toml).

## What can get simpler

| Concern | Use what already exists | Omit from A2 |
| --- | --- | --- |
| Keyboard motion | Let Compose size the editing area and move the dock with [animated keyboard insets](https://developer.android.com/develop/ui/compose/system/insets-ui). | Keyboard-height polling, copied W1 padding, a separate animation timer and estimated keyboard heights. |
| Touch selection | In `editor/src/editor.mjs`, `cursorExtension()` already skips CodeMirror's drawn selection on coarse pointers. Keep the WebView's selection handles and Android clipboard menu. | A native overlay drawing a second selection, copied text state or custom handles. |
| Formatting | Use Material 3's [HorizontalFloatingToolbar](https://developer.android.com/reference/kotlin/androidx/compose/material3/HorizontalFloatingToolbar.composable) with the same action content for docked and floating placement. It stays expanded with touch exploration. | A custom expanding capsule, auto-hide timer, second action catalogue or another animation dependency. |
| Back | A1's `NotesApp.kt` already scopes Compose Back handling to the current screen. Use [supported Back callbacks](https://developer.android.com/guide/navigation/custom-back/predictive-back-gesture). | Raw Back key interception, an edge-swipe recognizer, a navigation library just for this transition or a screenshot of the draft. |
| Color and motion | A1 has light and night Activity themes. The editor already checks dark appearance and reduced motion. Test the [theme passed to WebView](https://developer.android.com/develop/ui/views/layout/webapps/dark-theme) with the actual palette. | Forced recoloring, separate Android versions of every document palette or a second caret animation. |
| Stylus | Android documents [built-in handwriting for WebView text widgets](https://developer.android.com/develop/ui/views/touch-and-input/stylus-input/stylus-input-in-text-fields?authuser=86). Try it with the actual CodeMirror editable area on available hardware. | A handwriting engine or an assumption that a successful native text field proves WebView editing works. |
| External keyboard | Reuse `commands.mjs` and `keys.mjs`. The editor already maps Mod to Ctrl on Android. Later the [system keyboard shortcut helper](https://developer.android.com/codelabs/large-screens/add-keyboard-and-mouse-support-with-compose) can display active bindings. | A second global shortcut handler. Ctrl+B once should toggle once. |

Several of these capabilities predate Android 15. The modern focus makes them sensible defaults for evaluation. It does not establish a need for OS-version branches.

## Phone behavior by task

| User action | Proposed response | Failure to look for |
| --- | --- | --- |
| Open Work/Trip after typing in Search | Transfer focus away from Search, preserve the query and restore the editor's reading place. Show the keyboard only on a writing action. | A keyboard still attached to Search, or automatic body focus that scrolls back to the start. |
| Create a note | After the active page acknowledges open, request body focus once. Respect a hardware keyboard. Keep title editing available above the body. | A late focus request steals the first tap on the title or reopens the keyboard after dismissal. |
| Tap Bold with no selection | Let the editor's existing pending formatting state drive the button. Start typing without inserting visible empty Markdown markers. | The button looks active because of local UI state even though the editor declined the command during composition. |
| Select across mixed formatting | Keep Bold, Italic, Checklist, Undo and Redo in order. Announce mixed formatting distinctly. Keep Android's clipboard actions accessible. | `active` can be the string `mixed` in the editor. Treating every nonempty value as true gives incorrect feedback. |
| Edit the title | Keep the native app bar steady. Suppress body formatting until the body is active again. | A tap on Bold changes the last body selection while the user is naming the note. See the focus finding below. |
| Switch to source | Use the existing `source` command. Keep Undo, Redo and the return action accessible. Hide inapplicable visual formatting. | Rebuilding the editor loses undo or jumps to the top. The existing `toggleSource()` already restores its anchor. |
| Hide the keyboard, then go Back | Let Android manage its keyboard. Dismiss an active command surface without leaving the note. Only a committed request to leave starts the save-and-close sequence. | A cancelled gesture closes the note or one Back both hides the keyboard and abandons editing. Check actual dispatch order with Gboard and an external keyboard. |
| Resize while typing | Keep the live page and adapt the controls to the remaining width. Keep each visible action reachable. | A narrow window starts a fresh session or changes the saved placement preference. |

### One toolbar, two placements

Default to the keyboard-adjacent position for the trial. Reserve its measured height outside the document. In floating mode use the settled selection rectangle, leaving the system handles and menu alone. The rectangle is in viewport CSS pixels. Account for the WebView's actual scale and position before placing Compose UI. Do not add document scroll twice. If no safe space remains, use the dock or the manual formatting action. Keep the same commands accessible when no software keyboard is present.

A1's app bar and W1's sample page each solve different problems. Keep the shared editable title, native save status and a single overflow menu. Avoid sending desktop font-preview bitmaps at startup when Android has no font picker. The current `NativeHost.attach()` starts canvas rendering for all bundled families. Skip that work only on Android after confirming there is no consumer. Keep the shared fonts and registry intact. This is a candidate optimization, with no measured speedup yet.

## Two findings that affect implementation

### 1. Keyboard visibility does not identify the editing target

At the inspected A1 revision, `editor.mjs` has a separate title textarea. Its `target` getter returns the active table cell or the body. The native snapshot reports table state, formatting and source mode, but no explicit title focus. The `tools` event is also absent at an ordinary empty caret. A visible keyboard therefore cannot safely authorize actions on the body.

First verify with a selected body phrase, then tap into the title and attempt Bold. Repeat with a hardware keyboard and with accessibility focus on the toolbar. The title and original phrase must stay unchanged. Avoid inferring title focus from scroll position or keyboard visibility.

**Proposed solution if reproduced.** Guard body commands at the editor boundary while the title owns editing. If Android still needs context to present the right controls, seek approval for one optional editing-target field in the existing state message. Publish on focus changes, distinguish title, body and cell, and preserve the last valid target during a toolbar interaction. A small explicit signal avoids polling the DOM. No field is approved here.

### 2. Hiding a slash menu can leave a command armed

Ran an isolated Node check against the unmodified `slash.mjs`, `commands.mjs`, `interaction.mjs` and `config.mjs` from `3a2eae0`. Offered only Bold and supplied a valid request for `/bo`. Each row started with a new request. The command callback recorded invocations without changing a document.

| Before Enter | Enter consumed | Bold invoked | Menu state after Enter |
| --- | --- | --- | --- |
| Native surface hidden, editor request unchanged | Yes | Yes | Closed |
| Editor handles Escape | No | No | Closed |
| Editor clears request with `update(null)` | No | No | Closed |
| Keyboard is composing | No | No | Still open |

This tests the editor command state only. It does not establish Android event ordering or prove a device bug. An ordinary Enter must remain available after dismissal. While composing, the keyboard retains control.

**D-107 defers the Android slash menu.** Keep slash literal. The following is a future option requiring separate approval. Add one narrowly scoped `slashDismiss` host call if device verification confirms the gap. Clear the active request and the editor's `slashStart` together, without altering text or selection. Reuse that dismissal for Escape, scroll and native dismissal. Ignore stale requests after changing notes. Test continuing to type after dismissal, then starting a fresh slash on a new line. Keep More usable independently. A native popup that merely disappears cannot guarantee this behavior.

## Modern Android changes the test priorities

- **Android 15.** Check edge-to-edge layout, gesture navigation and the final editable line. A1 already enables edge-to-edge. Keep its existing soft-input configuration unless a failure shows why it must change.
- **Android 16.** A1 reports launch and search on this release. Use the same environment to test rotation and split-screen during active composition. Verify enlarged text and hardware navigation in a short window.
- **Android 17.** Use the existing Pixel as the primary writing check. For apps targeting 37, [large-screen resizing rules](https://developer.android.com/about/versions/17/behavior-changes-17?hl=en) make orientation locks an unreliable solution. Test resizing an actual large window while text is selected. Do not assume a phone rotation covers this.
- **Android 18.** When an appropriate system image or device is available, repeat the same brief writing exercise. Record the OS and WebView provider separately. No speculative compatibility code.

**The WebView version matters as much as the OS.** [Android's WebView inset guidance](https://developer.android.com/develop/ui/views/layout/webapps/understand-window-insets?hl=en) identifies M139 keyboard-driven viewport resizing and M144 broader cutout and system-bar support. W1 exercised M134. Give the WebView only the portion of each inset still overlapping it. If the parent already applied an inset, pass zero for that dimension while continuing to deliver changes. Test showing and hiding the keyboard twice, rotating once and tapping the final line. A persistent gap or covered caret indicates an ownership problem. Never ship hardcoded version checks for this test.

**One device pass can cover most of the writing UX.** Search for charger, open Work/Trip, use Gboard suggestions and an accented word, format a mixed selection, edit the title, type a literal slash and confirm Enter behaves normally, inspect source and switch back. Rotate, cancel Back once, then leave and reopen. Repeat only the relevant steps with TalkBack speech and an external keyboard. Record actual input methods, versions and unsupported hardware. Keep the separate delayed-save, recovery, renderer-loss and byte-preservation checks in the A2 brief. Modern Android does not guarantee a final save.

## Scope for the coordinator

Keep the AndroidX WebKit dependency decision separate from the OS floor. The [origin-restricted listener](https://developer.android.com/develop/ui/views/layout/webapps/native-api-access-jsbridge?hl=en) still provides value on modern Android. Retain provider feature detection. The app's single offline page has no browsing history worth persisting. [WebView state restoration](https://developer.android.com/develop/ui/views/layout/webapps/managing-webview) is not a substitute for a revision acknowledged by the core.

The first implementation can prove opening, exact round-trip, native actions and safe return using the existing evaluation contract. Reserve any shared editor changes with its owner. Report the two interaction findings separately instead of expanding the bridge preemptively. Defer custom handwriting, new preferences, extra motion libraries, new storage systems and effects over the editing surface.
