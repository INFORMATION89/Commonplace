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

CI runs these as the "Shared editor" job (Ubuntu 24.04, Node 24, the runner's Chrome, Playwright 1.62.1 installed outside `package.json` with no browser download).

Android: see [its README](../apps/android/w1/README.md).

## Mac app

Swift 6 and a macOS 26 SDK. Command Line Tools are enough.

```sh
bash mac/build.sh          # dist/Commonplace W1.app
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

## Get or rebuild the evaluation builds

Invented notes only; nothing is saved or sent.

**Download.** On GitHub, open the Actions tab, pick a CI run for the change and use the artifacts at the bottom. Each name ends with the commit it was built from. They expire after 90 days.

- `commonplace-w1-mac-…`: GitHub wraps the download in its own zip, which drops file permissions, so it holds a second zip, `Commonplace-W1-mac.zip`. Unzip that one with Finder. The app is not notarised: right-click it and choose Open the first time.
- `commonplace-w1-browser-…`: open `index.html` in a browser.
- `commonplace-w1-android-…`: install `Commonplace-W1.apk`. CI signs with a new debug key every time, so uninstall an earlier copy first (`adb uninstall org.commonplace.writing.preview`); its practice notes are only in memory.

**Rebuild from source** (this always works, whatever has expired): clone the repository, then in `editor/` run `npm ci --ignore-scripts && npm run build`, and `bash mac/build.sh` (Swift 6 with the macOS 26 SDK). For Android run `bash apps/android/w1/build.sh` with `ANDROID_HOME` (platform `android-37.0`, build tools 36.0.0) and JDK 17. Outside Git you need only those toolchains; the build makes its own debug key if none exists.

## J9 table controls: the remaining parts

Part A is done (the add-row strip under a table is fully visible, and the row and column
grips already follow only the cell under the pointer). The rest is split so it can be
done and checked one piece at a time. Every size and timing comes from `config.mjs`
(`table`) or `writing.css`, never a literal in `table.mjs`.

**Part B: the grip menu.** Clicking a row or column grip selects that line (outline on
its cells) and opens a menu anchored to the grip.

- The menu starts with a search field that filters its entries as you type.
- Entries, in order: Header, Colour, Insert left or right, Duplicate, Clear contents,
  Delete. (A row says "Insert above/below"; a column says "Insert left/right".)
- Header: the row or column becomes a header row/column (the first row/column of a
  table is already a header in Markdown: for it, the entry is disabled or toggles the
  alignment line). Disabled entries are visibly disabled, never silently absent.
- Colour: the note's palette choices, applied to the cell text or background as looks,
  not written into the Markdown.
- Insert: a new blank row or column next to the line, caret stays in the table.
- Duplicate: a copy of the line's text directly after it.
- Clear contents: the line's cells become empty but the line stays.
- Delete: the line goes; the table is never left invalid (a table keeps at least its
  header and one row/column, or is turned back into paragraphs).
- Escape closes the menu and puts the key back to the note; a click outside does too.
- One undo step per menu action.

**Part C: the edge bars.** A thin "+" bar shows full width under the table and full
height at its right, only while the pointer is near that edge, with the same fade as
the grips (none with Reduce Motion). Part A's strip is the first half of this: give it
the thin bar look and one behavior shared with the grips.

**Checks for each part.** `npm run lint && npm test`, then `npm run build` and
`node test/tables.cjs` (a new case per bullet, using the existing harness), plus a
keyboard path for everything the menu does (the commands already exist in
`commands.mjs`).
