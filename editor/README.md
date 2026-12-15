# Commonplace W1 practice editor

Model: exact executing model identifier and variant unavailable, version not exposed

The owner authorized reconstruction of the missing 7bd021e baseline. This branch uses the consolidated design at 89c5544 and the recovered controls at cab77d4. It has a single in-memory Markdown document. Reloading the HTML or destroying the Android Activity discards changes. Use synthetic text only.

## Run and reproduce

Use Node 24 with npm 11 and a POSIX shell. Build from the repository root with these commands.

```sh
cd editor
npm ci --ignore-scripts
npm run lint
npm test
npm run build
```

Open dist/index.html in a current browser. On a Mac, run `open dist/index.html`. No server or runtime network access is needed. Registry access is needed to populate an empty npm cache. The build verifies [the MIT notices](THIRD_PARTY_NOTICES.txt) against installed licenses and embeds them in the HTML. After an approved dependency update and license review, regenerate with `node build.mjs --write-notices`. Run `npm audit` separately when online. The lint command checks JavaScript syntax.

With the existing Playwright runner on Node's module path, run `node test/controls.cjs`, `node test/browser.cjs`, `node test/regressions.cjs`, `node test/selection.cjs` and `node test/shortcuts.cjs`. CHROMIUM defaults to /usr/bin/chromium. Verification used Node 24.22.3, npm 11.19.1, Playwright 1.62.1 and Chromium 156. The runner is optional and is not shipped or installed by this project.

For Android follow [the isolated host instructions](../apps/android/w1/README.md) after building HTML. The host verifies the signature, permission list and embedded HTML. Signing identity is local. Never commit debug keys or build outputs.

## Controls

Finish a drag or release Shift to show formatting. Use the formatting button for manual access. On Mac, the native toolbar and Writing menu provide command search, column width and Markdown source. Edit provides Undo and Redo. The following header controls apply to the browser and Android hosts.

Select text or use Aa for formatting. Ctrl or Command with B or I toggles bold or italic. An initial slash on an empty line searches commands. Escape preserves the typed text. The header slash or Ctrl/Command with / opens explicit search. The three dots contain source, undo, redo, column width and touch placement.

Both command searches rank labels and aliases by exact match, prefix, substring and then one spelling change for queries of at least three characters. Try `/heding` or search for `strong`. Ties keep command order.

A selected style toggles off. Mixed selections show a ring and applying the same style extends it. Bold and italic can nest. Code replaces a fully selected emphasis span and keeps its contents literal until removed. Partial incompatible crossings, protected syntax and multiline inline commands are restricted. Use source for complex cases. See the [stabilization handoff](../docs/HANDOFF.md#w1-stabilization).

## Limits

This is an isolated preview. The first Markdown heading in the sample receives title styling. No title inference or metadata is written. Lists, headings, quotes, emphasis and inline code form the supported command set. Embedded HTML and images are never rendered. Complex nested syntax, mixed selections and native composition at hidden delimiters still need device testing. CodeMirror draws the animated desktop cursor. Touch and reduced-motion paths keep the native caret. No claim of parity with the lost Mac prototype or previous Android trial.

## Mac practice app

After building the HTML, run `bash mac/build.sh` in this folder with Swift 6 and the
macOS 26 SDK. Open **dist/Commonplace W1.app**. The build is ad-hoc signed for
the build machine's architecture. For the local Command Line Tools installation,
select the 26.5 SDK via `SDKROOT` if the newer SDK lacks the SwiftUI macro plugin.
Run `bash mac/build.sh --test` with `timeout` available to launch a separate test
app. It checks emphasis, both source transitions, blocked navigation, a click
and insertion in a quote, command search, Option–Delete, Command–Delete and
history. This Mac evaluation uses a separate bundle identifier from the earlier W1.
No tool installation is needed for the assembled evaluation copy.

The [Mac host](mac/Preview.swift) grants [WebKit file access](https://developer.apple.com/documentation/webkit/wkwebview/loadfileurl(_:allowingreadaccessto:))
to the HTML file alone. It uses a temporary website data store. The Android
host serves that same file only for the initial local document request.
Both block external navigation. The HTML blocks network loads, uses a script
hash and rejects dropped files. Restarting after renderer loss discards edits.

### Before M2 integration

These are review criteria for the owner-approved host contract, still pending.
There is no native note bridge in this preview.

- Keep the library, base hash, save timer, conflict copies and recovery in the
  native app and core. Accept changes only from the expected main document and
  active note revision. Test delayed, duplicate and out-of-order replies, note
  switches, backgrounding and quit with a pending edit. Never report Saved early.
- Keep one CodeMirror history across source and visual editing. Route native
  menus to the focused editor once. Verify Command on Mac and Control on Windows,
  line deletion, plain-text clipboard and drag, composition, screen readers,
  reduced motion, selection direction and scroll through resize and note switches.
- Round-trip the shared vault fixtures, including original line endings and BOM
  ownership in the core. No writes on open or mode switch. After renderer loss,
  preserve acknowledged text and identify any uncertainty before restarting.
- Apply the same tests to [WebView2](https://learn.microsoft.com/en-us/microsoft-edge/webview2/concepts/security)
  and Android WebView. Keep host objects, credentials, paths and external origins
  out of the page. Require safety review before use with personal notes.

Model: GPT-6
