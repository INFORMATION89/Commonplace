#!/usr/bin/env bash
# Asks Android to back the app up and checks that none of its files were taken.
# Changes backup settings and uses root, so run it on a disposable emulator only.
set -Eeuo pipefail
trap 'status=$?; echo "check-backup.sh line $LINENO failed with $status: $BASH_COMMAND" >&2' ERR

[[ "${ANDROID_SERIAL:-}" == emulator-* ]] || { echo "ANDROID_SERIAL must name an emulator." >&2; exit 1; }
package=org.commonplace.android
apk="$COMMONPLACE_BUILD_DIR/gradle-build/app/outputs/apk/debug/app-debug.apk"
# The on-device test transport has a different name on older Android.
known_transports='com.android.localtransport/.LocalTransport
android/com.android.internal.backup.LocalTransport'
marker=commonplace-backup-marker
# Waits, in tries two seconds apart.
root_tries=30
ready_tries=60
backup_tries=10

adb install -r "$apk"
sdk="$(adb shell getprop ro.build.version.sdk | tr -d '\r')"
# adbd restarts to become root, and "wait-for-device" can return before it has
# gone down. Wait until a command really runs as root.
adb root || true
uid=
for ((try = 0; try < root_tries; try++)); do
    uid="$(adb shell id -u 2>/dev/null | tr -d '\r' || true)"
    [[ "$uid" == 0 ]] && break
    sleep 2
done
[[ "$uid" == 0 ]] || { echo "adb did not become root." >&2; exit 1; }

device() {
    adb shell "$@" 2>&1 | tr -d '\r'
}

backup_log() {
    echo "device_provisioned=$(device settings get global device_provisioned)" >&2
    device bmgr enabled >&2
    device bmgr list transports >&2
    adb logcat -d 2>/dev/null | grep -E "BackupManagerService|Backup requested" | tail -40 >&2 || true
}

# The backup service takes a while to act on these after a boot. bmgr claims to
# select any name it is given, so only a listed, starred transport counts.
select_transport() {
    local enabled transports
    for ((try = 0; try < ready_tries; try++)); do
        device bmgr enable true >/dev/null || true
        transports="$(device bmgr list transports || true)"
        transport="$(sed 's/^[ *]*//' <<<"$transports" | grep -m1 -xF "$known_transports" || true)"
        if [[ -n "$transport" ]]; then
            device bmgr transport "$transport" >/dev/null || true
            enabled="$(device bmgr enabled || true)"
            transports="$(device bmgr list transports || true)"
            if grep -q "currently enabled" <<<"$enabled" && grep -qF "* $transport" <<<"$transports"; then
                echo "Backup transport: $transport"
                return 0
            fi
        fi
        sleep 2
    done
    echo "Backup did not become ready with a known local transport." >&2
    backup_log
    exit 1
}

# Leaves Android's answer in $result. Tries again only while Android says it
# could not run the backup at all, which proves nothing either way.
backup_now() {
    for ((try = 0; try < backup_tries; try++)); do
        result="$(device bmgr backupnow "$package")"
        echo "$result"
        grep -q "Unable to run backup" <<<"$result" || return 0
        sleep 2
    done
    echo "Android never ran the backup." >&2
    backup_log
    exit 1
}

select_transport

# One marker where backup would normally look, one where the notes live.
adb shell "run-as $package sh -c 'mkdir -p files no_backup/Library && echo $marker > files/marker.md && echo $marker > no_backup/Library/marker.md'"

# Names the files the local backup transport has stored that hold the marker. A
# folder that was never created holds nothing and is skipped. Any other trouble
# looking or reading fails the check.
stored_markers() {
    adb shell "
        count=0
        for dir in /data/data/com.android.localtransport /cache/backup; do
            [ -e \$dir ] || continue
            files=\$(find \$dir -type f) || exit 1
            for file in \$files; do
                count=\$((count + 1))
                grep -a -q -F $marker \$file
                case \$? in
                    0) echo \$file ;;
                    1) ;;
                    *) exit 1 ;;
                esac
            done
        done
        echo Scanned \$count stored files. >&2
    " | tr -d '\r'
}

echo "--- Cloud backup, API $sdk"
backup_now
grep -q "Backup is not allowed" <<<"$result" || { echo "Android did not refuse the backup." >&2; backup_log; exit 1; }
found="$(stored_markers)"
[[ -z "$found" ]] || { echo "App files were backed up: $found" >&2; exit 1; }
echo "No marker in what the transport stored (cloud backup)."

# From API 31 a phone-to-phone transfer ignores allowBackup, so the extraction
# rules have to exclude everything on their own.
if ((sdk >= 31)); then
    echo "--- Device-to-device transfer, API $sdk"
    adb shell "settings put secure backup_local_transport_parameters 'is_device_transfer=true'"
    select_transport
    backup_now
    grep -q "Backup finished with result: Success" <<<"$result" || { echo "The transfer did not finish." >&2; backup_log; exit 1; }
    found="$(stored_markers)"
    [[ -z "$found" ]] || { echo "App files were transferred: $found" >&2; exit 1; }
    echo "No marker in what the transport stored (device transfer)."
    adb shell settings delete secure backup_local_transport_parameters
fi

adb shell pm clear "$package"
echo "No app files left the device through backup."
