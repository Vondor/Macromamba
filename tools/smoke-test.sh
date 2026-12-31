#!/bin/sh
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Installs an APK on the one connected device or emulator, starts the app,
# waits until Flutter has drawn its first screen, closes it and looks for a
# crash. Saves a picture of the screen, and if it fails also the window as text.
# Usage: [APP_ID=id] tools/smoke-test.sh [APK] [screenshot.png]
set -eu
cd "$(dirname "$0")/.."
apk=${1:-build/app/outputs/flutter-apk/app-release.apk}
shot=${2:-build/smoke-test.png}
app=${APP_ID:-de.serpentsoftware.macromamba}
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
    # What was on the screen, for somebody who can't repeat it: a picture, the
    # last window as text, and of the log only what is about this app.
    mkdir -p "$(dirname "$shot")"
    adb exec-out screencap -p >"$shot" || true
    adb shell cat /sdcard/window.xml >"${shot%.png}.xml" 2>/dev/null || true
    echo "on the screen:" >&2
    grep -oE '(package|text|content-desc)="[^"]+"' "${shot%.png}.xml" | sort | uniq -c >&2 || true
    echo "in front:" >&2
    adb shell dumpsys activity activities | grep -E '(mResumedActivity|topResumedActivity)' >&2 || true
    echo "the log about the app:" >&2
    # "events" tells whether Android made the activity anew. "D" and "I" of
    # AndroidRuntime are only our own calls of uiautomator; they once filled
    # all lines, and the start of the app was cut off. The app says "The store
    # did not open" with the kind of problem.
    about=$(mktemp)
    adb logcat -d -b main -b system -b crash -b events |
        grep -E "$app|[Ff]lutter|AndroidRuntime|DEBUG *(\\(|:)|ANR in|lowmemorykiller|lmkd" |
        grep -vE '[DI][ /]AndroidRuntime' >"$about" || true
    # The start tells how it began, the end what it came to.
    if [ "$(wc -l <"$about")" -le 400 ]; then
        cat "$about" >&2
    else
        head -n 200 "$about" >&2
        echo "[...]" >&2
        tail -n 200 "$about" >&2
    fi
    rm -f "$about"
    exit 1
}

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
adb shell am start -W -n "$app/io.github.vondor.macromamba.MainActivity"

# This title (cookTitle in lib/l10n/app_en.arb) reaches Android's accessibility
# tree only once Dart runs, the store is open and Flutter has built the first
# page. The page about a problem with the store has another one. The device has
# to be set to English.
adb shell rm -f /sdcard/window.xml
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
