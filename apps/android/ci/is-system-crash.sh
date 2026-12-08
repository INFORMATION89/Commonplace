#!/usr/bin/env bash
# Succeeds only when a test run was cut off by Android itself crashing, with no
# sign that a test failed on its own. Anything unclear counts as a failure.
set -euo pipefail

if [[ $# -ne 2 ]]; then
    echo "Usage: $0 <test run output> <test results folder>" >&2
    exit 2
fi

grep -q "INSTRUMENTATION_ABORTED: System has crashed" "$1" || exit 1

# A test that failed leaves a Java error or a stack trace behind.
failure='AssertionError|AssertionFailedError|ComparisonFailure|ComposeTimeoutException'
failure+='|(java|kotlin|android|androidx|org)\.[A-Za-z0-9_$.]*(Exception|Error)'
failure+='|(^|>)[[:space:]]*at [A-Za-z_$][A-Za-z0-9_$.<>]*\('
if grep -qE "$failure" "$1"; then
    exit 1
fi
if [[ -d "$2" ]] && grep -rqE --include='*.xml' "$failure" "$2"; then
    exit 1
fi
