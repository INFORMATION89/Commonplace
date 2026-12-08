#!/usr/bin/env bash
# Boots one emulator and runs every Android check on it. Used by CI (Linux, KVM).
set -euo pipefail

if [[ $# -ne 1 ]]; then
    echo "Usage: $0 <API level, as in the system image name, e.g. 26 or 37.0>" >&2
    exit 2
fi
api="$1"
image="system-images;android-$api;default;x86_64"
tools="$ANDROID_HOME/cmdline-tools/latest/bin"
android="$(cd "$(dirname "$0")/.." && pwd)"
export ANDROID_AVD_HOME="${RUNNER_TEMP:-/tmp}/android-avds"
export ANDROID_SERIAL=emulator-5580
log="${RUNNER_TEMP:-/tmp}/emulator-$api.log"
test_log="${RUNNER_TEMP:-/tmp}/instrumentation-$api.log"
test_results="$COMMONPLACE_BUILD_DIR/gradle-build/app/outputs/androidTest-results"
# Sized for GitHub's four-core, 16 GB Linux runner; API 37 crashed with 2 GB.
memory_mb=4096
cores=4
# Waits, in tries two seconds apart: for the boot, then for Android to hold still.
boot_tries=180
steady_tries=15

"$tools/sdkmanager" "$image" >/dev/null
mkdir -p "$ANDROID_AVD_HOME"
echo no | "$tools/avdmanager" create avd --force --name "api$api" --package "$image" --device pixel_6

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

# "Boot completed" comes before Android has settled. Wait until the services the
# tests use answer, from one unchanged system process, for a while.
wait_for_android() {
    local pid previous= steady=0
    for ((try = 0; try < boot_tries; try++)); do
        kill -0 "$emulator_pid" 2>/dev/null || { echo "The emulator exited." >&2; return 1; }
        pid="$(device pidof system_server || true)"
        if [[ -n "$pid" && "$pid" == "$previous" && "$(device getprop sys.boot_completed || true)" == 1 &&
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

adb shell input keyevent 82
for scale in window_animation_scale transition_animation_scale animator_duration_scale; do
    adb shell settings put global "$scale" 0
done

# The app must work with the network off. Older images have no command for it.
sdk="$(adb shell getprop ro.build.version.sdk | tr -d '\r')"
if ((sdk >= 30)); then
    adb shell cmd connectivity airplane-mode enable
    echo "Airplane mode on for API $sdk."
fi

pwsh "$android/test-core-on-device.ps1" -Serial "$ANDROID_SERIAL"

# The app's tests run a second time only if Android itself crashed and no test
# failed on its own. A failing test is never run again.
for attempt in 1 2; do
    rm -rf "$test_results"
    pwsh "$android/build.ps1" -DeviceTest -Serial "$ANDROID_SERIAL" 2>&1 | tee "$test_log" && break
    echo "--- What Android logged"
    device cat /proc/meminfo | head -3 || true
    adb logcat -d -b crash,system,events 2>/dev/null |
        grep -E "FATAL|Watchdog|WATCHDOG|lowmemory|am_crash|DeadSystem|system_server" | tail -80 || true
    if ((attempt == 2)) || ! bash "$android/ci/is-system-crash.sh" "$test_log" "$test_results"; then
        echo "The app's tests failed on API $api." >&2
        exit 1
    fi
    echo "::warning::Android crashed on API $api with no test failure. Running the tests once more."
    wait_for_android
done

bash "$android/ci/check-backup.sh"
