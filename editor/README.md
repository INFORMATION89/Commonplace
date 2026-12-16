# Commonplace W1 writing editor

One CodeMirror document in plain Markdown, shown as styled text. `src/` is shared by the Mac app, the Android preview and a browser page for tests. This is an evaluation with invented notes: no files, saving or network.

## Build and check

Node 24, npm 11, a POSIX shell.

```sh
npm ci --ignore-scripts
npm run lint && npm test && npm run build
```

The build writes `dist/index.html` with fonts, palettes and licence texts inside. It stops if a package licence, font digest or [notice](THIRD_PARTY_NOTICES.txt) is unexpected. After an approved dependency update run `node build.mjs --write-notices`.

Browser suites need Playwright 1.62 on `NODE_PATH` and Chrome or `CHROMIUM=<path>`:

```sh
for suite in refine editing keyboard tables panels web selection; do node "test/$suite.cjs"; done
```

CI runs these as the "Shared editor" job (Ubuntu 24.04, Node 24, the runner's Chrome, Playwright 1.62.1 installed outside `package.json` with no browser download). It has not run on GitHub yet.

Android: see [its README](../apps/android/w1/README.md).

## Mac app

Swift 6 and a macOS 26 SDK. Command Line Tools are enough.

```sh
bash mac/build.sh          # dist/Commonplace W1 Complete.app
bash mac/build.sh --test   # a separate app that drives itself, then quits
```

Run the test with the screen unlocked; it comes to the front for about a minute. `W1_UNATTENDED=1` runs it behind a locked screen, where the window only acts as if it were in front. That is not a foreground check. `W1_SHOTS=<folder>` saves pictures of its own windows, `W1_SCHEME=dark` in dark, `W1_ONLY=<words>` picks checks. It never uses the clipboard.

The page draws the writing area only. Toolbar, menus, popovers, inspector and settings are AppKit and SwiftUI.

## Where things are

| File | Holds |
| --- | --- |
| `src/commands.mjs` | Every command: name, category, default keys, search words. Menus, buttons, slash and shortcuts all read it |
| `src/editor.mjs` | Editing actions, and the one place commands run |
| `src/markdown.mjs`, `structure.mjs`, `format.mjs`, `table.mjs` | Markdown rules: what is hidden, what Return and Delete do, styles, tables |
| `src/styles.mjs`, `appearance.mjs`, `palettes.mjs`, `color.mjs` | Inheritance, type roles, palettes, contrast |
| `src/host.mjs` | Messages with the Mac window, for evaluation only |
| `src/controls.mjs` | Controls for the browser and Android |
| `src/config.mjs`, `mac/Tokens.swift` | Limits, times and sizes. Put new numbers here |

## Rules to keep

- Never rewrite Markdown the person did not change.
- Add a command to the list, not a button with its own action.
- One undo history across writing, tables and source.
- Type colours must pass the contrast checks in `test/appearance.test.mjs`.

## Before real notes

The real-note bridge needs owner approval and a safety review. The app, never the page, must own files, versions, saving, conflict copies and recovery. Accept changes only from the expected page and the active version of the note. Test late, repeated and reordered messages, switching notes, quitting with an unsaved edit and loss of the page process. Round-trip line endings and the shared vault fixtures. Write nothing on open or on a view change. Repeat on WebView2 and Android WebView. Other open contracts: [W1 results](../docs/testing/W1_COMPLETION.md#contracts-that-need-your-decision).

Model: Claude Opus 5.5 (claude-opus-5-5)

`node test/performance.cjs` prints script milliseconds and bytes sent per action at 20, 200 and 800 sections. It is a report, not a gate.
