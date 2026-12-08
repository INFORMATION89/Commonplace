#!/usr/bin/env bash
# Asks Android to back the app up and checks that none of its files were taken.
# Changes backup settings and uses root, so run it on a disposable emulator only.
set -euo pipefail

[[ "${ANDROID_SERIAL:-}" == emulator-* ]] || { echo "ANDROID_SERIAL must name an emulator." >&2; exit 1; }
package=org.commonplace.android
apk="$COMMONPLACE_BUILD_DIR/gradle-build/app/outputs/apk/debug/app-debug.apk"
transport=com.android.localtransport/.LocalTransport
marker=commonplace-backup-marker

adb install -r "$apk"
sdk="$(adb shell getprop ro.build.version.sdk | tr -d '\r')"
adb root
adb wait-for-device
adb shell bmgr enable true
adb shell bmgr transport "$transport"

# One marker where backup would normally look, one where the notes live.
adb shell "run-as $package sh -c 'mkdir -p files no_backup/Library && echo $marker > files/marker.md && echo $marker > no_backup/Library/marker.md'"

# Counts the markers in everything the local backup transport has stored.
stored_markers() {
    adb shell "find /data/data/com.android.localtransport /cache/backup -type f 2>/dev/null | xargs -r grep -a -c $marker 2>/dev/null | grep -v ':0\$' || true" | tr -d '\r'
}

echo "--- Cloud backup, API $sdk"
result="$(adb shell bmgr backupnow "$package")"
echo "$result"
grep -q "Backup is not allowed" <<<"$result" || { echo "Android did not refuse the backup." >&2; exit 1; }
found="$(stored_markers)"
[[ -z "$found" ]] || { echo "App files were backed up: $found" >&2; exit 1; }

# From API 31 a phone-to-phone transfer ignores allowBackup, so the extraction
# rules have to exclude everything on their own.
if ((sdk >= 31)); then
    echo "--- Device-to-device transfer, API $sdk"
    adb shell "settings put secure backup_local_transport_parameters 'is_device_transfer=true'"
    adb shell bmgr transport "$transport"
    adb shell bmgr backupnow "$package"
    found="$(stored_markers)"
    [[ -z "$found" ]] || { echo "App files were transferred: $found" >&2; exit 1; }
    adb shell settings delete secure backup_local_transport_parameters
fi

adb shell pm clear "$package"
echo "No app files left the device through backup."
