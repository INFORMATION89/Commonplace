#!/usr/bin/env bash
# Package the offline editor with its native Mac window. Invented notes only:
# no core, vault, file picker, saving or network.
#   build.sh          dist/Commonplace W1.app
#   build.sh --test   a separate test app that drives itself, then quits
# W1_SHOTS=<folder> also saves pictures of the test app's own windows.
set -euo pipefail
cd "$(dirname "$0")/.."
test -s dist/index.html || { echo "Run npm run build first" >&2; exit 1; }
app="dist/Commonplace W1.app"
flags=(-parse-as-library -swift-version 6 -warnings-as-errors -O)
if [[ ${1:-} == --test ]]; then
    app="dist/W1-test.app"
    flags+=(-D W1_SMOKE)
fi
# The Command Line Tools ship the newest SDK without SwiftUI's macro plugin.
# Fall back to the newest SDK that does not need it.
if [[ -z ${SDKROOT:-} && $(xcode-select -p) == */CommandLineTools ]]; then
    for sdk in /Library/Developer/CommandLineTools/SDKs/MacOSX26.[0-9]*.sdk; do export SDKROOT=$sdk; done
fi
contents="$app/Contents"
rm -rf "$app"
mkdir -p "$contents/MacOS" "$contents/Resources"
cp dist/index.html "$contents/Resources/"
cp mac/Info.plist "$contents/"
commit=${W1_COMMIT:-$(git rev-parse HEAD 2>/dev/null || true)}
[[ -n $commit ]] && plutil -replace CFBundleShortVersionString -string "W1 ${commit:0:7}" "$contents/Info.plist"
if [[ ${1:-} == --test ]]; then
    plutil -replace CFBundleIdentifier -string org.commonplace.writing.preview.test "$contents/Info.plist"
fi
swiftc "${flags[@]}" -target "$(uname -m)-apple-macosx14.0" mac/*.swift -o "$contents/MacOS/Practice"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
if [[ ${1:-} == --test ]]; then
    "$contents/MacOS/Practice" -ApplePersistenceIgnoreState YES
fi
