#!/bin/sh
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Installs the APK of tools/build-store-check.sh on the one connected emulator,
# starts it, waits for its result in the log and removes it again. It takes the
# place of the app and its data, so it does not run where the app is installed
# on a real phone.
# Usage: tools/store-check.sh [APK]
set -eu
cd "$(dirname "$0")/.."
apk=${1:-build/store-check.apk}
app=de.serpentsoftware.macromamba
[ -f "$apk" ] || { echo "no APK at $apk: run tools/build-store-check.sh first" >&2; exit 1; }
if [ -n "${ANDROID_HOME:-}" ]; then
    PATH=$PATH:$ANDROID_HOME/platform-tools
fi
command -v adb >/dev/null || { echo "no adb: set ANDROID_HOME to the Android SDK" >&2; exit 1; }

log=$(mktemp)
installed=no
cleanup() {
    rm -f "$log"
    if [ "$installed" = yes ]; then adb uninstall "$app" >/dev/null 2>&1 || true; fi
}
trap cleanup EXIT
fail() {
    echo "FAILED: $1" >&2
    adb logcat -d -t 200 >&2 || true
    exit 1
}

packages=$(adb shell pm list packages "$app" | tr -d '\r')
if printf '%s\n' "$packages" | grep -qx "package:$app"; then
    # Old Androids know the first name only, new ones the second.
    emulator=$(adb shell getprop ro.kernel.qemu)$(adb shell getprop ro.boot.qemu)
    case $emulator in
        *1*) ;;
        *) echo "the app is on this phone, and its data would be lost: use an emulator" >&2; exit 1 ;;
    esac
    adb uninstall "$app"
fi
installed=yes
sh tools/install-apk.sh "$apk"
# Android 7 sometimes answers "failed to clear the 'system' log".
tries=0
until adb logcat -c; do
    tries=$((tries + 1))
    [ "$tries" -lt 5 ] || fail "the log can't be cleared"
    sleep 2
done
adb shell input keyevent KEYCODE_WAKEUP
adb shell wm dismiss-keyguard || true
adb shell am start -n "$app/io.github.vondor.macromamba.MainActivity"

# Flutter prints as "I flutter : ..." or, in the short form, "I/flutter (123): ...".
line='flutter *(\([ 0-9]+\))?: STORE CHECK (OK|FAILED)'
# At first it stops in the middle of a write. The activity is then ended and
# started anew in the same process, which must not find the store locked.
left='flutter *(\([ 0-9]+\))?: STORE CHECK, in the middle of a write'
is_anew=no
end=$(($(date +%s) + 120))
while :; do
    # Read into a file first, so that a log that can't be read fails too.
    # Android 7 knows no comma list here.
    adb logcat -d -b main -b crash >"$log" || fail "the log can't be read"
    if grep -E "$line" "$log"; then break; fi
    if grep -E "Process: $app|>>> $app <<<" "$log"; then fail "the app crashed"; fi
    if [ "$is_anew" = no ] && grep -E "$left" "$log"; then
        adb shell am start --activity-clear-task -n "$app/io.github.vondor.macromamba.MainActivity"
        is_anew=yes
    fi
    [ "$(date +%s)" -lt "$end" ] || fail "no result after 120 seconds"
    sleep 2
done
# Rounds that were too slow are told, also when a later one was in time.
grep -E 'STORE CHECK, round' "$log" || true
[ "$is_anew" = yes ] || fail "it did not stop in the middle of a write"
if grep -E "$line" "$log" | grep -q 'STORE CHECK FAILED'; then
    fail "the foods or the store do not work on this Android"
fi
