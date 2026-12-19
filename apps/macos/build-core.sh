#!/usr/bin/env bash
# Builds the shared Rust core as a universal dynamic library and generates its
# Swift bindings into build/. Run before `xcodegen generate`.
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
