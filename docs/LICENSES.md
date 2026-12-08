# Dependencies and licences

Exact versions are pinned in `core/Cargo.toml`, `core/Cargo.lock` and the
`.csproj` files. `core/deny.toml` makes CI refuse unknown Rust licences or
sources. This list is a development record, not the notices file a release
would need; no release is planned yet.

## Rust, used directly

| Crate | Version | Licence | Why |
|---|---|---|---|
| blake3 | 1.8.9 | CC0-1.0 OR Apache-2.0 (with LLVM exception) | Detect outside changes |
| tempfile | 3.27.0 | MIT OR Apache-2.0 | Atomic writes |
| thiserror | 2.0.21 | MIT OR Apache-2.0 | Typed errors |
| trash | 5.4.0 | MIT | Recycle Bin |
| uniffi | 0.29.4 | MPL-2.0 | C# bindings |
| uuid | 1.29.3 | Apache-2.0 OR MIT | Note ids (UUIDv7) |
| proptest | 1.12.0 | MIT OR Apache-2.0 | Tests only |

Crates pulled in indirectly are under MIT, Apache-2.0, Unlicense/MIT, CC0,
Unicode-3.0 (`unicode-ident`) or MPL-2.0 (the UniFFI crates).

## Build tool

`uniffi-bindgen-cs` v0.10.0+v0.29.4, revision
`e4f18be96ca812571fd85fc39555646158b06b9c`, MPL-2.0. It generates the C#
bindings at build time; the generated file is not committed.

## .NET

| Package | Version | Licence |
|---|---|---|
| Microsoft.WindowsAppSDK | 2.7.0 | Microsoft Software License Terms (in the package) |
| Microsoft.Windows.SDK.BuildTools | 10.0.28000.3231 | Windows SDK licence (build only) |
| CommunityToolkit.Mvvm | 8.4.2 | MIT |
| MSTest | 4.5.3 | MIT (tests only) |
| Microsoft.NET.Test.Sdk | 18.12.0 | MIT (tests only) |
