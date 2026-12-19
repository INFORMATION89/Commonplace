#!/usr/bin/env bash
# Asks Android to back the app up and checks that none of its files were taken.
# Two throwaway builds show what that result is worth: one that holds nothing
# back must be caught, and one with only our extraction rules must not be.
# Changes backup settings and uses root, so run it on a disposable emulator only.
set -Eeuo pipefail
trap 'status=$?; echo "check-backup.sh line $LINENO failed with $status: $BASH_COMMAND" >&2' ERR

[[ "${ANDROID_SERIAL:-}" == emulator-* ]] || { echo "ANDROID_SERIAL must name an emulator." >&2; exit 1; }
android="$(cd "$(dirname "$0")/.." && pwd)"
apks="$COMMONPLACE_BUILD_DIR/gradle-build/app/outputs/apk"
app=org.commonplace.android
activity=$app.MainActivity
# The on-device test transport has a different name on older Android.
known_transports='com.android.localtransport/.LocalTransport
android/com.android.internal.backup.LocalTransport'
# Where the local transport keeps what it takes: its own app folder on newer
# Android, and a cache folder on older Android (API 26 uses /data/cache/backup,
# found by searching the device for a stored marker).
transport_dirs='/data/data/com.android.localtransport /cache/backup /data/cache/backup'
# Waits, in tries two seconds apart.
root_tries=30
ready_tries=60
backup_tries=10
settle_seconds=3

pwsh "$android/build.ps1" -BackupProbes
adb install -r "$apks/debug/app-debug.apk"
adb install -r "$apks/backupRules/app-backupRules.apk"
adb install -r "$apks/backupOpen/app-backupOpen.apk"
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
        result="$(device bmgr backupnow "$1")"
        echo "$result"
        grep -q "Unable to run backup" <<<"$result" || return 0
        sleep 2
    done
    echo "Android never ran the backup." >&2
    backup_log
    exit 1
}

# Names the files the local backup transport has stored that hold the marker. A
# folder that was never created holds nothing and is skipped. Any other trouble
# looking or reading fails the check.
stored_markers() {
    adb shell "
        count=0
        for dir in $transport_dirs; do
            [ -e \$dir ] || continue
            files=\$(find \$dir -type f) || exit 1
            for file in \$files; do
                count=\$((count + 1))
                grep -a -q -F $1 \$file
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

# Backs one package up and leaves in $found whether any of its files were taken.
# Android skips an app that was never opened, so it is opened first.
try_backup() {
    local package=$1 marker="commonplace-marker-$1-$2"
    device am start -W -n "$package/$activity" >/dev/null
    sleep "$settle_seconds"
    # One marker where backup would normally look, one where the notes live.
    adb shell "run-as $package sh -c 'mkdir -p files no_backup/Library && echo $marker > files/marker.md && echo $marker > no_backup/Library/marker.md'"
    echo "--- $package, $2, API $sdk"
    backup_now "$package"
    found="$(stored_markers "$marker")"
    if [[ -n "$found" ]]; then echo "Files taken: yes"; else echo "Files taken: no"; fi
}

must_not_be_taken() {
    [[ -z "$found" ]] || { echo "App files were taken: $found" >&2; exit 1; }
}

select_transport

try_backup "$app" cloud
must_not_be_taken
grep -qF "Package $app with result: Backup is not allowed" <<<"$result" ||
    { echo "Android did not refuse the backup." >&2; backup_log; exit 1; }
try_backup "$app.backupopen" cloud
[[ -n "$found" ]] || {
    echo "The check did not see a file that nothing holds back." >&2
    # Only names and sizes, to tell "nothing was stored" from "stored elsewhere".
    adb shell "ls -laR $transport_dirs 2>&1 | head -60" | tr -d '\r' >&2 || true
    # Where the transport says it stores data, and any file outside the app's own
    # folders that holds the marker (paths only), in case it keeps them elsewhere.
    adb shell "dumpsys backup 2>&1 | grep -iE 'transport|dir|destination' | head -20" | tr -d '\r' >&2 || true
    adb shell "grep -rlaF commonplace-marker-$app.backupopen /data /cache 2>/dev/null | head -20" | tr -d '\r' >&2 || true
    backup_log
    exit 1
}
try_backup "$app.backuprules" cloud
must_not_be_taken
echo "Cloud backup: the check can see a taken file, and our rules alone hold the files back."

# From API 31 a phone-to-phone transfer ignores allowBackup, so the extraction
# rules have to exclude everything on their own.
if ((sdk >= 31)); then
    adb shell "settings put secure backup_local_transport_parameters 'is_device_transfer=true'"
    select_transport
    try_backup "$app" transfer
    must_not_be_taken
    try_backup "$app.backuprules" transfer
    must_not_be_taken
    try_backup "$app.backupopen" transfer
    if [[ -n "$found" ]]; then
        echo "Device transfer: the simulation takes files that nothing holds back, and ours were not taken."
    else
        # Not a failure of the app, but it must not be counted as coverage.
        echo "::warning::Device transfer NOT PROVEN on API $sdk: the simulation took nothing even without rules."
    fi
    adb shell settings delete secure backup_local_transport_parameters
fi

for package in "$app" "$app.backupopen" "$app.backuprules"; do
    adb shell pm clear "$package"
done
echo "No app files left the device through backup."
