# Commonplace Evaluation for Mac

A native Mac writing app over the shared Rust core and the shared editor page. Local notes only; no
sync and no network. It works on its own **evaluation library**, never on another version's notes.

## What it does

A sidebar lists notes by date (Today, Yesterday, Previous 7 Days, Previous 30 Days, then months), by binder, or without groups. View Options also sorts by title or last edited. Rows show the title, preview and folder path; the list includes search and Recently Deleted. Note Info shows the last edited date. One window writes the open note.
⌘N starts a note with the cursor in the title; Return moves to the text. ⌥⌘⌫ deletes at once with an
Undo message; permanent deletion asks. Looks and pictures are kept with the library. The last note
and place come back at launch (a per-device setting).

## Where notes are stored

| Folder (under `~/Library/Application Support/Commonplace Evaluation`) | Holds |
|---|---|
| `Library` | Notes as `.md` files, `.commonplace/looks.json`, `attachments/`. |
| `State` | Recovery copies, Recently Deleted and crash logs. |

The app refuses to open `Commonplace` or `Commonplace M1 Preview`. `COMMONPLACE_DATA_DIR` picks another
folder for testing (same refusal). Invented starter notes are added only when the library is first created.

## Build

Two ways; both need Rust (version from `rust-toolchain.toml`) and `npm run build` in `../../editor`.

**Command Line Tools only (no Xcode), to run it yourself:**

```sh
./build-core.sh --this-mac
./build-app.sh            # dist/Commonplace Evaluation.app
./build-app.sh --test     # self-test: drives its own window on practice notes, never a library
./test-logic.sh           # the logic tests (model, store, paths, dates)
```

**Xcode 26 and [XcodeGen](https://github.com/yonaskolb/XcodeGen) 2.49.1 (CI):**

```sh
./build-core.sh && xcodegen generate
xcodebuild test -project Commonplace.xcodeproj -scheme Commonplace -destination 'platform=macOS'
```

CI uploads `commonplace-evaluation-mac-<commit>` with the built app. Check formatting of the logic and
tests with `swift format lint --strict --recursive Sources/Notes Tests UITests`.

The build is ad-hoc signed and not sandboxed.
