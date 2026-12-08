#!/usr/bin/env bash
# After a failed test run, prints what Android recorded: memory, crash lines in
# the log and, for each native crash, the crashing thread's reason and frames.
# Uses root, so run it on a disposable emulator only.
set -euo pipefail

[[ "${ANDROID_SERIAL:-}" == emulator-* ]] || { echo "ANDROID_SERIAL must name an emulator." >&2; exit 1; }

# A crash loop records many; the first ones show the cause.
max_crashes=5

device() {
    adb shell "$@" 2>/dev/null | tr -d '\r'
}

# The crashing thread comes first in a tombstone and ends at the first row of
# dashes. Registers, memory, other threads and log lines are left out.
crashing_thread() {
    awk '
        /^--- --- ---/ { exit }
        /^(Build fingerprint|ABI|Cmdline|pid:|signal |Abort message|Cause)/ { print; next }
        /^backtrace:/ { frames = 1; print; next }
        frames && /^ +#[0-9]+ / { print; next }
        frames && !/^ / { frames = 0 }
    '
}

echo "--- What Android logged"
device cat /proc/meminfo | head -3 || true
adb logcat -d -b crash,system,events 2>/dev/null |
    grep -E "FATAL|Watchdog|WATCHDOG|lowmemory|am_crash|DeadSystem|system_server" | tail -80 || true

adb root >/dev/null || true
adb wait-for-device
tombstones="$(device ls /data/tombstones | grep -xE "tombstone_[0-9]+" | head -"$max_crashes" || true)"
if [[ -z "$tombstones" ]]; then
    echo "--- No native crash was recorded."
    exit 0
fi
for name in $tombstones; do
    echo "--- Native crash: $name"
    device cat "/data/tombstones/$name" | crashing_thread
done
