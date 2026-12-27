#!/usr/bin/env bash
# Builds the evaluation app with the Command Line Tools alone (no Xcode):
#   build-app.sh          dist/Commonplace Evaluation.app
#   build-app.sh --test   dist/Evaluation-selftest.app, which drives its own window on the editor's
#                         practice notes (never a library), prints what it checked, then quits
#   build-app.sh --test --no-launch   builds that app and does not start it (measure.sh uses this)
# Needs `npm run build` in editor/ and `./build-core.sh --this-mac` first (this script runs the
# second one if the core is missing). SELF_TEST_SHOTS=<folder> also saves pictures of the test app's windows.
set -euo pipefail
cd "$(dirname "$0")"
test -s ../../editor/dist/index.html || { echo "Run npm run build in editor/ first" >&2; exit 1; }
[[ -s build/core/libcommonplace_ffi.dylib && -s build/psc/libpsc_ffi.a ]] || ./build-core.sh --this-mac
app="dist/Commonplace Evaluation.app"
flags=(-parse-as-library -swift-version 6 -warnings-as-errors -O)
if [[ ${1:-} == --test ]]; then
    app="dist/Evaluation-selftest.app"
    flags+=(-D SELF_TEST)
fi
# The Command Line Tools ship the newest SDK without SwiftUI's macro plugin.
# Fall back to the newest SDK that does not need it.
if [[ -z ${SDKROOT:-} && $(xcode-select -p) == */CommandLineTools ]]; then
    for sdk in /Library/Developer/CommandLineTools/SDKs/MacOSX26.[0-9]*.sdk; do export SDKROOT=$sdk; done
fi
target="$(uname -m)-apple-macosx14.0"
work="${TMPDIR:-/tmp}/commonplace-app-build"
rm -rf "$work" "$app"
mkdir -p "$work" "$app/Contents/MacOS" "$app/Contents/Resources" "$app/Contents/Frameworks"
# The generated bindings are not written for the Swift 6 language mode: they are built apart.
swiftc -c -parse-as-library -swift-version 5 -target "$target" -module-name CommonplaceCore \
    -emit-module -emit-module-path "$work/CommonplaceCore.swiftmodule" -I build/generated/include \
    -o "$work/CommonplaceCore.o" build/generated/CommonplaceCore.swift
swiftc -c -wmo -parse-as-library -swift-version 5 -target "$target" -module-name PSC \
    -emit-module -emit-module-path "$work/PSC.swiftmodule" -I build/psc/include \
    -o "$work/PSC.o" build/psc/generated/*.swift
swiftc "${flags[@]}" -target "$target" -I "$work" -I build/generated/include -I build/psc/include \
    Sources/App/*.swift Sources/Notes/*.swift "$work/CommonplaceCore.o" "$work/PSC.o" \
    build/psc/libpsc_ffi.a -framework Security -framework CoreFoundation -liconv \
    -L build/core -lcommonplace_ffi -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
    -o "$app/Contents/MacOS/CommonplaceEvaluation"
cp ../../editor/dist/index.html "$app/Contents/Resources/"
cp build/core/libcommonplace_ffi.dylib "$app/Contents/Frameworks/"
cp Info.plist "$app/Contents/"
commit=${EVALUATION_COMMIT:-$(git rev-parse HEAD 2>/dev/null || true)}
[[ -n $commit ]] && plutil -replace CFBundleShortVersionString -string "Evaluation ${commit:0:7}" "$app/Contents/Info.plist"
if [[ ${1:-} == --test ]]; then
    plutil -replace CFBundleIdentifier -string org.commonplace.mac.evaluation.selftest "$app/Contents/Info.plist"
fi
codesign --force --sign - "$app/Contents/Frameworks/libcommonplace_ffi.dylib"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
if [[ ${1:-} == --test && ${2:-} != --no-launch ]]; then
    "$app/Contents/MacOS/CommonplaceEvaluation" -ApplePersistenceIgnoreState YES
fi
