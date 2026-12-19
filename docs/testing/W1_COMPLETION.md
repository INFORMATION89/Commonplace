# W1 writing completion: results

2026-12-15 · branch `codex/w1-writing` · [PR #15](https://github.com/INFORMATION89/Commonplace/pull/15) · authorized by D-047

A separate Mac app, **Commonplace W1 Complete**, and an updated Android preview. Both use invented notes held in memory. Nothing is saved or sent. Try it with the [owner checklist](W1_OWNER_CHECKLIST.md).

## What is built

| Area | Built | Not built, and why |
| --- | --- | --- |
| Editing | Clicks, drags both ways, wrapped lines, native word/line keys, ⌘Delete, formatting that continues and toggles, clipboard, undo/redo, composed input | Long-pressing exactly on the edge of a styled word on Android places the caret instead of selecting |
| Markdown | Bold, italic, strikethrough, code, links, H1–H6, bullet, numbered, nested and check lists, quotes, dividers, code blocks, visual tables, pictures, file cards | Syntax colours cover JavaScript, TypeScript, JSON, HTML and CSS. Other languages need new packages |
| Mac window | Native toolbar with Search fixed last, customization, style and link popovers, selection tools, slash list, context menu, docked inspector that becomes a popover in narrow windows, Quick Look | Toolbar changes last until quit. Saving them needs an approved place |
| Search | Exact first, then similar; grouped by heading; case, accent and whole-word options. Replace All changes exact matches only | Library search is outside W1 |
| Keyboard | One command list drives menus, tooltips, command search, slash and shortcuts. Recording, conflicts, single and full reset | Custom shortcuts last until quit |
| Typography | Five bundled families plus system fonts, editable styles per text role, density, column width, for app, notebook, note, section and paragraph | A separate binder level. Fonts installed on the Mac or imported by you |
| Colour | All 348 combinations for manual choice, a checked subset for automatic choice, three treatments, custom and favourite palettes, own dark colour, stable automatic choice from the title | Optional decoration |
| Focus | Hide controls, dim by paragraph or sentence, typewriter scrolling. Separate and off by default | None |

## Causes found

- **Selection drawn outside the text.** Page margins sat on the writing area instead of each line, so highlight bands were measured from the wrong edge. Margins now belong to the lines. Dark mode also used a light highlight.
- **Broken markers on Return**, and text absorbed into a table after deleting below it. Both now repair the Markdown around the change.
- **Slow typing in long notes.** Word counts ran on every key. Waiting for a pause cut 23 ms per key to about 8 ms in a 22,400-word note.
- **Raw Markdown flashing** for about seven frames when jumping ahead in a long note. It is now styled before it is shown.

## Verification

| Check | Kind | Result |
| --- | --- | --- |
| 54 Markdown, command, search, colour and shortcut tests | Automated | Passed |
| Six browser suites, light, dark, narrow, touch and large text | Automated, simulated input, headless Chrome | Passed |
| Drag selection in a WebKit window in front, light and dark | Actual WebKit, simulated mouse | Passed, before the app was assembled around it |
| Mac app: typing, ⌘B, ⌘Delete, drags, slash, accents and Japanese composition, context menu, toolbar, inspector, search, shortcuts, focus, blocked navigation | Actual app, simulated input, **screen locked** so the window only acted as if in front | Passed |
| Mac app appearance in light and dark | Pictures of the app's own windows, inspected | Passed |
| Android 16 emulator, WebView 134: start, source and back, typing, selection, rotation, dark | Actual app, simulated touch | Passed |
| Your own mouse, trackpad, keyboard layout and input methods; system clipboard from other apps; VoiceOver; Reduce Motion | Physical | **Not done** |
| Pixel, Gboard, TalkBack, Windows | Physical | **Not done** |
| Independent review and current CI | | **Not done** |

## Engineering audit

- **Sizes, times and colours** sit in one place per layer: `src/config.mjs` (behaviour), `src/appearance.mjs` (type and layout), `src/writing.css` (shared roles), `mac/Tokens.swift` (Mac). Remaining literals are hairlines, small insets and Markdown rules.
- **Dependencies:** no new package was downloaded for the app. `package.json` now names four modules that were already locked and shipped through the approved ones ([licences](../LICENSES.md#w1-isolated-preview-2026-12-14)).
- **Safety:** the page has no network access, and navigation away is refused. Temporary picture copies go to a private folder removed on quit. No note text is logged.
- **System interfaces:** the app uses public ones only. The test build, which is not shipped, uses two private ones to take pictures and to run behind a locked screen.
- **Size:** the page is 3.1 MB, mostly fonts.
- **Open risks:** the animated caret styles a CodeMirror class and should be rechecked on upgrades. No long-session memory measurement was made.

## Contracts that need your decision

Nothing below is implemented as storage. Recommendations only.

| Question | Recommendation | Trade-off |
| --- | --- | --- |
| Where does appearance live? | One small settings file per library, beside the notes, keyed by the note's existing id | Notes stay plain Markdown. A note moved out of the library loses its styling |
| How does a section keep its style when edited elsewhere? | Match by heading text and position; if unsure, fall back to the note's style | Simple and never touches Markdown. A heading renamed in another app loses its style |
| Where do pictures go? | An `assets` folder in the library, unique names, never overwritten, removed only through Recently Deleted | Uses space for unused copies until you clear them |
| Picture width and caption | Width with appearance settings; caption as the standard Markdown title | Other apps show the caption as a tooltip |
| Shortcuts and toolbar | Stored on each device, per platform | No syncing at first |
| Connecting real notes | A small reviewed bridge: open, change and saved messages with a version on each. The app, never the page, reads and writes files | Needs a design review before code |
| More code languages | Add packages only for languages you use | Each adds licence review and size |

Known gaps until these are settled: cutting and pasting a section drops its styling, and table text follows the note rather than the section.

## Windows notes (not built, not tested)

- Shared: `src/`, except the WebKit transport in `host.mjs`. Native per platform: window, title bar, menus, panels. No generic window framework.
- WinUI 3: `Window.ExtendsContentIntoTitleBar = true`; the system still draws minimise, maximise and close. Title and controls are XAML (`TitleBar` control, Windows App SDK 1.7+). Controls in the drag area need `InputNonClientPointerSource.SetRegionRects(Passthrough)`. Insets and rectangles need DPI scaling; title-bar colours are ignored on Windows 10. Source: https://learn.microsoft.com/windows/apps/develop/title-bar
- WebView2 has, as far as found, nothing like `obscuredContentInsets`, so the page will need one host-supplied top inset as a CSS variable. Not built.
- Costly to change later: key names and menus are already platform-neutral; the `window.webkit` call in `host.mjs` is the one Mac-only line and sits behind one `post` function. Pointer handling over WebView2 in the drag area, DPI, snap layouts and high contrast are unverified until a Windows PC is used.

## Mac title bar (macOS 26 and later)

The title bar is transparent; the note's name is a toolbar capsule at the left that shrinks, then leaves, before any button reaches the » menu. macOS 14 and 15 keep the native title with the page starting below the toolbar; no workaround was added.

## Recommendation

- **M1** stays as it is. This work does not change it.
- **Do not connect W1 to real notes yet.** First: your checklist, an independent review, green CI, and approval of the bridge, appearance and picture contracts above.
- **M2** can begin with the bridge design as soon as your checklist passes.

Model: Claude Opus 5.5 (claude-opus-5-5)

The top edge on macOS 26+ carries a paper-coloured fade (no blur; see W1_REFINEMENT.md) so text leaves softly under the toolbar and, in focus mode, under the title.
