# Commonplace Evaluation for Mac

A native Mac writing app over the shared Rust core and the shared editor page. Notes are local, and
sync to a GitHub repository is optional: nothing goes over the network until you connect one. After your
first **Sync now**, the app also syncs by itself until you turn **Sync automatically** off.
It works on its own **evaluation library**, never on another version's notes.

## What it does

A sidebar lists notes by date (Today, Yesterday, Previous 7 Days, Previous 30 Days, then months), by section or notebook, or without groups. View Options also sorts by title or last edited. Rows show the title, preview and folder path; the list includes search and Recently Deleted. Note Info shows the last edited date. One window writes the open note.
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

CI uploads `commonplace-evaluation-mac-<commit>` with the built app for level 3 changes and full runs. Check formatting of the logic and
tests with `swift format lint --strict --recursive Sources/Notes Tests UITests`.

The build is ad-hoc signed and not sandboxed.

## Measure and photograph the app

`measure.sh` runs the test app on invented notes in a temporary folder, one scenario per launch, in a window that stays behind your other windows.

```bash
apps/macos/measure.sh --list
```

```bash
apps/macos/measure.sh switch-tasks scroll-notes
```

Options: `--dark`, `--width 240`, `--repeats 9`, `--out FOLDER`, `--no-build`. `all` runs everything. It prints the folder with `results.txt`, `results.json` and the pictures. Exit status 0 means every scenario ran in full, 1 means something failed and 2 means something was not run. A scenario that skipped a measurement or a picture is "partly run".

The display must be on and unlocked. Otherwise every scenario reports NOT RUN.

What the numbers mean:

- A switch time runs from the action to the first frame the app hands to the window server with the new content. It does not include the time the screen takes to show it.
- Dropped frames are screen refreshes the main thread was too busy to take. A fade that Core Animation runs by itself can stay smooth through them. On a window that other windows cover, macOS may send no refresh callbacks, and the times then say that frames were not counted.
- The picture runs (`scroll-*`, `fades`, `sidebar`) take pictures on the main thread, so read no times from them. Fades change faster than pictures can be taken; the sheet shows what it caught.
- The window is covered and only acts as the key window. Real clicks, swipes, hover, colors of a truly focused window and the overall feel still need a person.

To add a scenario, add one entry to `MeasureScenarios.all` in `Sources/App/MeasureScenarios.swift` and its name to `scenarios` in `measure.sh`. The code is compiled only into the test build.
