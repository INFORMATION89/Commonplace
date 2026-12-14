# Commonplace for Mac

A native SwiftUI app over the shared Rust core. Local notes only; no sync and no
network access.

## Requirements

- macOS 14 or later to run.
- To build: a Mac with Xcode 26, [Rust](https://rustup.rs) (the version comes from
  `rust-toolchain.toml`) and [XcodeGen](https://github.com/yonaskolb/XcodeGen) 2.49.1.

## Build and run

From this folder:

```sh
rustup target add aarch64-apple-darwin x86_64-apple-darwin
./build-core.sh
xcodegen generate
xcodebuild test -project Commonplace.xcodeproj -scheme Commonplace -destination 'platform=macOS'
open Commonplace.xcodeproj
```

Then press Run in Xcode. Run `build-core.sh` again after changing the core. Check
formatting with `swift format lint --strict --recursive Sources Tests UITests`.

Each CI run also uploads a test build named `Commonplace-mac-test-build`.

## Where notes are stored

| Folder | Holds |
|---|---|
| `~/Library/Application Support/Commonplace/Library` | Your notes, as `.md` files. |
| `~/Library/Application Support/Commonplace/State` | Recovery copies, Recently Deleted and crash logs. |

Set `COMMONPLACE_DATA_DIR` to use another folder for testing.

Development builds are ad-hoc signed and not sandboxed. Sandboxing and real
signing come before the app is given to anyone else.
