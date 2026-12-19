#!/usr/bin/env bash
# A successful Activity launch alone does not guarantee a working WebView.
set -euo pipefail
[[ "${ANDROID_SERIAL:-}" == emulator-* ]] || { echo "Expected a disposable emulator" >&2; exit 1; }
cd "$(dirname "$0")"
(
    cd ../../../editor
    npm ci --ignore-scripts --no-audit
    npm run lint
    npm test
    npm run build
)
bash build.sh --with-tests
dist=../../../editor/dist
adb install --no-incremental -r "$dist/Commonplace-W1.apk"
adb install --no-incremental -t -r "$dist/W1-test.apk"
result=$(timeout 240 adb shell am instrument -w org.commonplace.writing.test/.WritingTest | tr -d '\r')
echo "$result"
grep -Fxq "INSTRUMENTATION_RESULT: w1=passed" <<< "$result"
grep -Fxq "INSTRUMENTATION_CODE: -1" <<< "$result"
