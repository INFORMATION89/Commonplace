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

With the existing Playwright runner on Node's module path, run `node test/controls.cjs`, `node test/browser.cjs` and `node test/regressions.cjs`. CHROMIUM defaults to /usr/bin/chromium. Verification used Node 24.22.3, npm 11.19.1, Playwright 1.62.1 and Chromium 156. The runner is optional and is not shipped or installed by this project.

For Android follow [the isolated host instructions](../apps/android/w1/README.md) after building HTML. The host verifies the signature, permission list and embedded HTML. Signing identity is local. Never commit debug keys or build outputs.

## Controls

Select text or use Aa for formatting. Ctrl or Command with B or I toggles bold or italic. An initial slash on an empty line searches commands. Escape preserves the typed text. The header slash or Ctrl/Command with / opens explicit search. The three dots contain source, undo, redo, column width and touch placement.

## Limits

This is an isolated preview. The first Markdown heading in the sample receives title styling. No title inference or metadata is written. Lists, headings, quotes, emphasis and inline code form the supported command set. Embedded HTML and images are never rendered. Complex nested syntax, mixed selections and native composition at hidden delimiters still need device testing. CodeMirror draws the animated desktop cursor. Touch and reduced-motion paths keep the native caret. No claim of parity with the lost Mac prototype or previous Android trial.
