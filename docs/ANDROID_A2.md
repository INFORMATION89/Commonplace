# Android A2 · Write, format and return safely

18 December 2026 · Model: GPT-6 · Owner-approved A2 assignment including AndroidX WebKit

**The first useful demonstration is editing a search result with the keyboard open.** Find Work/Trip from A1, select a phrase, make it bold, inspect the Markdown, undo and redo, then go Back while a save is pending. Return to the same results. Reopen after a cold start and check the exact saved text. A convincing toolbar alone cannot answer whether the editor is safe to leave.

Read the [modern Android writing supplement](ANDROID_A2_MODERN.md) for Android 15–18 priorities, system features to reuse, the title-focus risk and the isolated slash-menu experiment. The evaluation priority leaves minimum SDK and CI policy unchanged.

## Evidence and limits

This is a source review. No Android build or device run was performed for A2. Paths below refer to the indicated local Git snapshots. Use `git show <revision>:<path>` from the Commonplace repository.

| Inspected snapshot | What it establishes | What remains open |
| --- | --- | --- |
| A1 `3a2eae067a16d53fd05db57a84fe8e6361fac871`, `docs/testing/ANDROID_A1.md` | Separate app, synthetic notes, Android search and return, existing Rust saves. A1 reports 21 app and 96 device core tests on a Pixel 7. | Those tests exercised the native text field. A1 also reports Android 16 launch and search, plus four API 26 screen checks. Independent review, TalkBack speech and remote CI remain open. Confirm the accepted head before branching. |
| A1 `apps/android/w1/WritingActivity.java` and `docs/testing/W1_COMPLETION.md` | Local HTML, network disabled, system insets, renderer failure UI. W1 exercised selection, rotation and source switching on WebView 134. | W1 has no stored-note bridge. Restarting the sample discards edits. Its long-press issue at a styled-word boundary needs a real keyboard check. |
| M2 `49063bb69bff33a30e195d781669665b3e9eb4f0`, `docs/specs/EDITOR_HOST.md`, `editor/src`, `apps/macos/Sources/Notes/NotesModel.swift` | The evaluated shared editor already supports exact text, revisions, safe switching, undo, appearance and conflicts. D-073 improves image stability. D-102, D-104 and D-105 refine slash dismissal and focus. | Mac can delay quitting. Android cannot count on a final callback. Neither desktop motion nor a second title field belongs in the phone shell by default. |

A1 and the inspected M2 head have identical editor host contract, lockfile, `main.mjs`, `host.mjs` and `library.mjs`. Later edits affect editor behavior, widgets, dragging, CSS and configuration. Branch from the A1 checkpoint in the existing Android session. Keep independent review open before merge. Coordinate with the editor owner to include reviewed portable fixes once. Avoid importing unrelated Mac work or maintaining an Android editor fork.

## A phone walkthrough

| Moment | Android preview behavior | Existing behavior to reuse |
| --- | --- | --- |
| Open an existing result | Show the document at its reading position. Keep the keyboard closed until a tap. New Note instead requests body focus once ready. | A1 selection and query, M2 `open` and `place`. The page already avoids initial focus on coarse pointers. |
| Name the note | Keep one editable title at the head of the page. Use the native app bar for navigation, save status and overflow. Keep native Rename available from the list. | The shared title participates in `take`, Return, blur and late-edit detection. A second editable Compose title would create two pending names. |
| Edit with Gboard | Keep a stable row above the keyboard. Start with Bold, Italic, Checklist and More. Put Undo and Redo in stable native slots when width allows. Expose Source from the note menu. | Use the command IDs and enabled/active states from the editor. Preserve visual Markdown as default and editable source as the second view. Keep document typography independent of Roboto Flex UI. |
| Select and format | Let Android own selection handles and the clipboard menu. Wait until selection settles. Keep formatting away from the handles. Offer the approved floating and keyboard-adjacent placements, defaulting to the latter for the trial. | W1 `controls.mjs` demonstrates both placements. Native `tools` only describes a nonempty selection. A docked row must also work at a caret using command state. |
| Insert a list | Type a slash at an empty paragraph or open More. Keep the caret in the editor while showing applicable commands. Dismissing leaves typed text in place. | `slash.mjs` owns filtering, range replacement and keyboard choice. Keep URLs, paths, code and composing text out of the slash menu. |
| Return | Dismiss the active menu first. Allow the system to dismiss its keyboard. When leaving the note, wait for a confirmed save and close before revealing the library. | A1 restores the results. A cancelled predictive Back gesture must leave the editing session intact. |
| Enlarge text or rotate | Let controls move into labeled overflow before shrinking targets. Preserve selection, reading position and the visible paragraph. Avoid moving an open selection toolbar on every scroll frame. | Material defaults, A1 theme and W1 placement logic. Keep the toolbar opaque initially. A1's Haze measurements over a scrolling list say nothing about an editor WebView. |

**Placement trade-off.** Docking costs one line of writing space but keeps actions reachable and avoids collision with the selection menu. Floating preserves space but needs accurate coordinates under zoom, rotation and split screen. Keep the user's placement choice for the session. If the selection cannot be placed safely, use the docked position. Do not invent a new persisted preference.

