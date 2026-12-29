#!/bin/sh
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Installs an APK on the one connected device or emulator, starts the app,
# waits until Flutter has drawn its first screen, closes it and looks for a
# crash. Saves a picture of the screen.
# Usage: [APP_ID=id] tools/smoke-test.sh [APK] [screenshot.png]
set -eu
cd "$(dirname "$0")/.."
apk=${1:-build/app/outputs/flutter-apk/app-release.apk}
shot=${2:-build/smoke-test.png}
app=${APP_ID:-io.github.vondor.macromamba}
if [ -n "${ANDROID_HOME:-}" ]; then
    PATH=$PATH:$ANDROID_HOME/platform-tools
fi
command -v adb >/dev/null || { echo "no adb: set ANDROID_HOME to the Android SDK" >&2; exit 1; }

resumed() {
    # "mResumedActivity" up to Android 9, "topResumedActivity" later.
    adb shell dumpsys activity activities |
        grep -E '(mResumedActivity|topResumedActivity)' | grep -q "$app/"
}
fail() {
    echo "FAILED: $1" >&2
    adb logcat -d -t 200 >&2 || true
    exit 1
}

sh tools/install-apk.sh "$apk"
adb logcat -c
adb shell input keyevent KEYCODE_WAKEUP
adb shell wm dismiss-keyguard || true
adb shell am start -W -n "$app/io.github.vondor.macromamba.MainActivity"

# This title (cookTitle in lib/l10n/app_en.arb) reaches Android's accessibility
# tree only once Dart runs, the store is open and Flutter has built the first
# page. The page about a problem with the store has another one. The device has
# to be set to English.
drawn=no
for _ in $(seq 1 30); do
    if adb shell uiautomator dump /sdcard/window.xml >/dev/null 2>&1 &&
        adb shell cat /sdcard/window.xml | tr '>' '\n' |
        grep "package=\"$app\"" | grep -q 'content-desc="What are you cooking?"'; then
        drawn=yes
        break
    fi
    sleep 2
done
[ "$drawn" = yes ] || fail "the first screen did not appear"
resumed || fail "the app is not in front"
mkdir -p "$(dirname "$shot")"
adb exec-out screencap -p >"$shot"
echo "started"

adb shell input keyevent KEYCODE_BACK
closed=no
for _ in $(seq 1 15); do
    if ! resumed; then
        closed=yes
        break
    fi
    sleep 1
done
[ "$closed" = yes ] || fail "the app did not close"
adb shell am force-stop "$app"
# Read into a file first, so that a log that can't be read fails too. A release
# build prints a Flutter error (a grey box on screen) as "I flutter" with its
# stack trace, "#0" first.
log=$(mktemp)
trap 'rm -f "$log"' EXIT
# Android 7 knows no comma list here.
adb logcat -d -b main -b system -b crash >"$log" || fail "the log can't be read"
[ -s "$log" ] || fail "the log is empty"
if grep -E "Process: $app|>>> $app <<<|ANR in $app|(E flutter *|E/flutter.*):|flutter *(\([ 0-9]+\))?: (#0 |Another exception was thrown)" "$log"; then
    fail "a crash or an error in the log"
fi
echo "closed, no crash"
