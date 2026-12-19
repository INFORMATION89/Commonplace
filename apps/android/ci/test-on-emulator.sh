#!/usr/bin/env bash
# Boots one emulator and runs every Android check on it. Used by CI (Linux, KVM).
set -euo pipefail

if [[ $# -ne 1 ]]; then
    echo "Usage: $0 <API level, as in the system image name, e.g. 26 or 37.0>" >&2
    exit 2
fi
api="$1"
image="system-images;android-$api;default;x86_64"
# Command-line tools 22.0. The runner's own 12.0 cannot read a version like 37.0:
# it creates the emulator as "android-0", and Android then crashes (see README).
# Google publishes SHA-1 040d3996a65543d22ec4bf73e4c37aa37a8d4af4 for this file;
# the SHA-256 was computed from a copy that matched it.
tools_build=15859902
tools_sha256=4e4c464f145a7512b57d088ac6c278c03c9eea610886b35a5e0804e74eedf583
tools_home="$ANDROID_HOME/cmdline-tools/commonplace-$tools_build"
tools="$tools_home/bin"
android="$(cd "$(dirname "$0")/.." && pwd)"
export ANDROID_AVD_HOME="${RUNNER_TEMP:-/tmp}/android-avds"
export ANDROID_SERIAL=emulator-5580
log="${RUNNER_TEMP:-/tmp}/emulator-$api.log"
# Sized for GitHub's four-core, 16 GB Linux runner; API 37 crashed with 2 GB.
memory_mb=4096
cores=4
# Waits, in tries two seconds apart: for the boot, then for Android to hold still.
boot_tries=180
steady_tries=15

if [[ ! -x "$tools/avdmanager" ]]; then
    download="$(mktemp -d)"
    curl -sSfL --retry 3 -o "$download/tools.zip" \
        "https://dl.google.com/android/repository/commandlinetools-linux-${tools_build}_latest.zip"
    echo "$tools_sha256  $download/tools.zip" | sha256sum --check --quiet
    unzip -q "$download/tools.zip" -d "$download"
    mv "$download/cmdline-tools" "$tools_home"
fi

"$tools/sdkmanager" "$image" >/dev/null
# Recorded so that a crash can be matched against known emulator and image issues.
grep -H "Pkg.Revision" "$tools_home/source.properties" "$ANDROID_HOME/emulator/source.properties" \
    "$ANDROID_HOME/system-images/android-$api/default/x86_64/source.properties" || true
mkdir -p "$ANDROID_AVD_HOME"
echo no | "$tools/avdmanager" create avd --force --name "api$api" --package "$image" --device pixel_6

# A wrong target configures the emulator's graphics wrongly without any error.
target="$(sed -n 's/^target=//p' "$ANDROID_AVD_HOME/api$api.ini" | tr -d '\r' || true)"
if [[ "$target" != "android-$api" ]]; then
    echo "The emulator was created for '$target', not 'android-$api'." >&2
    exit 1
fi
echo "Emulator target: $target"

adb start-server
"$ANDROID_HOME/emulator/emulator" -avd "api$api" -port 5580 -no-window -no-audio \
    -no-snapshot -no-boot-anim -gpu swiftshader_indirect \
    -memory "$memory_mb" -cores "$cores" >"$log" 2>&1 &
emulator_pid=$!
cleanup() {
    adb emu kill >/dev/null 2>&1 || kill "$emulator_pid" 2>/dev/null || true
    wait "$emulator_pid" 2>/dev/null || true
}
trap 'tail -50 "$log"; cleanup' ERR
trap cleanup EXIT

device() {
    adb shell "$@" 2>/dev/null | tr -d '\r'
}

# Setup commands only (never a test). adb exits 255 when its connection to the
# emulator breaks, for instance while Android restarts a service just after it
# looked ready (API 26 did this once, with no message). Wait for the device, log
# each failure and the device list, and retry only that case.
setup_tries=4
adb_setup() {
    local status try
    for ((try = 1; try <= setup_tries; try++)); do
        if timeout 120 adb wait-for-device && adb "$@"; then
            return 0
        else
            status=$?
        fi
        echo "adb $* failed with exit status $status (try $try of $setup_tries)." >&2
        adb devices -l >&2 || true
        ((status == 255)) || return "$status"
        sleep 5
    done
    echo "adb $* kept failing; giving up." >&2
    return 1
}

# "Boot completed" comes before Android has settled. Wait until the services the
# tests use answer, from one unchanged system process, for a while.
wait_for_android() {
    local pid previous= steady=0
    for ((try = 0; try < boot_tries; try++)); do
        kill -0 "$emulator_pid" 2>/dev/null || { echo "The emulator exited." >&2; return 1; }
        pid="$(device pidof system_server || true)"
        if [[ -n "$pid" && "$pid" == "$previous" && "$(adb get-state 2>/dev/null || true)" == device &&
            "$(device getprop sys.boot_completed || true)" == 1 &&
            -n "$(device getprop ro.product.cpu.abi || true)" &&
            "$(device service check activity || true)" == *": found"* &&
            "$(device service check package || true)" == *": found"* ]]; then
            steady=$((steady + 1))
        else
            steady=0
        fi
        ((steady >= steady_tries)) && return 0
        previous="$pid"
        sleep 2
    done
    echo "Android did not become ready in time." >&2
    return 1
}
wait_for_android

# A UI test taps the first window it finds. Keep the screen on and unlocked, and
# wait (up to about 30 seconds) until Android no longer reports a lock screen. A
# touch sent to a screen that is still locking fails with "Failed to inject touch
# input". The lock screen's field names differ between versions, so a version
# that reports none passes at once.
adb_setup shell svc power stayon true || true
adb_setup shell settings put global stay_on_while_plugged_in 7 || true
adb_setup shell input keyevent 224 || true
adb_setup shell wm dismiss-keyguard || true
adb_setup shell input keyevent 82
for ((try = 0; try < 15; try++)); do
    locked="$(adb shell dumpsys window 2>/dev/null | tr -d '\r' |
        grep -E -c 'mShowingLockscreen=true|isKeyguardShowing=true|mKeyguardShowing=true|mDreamingLockscreen=true' || true)"
    [[ "$locked" == 0 ]] && break
    adb_setup shell wm dismiss-keyguard || true
    sleep 2
done
echo "Lock screen reports left: ${locked:-unknown}."
for scale in window_animation_scale transition_animation_scale animator_duration_scale; do
    adb_setup shell settings put global "$scale" 0
done

# The app must work with the network off. Older images have no command for it.
sdk="$(adb_setup shell getprop ro.build.version.sdk | tr -d '\r')"
if [[ ! "$sdk" =~ ^[0-9]+$ ]]; then
    echo "Could not read the Android version (got '$sdk')." >&2
    exit 1
fi
if ((sdk >= 30)); then
    adb_setup shell cmd connectivity airplane-mode enable
    echo "Airplane mode on for API $sdk."
fi

pwsh "$android/test-core-on-device.ps1" -Serial "$ANDROID_SERIAL"

# A failed run is never repeated. It prints what Android recorded about it.
if ! pwsh "$android/build.ps1" -DeviceTest -Serial "$ANDROID_SERIAL"; then
    bash "$android/ci/print-crash.sh" || true
    echo "The app's tests failed on API $api." >&2
    exit 1
fi

# The API 31 image's local transport stores backups in a form the marker search
# cannot read (101 files taken, none matched; API 37 finds its marker), so the
# check's own positive control cannot pass there. It runs on API 37.
if [[ "$api" == "37.0" ]]; then
    bash "$android/ci/check-backup.sh"
fi

# Reuse the accelerated current-API device after all reliability checks.
if [[ "$api" == "37.0" ]]; then
    bash "$android/w1/test-on-emulator.sh"
fi
