# Commonplace W1 practice editor

Model: GPT-6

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

Open dist/index.html in a current browser. On a Mac, run `open dist/index.html`. No server or runtime network access is needed. Registry access is needed to populate an empty npm cache. The build embeds MIT notices in the HTML. Run `npm audit` separately when online. The lint command checks JavaScript syntax.

With the existing Playwright runner on Node's module path, run `node test/controls.cjs` and `node test/browser.cjs`. CHROMIUM defaults to /usr/bin/chromium. Verification used Node 24.22.3, npm 11.19.1, Playwright 1.62.1 and Chromium 156. The runner is optional and is not shipped or installed by this project.

For Android follow [the isolated host instructions](../apps/android/w1/README.md) after building HTML. The host verifies the signature, permission list and embedded HTML. Signing identity is local. Never commit debug keys or build outputs.

## Try the editor

- Select words or press Aa. Try Ctrl or Command with B or I. Type a phrase, toggle the style off and keep typing.
- Start an empty line with / and search for a heading. Escape keeps the typed text. The header slash or Ctrl/Command with / opens explicit search.
- Use the three dots for source, undo, redo, column width and touch placement. Check your selection after a source round trip.
- Continue a list with Enter and exit with Enter on the empty item. Try accents, emoji and a non-Latin keyboard.
- Resize, rotate, change system appearance and try reduced motion. On a phone, compare both toolbar placements with the keyboard open.

## Limits

This is an isolated preview. The first Markdown heading in the sample receives title styling. No title inference or metadata is written. Lists, headings, quotes, emphasis and inline code form the supported command set. Embedded HTML and images are never rendered. Complex nested syntax, mixed selections and native composition at hidden delimiters still need device testing. CodeMirror draws the animated desktop cursor. Touch and reduced-motion paths keep the native caret. No claim of parity with the lost Mac prototype or previous Android trial.