## Reuse the editor without shipping the browser harness

1. Build the existing offline artifact with `editor/build.mjs`. Preserve its script hash, font verification, licenses and content security policy. Package the generated result as a build input outside Git. Use one WebView for the editing area only. Keep library, controls, menus, errors and save feedback in Compose.
2. **Two gates need attention.** `main.mjs` selects native mode through Apple's message handler and only enters library mode when `commonplaceLibrary` is also true. Loading W1 HTML as-is shows browser controls and sample notes. Add an explicit Android transport choice at the shared entry point before startup. Route the existing `NativeHost` post function through that choice. Keep Mac and browser behavior intact. Missing transport in A2 must show an unavailable editor, never an invented replacement note.
3. Reuse `window.commonplace.call` and the existing message schemas. The Android adapter handles serialization, origin checks, request lifetime and delivery. Do not expose arbitrary native methods or introduce another command catalogue. The current `ready` is sent during `host.attach`, before the call function is assigned. Dispatch the first open after startup completes. Require an empty initial notes list and the expected session's revision-zero reply.
4. Merge partial `state` updates. Omitted fields retain their values. Clear previous UI state at a session boundary and ignore stale callbacks. Never log payloads, titles, URLs, search results or outline text. Some presentation messages lack a session. Bind them to the active page and dismiss stale menus before switching. Never let a delayed toolbar tap act on another note.
5. Use `run` with `bold`, `italic`, `task`, `undo`, `redo` and `source`. Treat a rejected command as unexecuted. CodeMirror can be composing even with a selection. Do not replay a command against a later selection. Preserve platform clipboard handling and the editor's Markdown-aware copy/paste.
6. **Open question for slash dismissal.** `slashChoose` and `slashHover` exist. Escape clears the editor's slash state, but the inspected host exposes no equivalent dismissal call for native Back or scroll. Hiding the popup alone can leave Enter targeting an invisible command. Verify an existing dismissal route before promising parity. If none exists, request a narrow bridge decision. Do not simulate keystrokes or silently add a message. Reproduce by typing a slash, pressing Back to dismiss the menu, then pressing hardware Enter. Expect an ordinary newline and no command execution. If blocked, keep the explicit More route available and report typed slash as incomplete.

### Transport decision

