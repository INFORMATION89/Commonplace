#!/usr/bin/env bash
# Package only the offline editor. No core, notes, file picker or native bridge.
set -euo pipefail
cd "$(dirname "$0")/.."
test -s dist/index.html
app="dist/Commonplace W1.app"
flags=(-parse-as-library -swift-version 6 -warnings-as-errors -O)
if [[ ${1:-} == --test ]]; then
    app="dist/W1-test.app"
    flags+=(-D W1_SMOKE)
fi
contents="$app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources"
cp dist/index.html "$contents/Resources/"
cp mac/Info.plist "$contents/"
swiftc "${flags[@]}" \
    -target "$(uname -m)-apple-macosx14.0" mac/Preview.swift -o "$contents/MacOS/Practice"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
if [[ ${1:-} == --test ]]; then
    timeout 45 "$contents/MacOS/Practice" -ApplePersistenceIgnoreState YES
fi
