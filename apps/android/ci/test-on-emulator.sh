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

"$tools/sdkmanager" "$image" >/dev/null
mkdir -p "$ANDROID_AVD_HOME"
echo no | "$tools/avdmanager" create avd --force --name "api$api" --package "$image" --device pixel_6

adb start-server
"$ANDROID_HOME/emulator/emulator" -avd "api$api" -port 5580 -no-window -no-audio \
    -no-snapshot -no-boot-anim -gpu swiftshader_indirect -memory 2048 >"$log" 2>&1 &
emulator_pid=$!
cleanup() {
    adb emu kill >/dev/null 2>&1 || kill "$emulator_pid" 2>/dev/null || true
    wait "$emulator_pid" 2>/dev/null || true
}
trap 'tail -50 "$log"; cleanup' ERR
trap cleanup EXIT

booted=
for _ in {1..180}; do
    kill -0 "$emulator_pid" 2>/dev/null || { echo "The emulator exited while booting." >&2; tail -50 "$log"; exit 1; }
    booted="$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r' || true)"
    [[ "$booted" == 1 ]] && break
    sleep 2
done
[[ "$booted" == 1 ]] || { echo "The emulator did not boot in time." >&2; tail -50 "$log"; exit 1; }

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
pwsh "$android/build.ps1" -DeviceTest -Serial "$ANDROID_SERIAL"
bash "$android/ci/check-backup.sh"
