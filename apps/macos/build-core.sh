#!/usr/bin/env bash
# Builds the shared Rust core as a universal dynamic library and PSC (sync) as a
# static one, and generates their Swift bindings into build/. Run before `xcodegen generate`.
# PSC is built from the commit in psc-revision, read out of a PSC checkout that is
# not touched: COMMONPLACE_PSC, or Personal-Systems-Coordinator beside this repository.
#   build-core.sh              universal (arm64 and x86_64), for Xcode and CI
#   build-core.sh --this-mac   this Mac's architecture only, for build-app.sh and swift test
set -euo pipefail

fail() {
    echo "build-core.sh: $1" >&2
    exit 1
}

[[ "$(uname -s)" == "Darwin" ]] || fail "this script only runs on macOS."
command -v cargo >/dev/null || fail "Rust is not installed (see https://rustup.rs)."

app_dir="$(cd "$(dirname "$0")" && pwd)"
core_dir="$app_dir/../../core"
out_dir="$app_dir/build"
# Outside the repository, like the other apps' build output.
export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$HOME/Library/Caches/Commonplace/cargo}"
# Keep in step with deploymentTarget in project.yml.
export MACOSX_DEPLOYMENT_TARGET=14.0

psc_revision="$(cat "$app_dir/psc-revision")"
psc_repo="${COMMONPLACE_PSC:-$(dirname "$(git -C "$app_dir" rev-parse --path-format=absolute --git-common-dir)")/../Personal-Systems-Coordinator}"
git -C "$psc_repo" cat-file -e "$psc_revision^{commit}" 2>/dev/null ||
    fail "PSC commit $psc_revision is not in $psc_repo (set COMMONPLACE_PSC to a PSC checkout, and fetch)."
psc_src="$HOME/Library/Caches/Commonplace/psc-$psc_revision"
if [[ ! -d $psc_src ]]; then
    rm -rf "$psc_src.partial"
    mkdir -p "$psc_src.partial"
    git -C "$psc_repo" archive "$psc_revision" | tar -x -C "$psc_src.partial"
    mv "$psc_src.partial" "$psc_src"
fi

library=libcommonplace_ffi.dylib
targets=(aarch64-apple-darwin x86_64-apple-darwin)
if [[ ${1:-} == --this-mac ]]; then
    case "$(uname -m)" in
        arm64) targets=(aarch64-apple-darwin) ;;
        *) targets=(x86_64-apple-darwin) ;;
    esac
fi

cd "$core_dir"
slices=()
for target in "${targets[@]}"; do
    cargo build --locked --release -p commonplace-ffi --lib --target "$target" ||
        fail "the core did not build for $target (is it added? rustup target add $target)."
    slices+=("$CARGO_TARGET_DIR/$target/release/$library")
done

rm -rf "$out_dir/core" "$out_dir/generated"
mkdir -p "$out_dir/core" "$out_dir/generated/include"
if ((${#slices[@]} > 1)); then
    lipo -create "${slices[@]}" -output "$out_dir/core/$library"
else
    cp "${slices[0]}" "$out_dir/core/$library"
fi
install_name_tool -id "@rpath/$library" "$out_dir/core/$library"
codesign --force --sign - "$out_dir/core/$library"

# The bindings are read from one thin slice; both describe the same interface.
cargo run --locked -p commonplace-ffi --features bindgen --bin commonplace-bindgen -- generate \
    --library "${slices[0]}" --language swift --no-format --out-dir "$out_dir/generated"
mv "$out_dir/generated/CommonplaceCoreFFI.h" "$out_dir/generated/include/"
mv "$out_dir/generated/CommonplaceCoreFFI.modulemap" "$out_dir/generated/include/module.modulemap"

cd "$psc_src"
psc_slices=()
for target in "${targets[@]}"; do
    cargo build --locked --release -p psc-ffi --lib --target "$target" || fail "PSC did not build for $target."
    psc_slices+=("$CARGO_TARGET_DIR/$target/release/libpsc_ffi.a")
done
rm -rf "$out_dir/psc"
mkdir -p "$out_dir/psc/generated" "$out_dir/psc/include"
# Only the static library goes here, so the linker cannot pick a dynamic one.
if ((${#psc_slices[@]} > 1)); then
    lipo -create "${psc_slices[@]}" -output "$out_dir/psc/libpsc_ffi.a"
else
    cp "${psc_slices[0]}" "$out_dir/psc/libpsc_ffi.a"
fi
cargo run --locked -p psc-ffi --features bindgen --bin psc-bindgen -- generate \
    --library "${psc_slices[0]}" --language swift --no-format --out-dir "$out_dir/psc/generated"
mv "$out_dir/psc/generated/psc_ffiFFI.h" "$out_dir/psc/include/"
mv "$out_dir/psc/generated/psc_ffiFFI.modulemap" "$out_dir/psc/include/module.modulemap"
# PSC's own file coordinator. Its keychain code needs a signed app, so the app has its own.
cp bindings/macos/Sources/PSC/ManagedFileCoordinator.swift "$out_dir/psc/generated/"