Use [AndroidX WebKit 1.18.0](https://developer.android.com/jetpack/androidx/releases/webkit) for the preview and verify dependency resolution. It is absent from A1's direct catalog. Android's [bridge guide](https://developer.android.com/develop/ui/views/layout/webapps/native-api-access-jsbridge?hl=en) recommends an origin-limited message listener. Register it before loading the local page. Check [runtime feature support](https://developer.android.com/reference/androidx/webkit/WebViewCompat), the single exact HTTPS origin, expected page, main frame and current WebView. Keep the app offline and intercept only packaged resources. Reject navigation, file and content access, untrusted frames and external loads. Validate data types and permitted operations. Pass data through serialization, never raw text interpolated into executable code.

The platform message-port alternative can avoid a new direct dependency but requires a separate startup handshake and port lifetime handling. Prefer the listener. If unavailable, leave the saved note untouched and offer a safe return to the list. An unrestricted JavaScript interface is unsuitable. The WebView provider version matters independently of the Android API level.

### Keyboard and lifecycle

- A1's `EditorScreen.kt` already consumes scaffold insets and applies keyboard padding. W1 also pads its container, and the document declares `interactive-widget=resizes-content`. [WebView M139 introduced keyboard-driven visual viewport resizing](https://developer.android.com/develop/ui/views/layout/webapps/understand-window-insets). W1's M134 result predates this. Let Compose position the dock and size the editor to the remaining space. Pass only unhandled insets onward. Check for both a hidden final line and a double gap. Do not copy all three padding strategies.
- Use [AndroidView lifecycle guidance](https://developer.android.com/develop/ui/compose/migrate/interoperability-apis/wrap-webview-in-compose). Create the page once for the live host. Never load HTML in a recomposition update or retain an Activity in the process-wide notes session. Separate a resize from Activity recreation. Preserve the live editor where possible. A reading place cannot reconstruct an unsaved selection or undo history after process death.
- Test Gboard suggestions, accent composition, emoji, deletion at a styled boundary and a hardware keyboard. [CodeMirror's composition flags](https://codemirror.net/docs/ref/#view.EditorView.composing) already guard commands in the pinned view 6.44.3. Never force a composition to finish just to display a toolbar.

## Saving is the critical integration change

A1's `NotesSession.saveNow`, `stop`, `refresh` and `apply` depend on the Compose text field. Connecting the WebView while these paths still save `editor.text` could put an old draft back on disk. In A2 keep one live text owner, the page. Android holds the last durable base and temporary snapshots for a specific save or recovery. Retain `Document`, `NoteStore` and the existing single writer. Keep the plain-editor path isolated from the A2 session.

| Event | Required behavior from the existing contract |
| --- | --- |
| First edit | A new session starts at revision zero. Mark changes pending. Use the configured pause and maximum wait during continuous typing. Never disable input during a write. |
| Snapshot and acknowledgement | Always take from the active page before leaving, even if the last change notification has not arrived. Save exact bytes through the existing hash-checked path. Acknowledge the revision actually written. Later typing stays pending. Apply a core-added ID through `saved` outside undo. Opening or changing views alone must leave Markdown untouched. |
| Title and appearance | Process the pending title even if the body is unchanged. Preserve the existing title conflict rules. Save text before appearance. Do not discard unknown looks or offer persistence where the host cannot support it. |
| Open another result or close | Use the exact session, revision and title made safe as `leaving`. Match the active session before dispatch, on execution and on reply. In `library.mjs`, a missing or mismatched leaving token does not itself block a switch. On `behind`, take and save again. Never replace a save with a newer navigation request. |
| Conflict or error | Follow the Mac model's order for a conflict copy, `adopt` then `saved`. Keep the original, the copy and subsequent edits distinct. If a write fails, keep the page and an actionable error. Preserve the established recovery-copy path. Never treat missing, partial or invalid replies as empty content. |
| Background or return | Autosave while active. Request a prompt snapshot on stop without blocking the UI. On resume, reconcile outstanding work before refresh or reload. [Android lifecycle guidance](https://developer.android.com/guide/components/activities/activity-lifecycle.html) gives no guarantee that an asynchronous last save will finish. Measure the actual loss window. |
| Renderer failure | Follow [Android's termination guidance](https://developer.android.com/develop/ui/views/layout/webapps/handle-termination). Discard the dead view, invalidate its replies, secure any pending failed-save snapshot, then reopen the durable version in a fresh view with an honest warning. Whole-app death is a separate case. Never store note contents in saved UI state. |

### A save race the preview must survive

Suppose the app takes revision 7 of Work/Trip. While the writer is busy, the user types one more word and taps Back. Revision 7 succeeds. The app acknowledges only 7. Even if the revision 8 notification is late, closing with the last safe revision must return `behind`. Take 8, save, acknowledge, then close against 8. If that write fails, stay on Work/Trip with the new word visible. Repeat with a title-only edit, since a title can change without increasing the body revision. Use controlled delays in a test double, never timing guesses in the app.

**Residual risk.** With the current contract, edits held only in a killed renderer cannot be retrieved. A2 must demonstrate and report this boundary. A new durable journal, continuous draft mirror or bridge change requires a separate decision. Synthetic notes only.

## Approved independent assignment and stopping point

One Android session owns the evaluation variant, native host and focused tests. Reserve the minimal shared entry-point and transport edits with the editor owner first. Keep A1 installed separately. No new Rust API, storage format, PSC changes, external navigation or real libraries.

1. **First prove the connection.** Open one synthetic note, round-trip mixed line endings and switch views without touching the file. Exercise a stale session, a late save reply and a failed load before extending the UI.
2. **Complete the phone workflow.** Deliver the walkthrough above in a separate A2 APK. Preserve existing attachment Markdown and show an explicit unsupported action for unavailable imports. Resolve any incoming attachment request using the existing failure response. Defer attachment acquisition, full appearance panels, advanced table controls and focus refinements. Keep existing document content intact.
3. **Review evidence once.** Reuse `editor/test/library.cjs`, `interaction.test.mjs`, A1 device tests and the existing W1 smoke check. Run editor lint, tests, build and targeted browser contract checks when shared files change. The CJS library suite is separate from npm test. Run Android build, lint, device and relevant recovery coverage on the actual A2 host. A1's instrumented variant alone cannot prove the new host ran. Keep all required CI.

| Focused exercise | Pass condition |
| --- | --- |
| Work/Trip with Gboard and a hardware keyboard | Selection survives Bold, both views edit the same note, Undo and Redo work, no duplicate input, last line remains visible. |
| Type during a delayed save, rename and immediately go Back | Latest text and title reopen together. Old acknowledgements cannot mark newer text clean. A1 query and position survive. |
| Mixed LF, CRLF, CR, BOM, protected front matter, first ID insertion | Compare exact original and resulting bytes. Only intended edits and the allowed ID insertion differ. |
| Rapid A → B → A, outside modification and failed save | Old callbacks cannot change the new session. Preserve both versions and verify recovery or visible failure. |
| Rotate, background, kill renderer and separately restart app | Distinguish retained live state from last durable state. Record any loss, prevent blank writes and verify the warning. |
| TalkBack touch and speech, large text, dark theme and reduced motion | Title, editor, selection, formatting state, errors and exit remain reachable. Record actual WebView and keyboard versions. |

Return the APK, exact revisions, phone evidence, preservation results and unverified cases for independent review. Stop before real data or merge.

**Owner approval covers** the synthetic A2 scope, one shared editable title, docked default with floating option, the Android transport implementation and AndroidX WebKit dependency. Preserve the current message contract. Any necessary extension, including slash dismissal or editing-target reporting, returns separately with evidence.
