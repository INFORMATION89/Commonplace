#!/usr/bin/env bash
# Runs the note logic's tests with SwiftPM and swift-testing, which the Command
# Line Tools include. Needs build-core.sh --this-mac first. Xcode runs the same
# tests through project.yml.
set -euo pipefail
cd "$(dirname "$0")"
[[ -s build/core/libcommonplace_ffi.dylib && -s build/psc/libpsc_ffi.a ]] || { echo "Run ./build-core.sh --this-mac first" >&2; exit 1; }
# The Command Line Tools ship the newest SDK without SwiftUI's macro plugin.
if [[ -z ${SDKROOT:-} && $(xcode-select -p) == */CommandLineTools ]]; then
    for sdk in /Library/Developer/CommandLineTools/SDKs/MacOSX26.[0-9]*.sdk; do export SDKROOT=$sdk; done
fi
# One job at a time: with the Command Line Tools, parallel compiles fail to load the test macros.
run() { swift test --jobs 1 --scratch-path "${TMPDIR:-/tmp}/commonplace-logic-build" -Xlinker -rpath -Xlinker "$PWD/build/core" "$@" 2>&1; }
# The Command Line Tools sometimes fail to load the test macros on a rebuild; the second try works.
out=$(run "$@") || true
for _ in 1 2; do
    if grep -q "plugin for module 'TestingMacros' not found" <<<"$out"; then out=$(run "$@") || true; fi
done
echo "$out"
grep -q "Test run with .* passed" <<<"$out"
