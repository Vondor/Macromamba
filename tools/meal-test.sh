#!/bin/sh
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Puts a food into a meal on the one connected emulator, kills the app, starts
# it again and looks whether the meal is still there. The app has to be
# installed (tools/smoke-test.sh) and Android set to English. Only on an
# emulator, because it begins with deleting the app's data.
# Usage: tools/meal-test.sh [screenshot.png]
set -eu
cd "$(dirname "$0")/.."
shot=${1:-build/meal-test.png}
app=io.github.vondor.macromamba
if [ -n "${ANDROID_HOME:-}" ]; then
    PATH=$PATH:$ANDROID_HOME/platform-tools
fi
command -v adb >/dev/null || { echo "no adb: set ANDROID_HOME to the Android SDK" >&2; exit 1; }

# Older Android versions have the first name, newer ones the second.
case "$(adb shell getprop ro.kernel.qemu)$(adb shell getprop ro.boot.qemu)" in
    *1*) ;;
    *) echo "FAILED: not an emulator; this would delete the data of the app" >&2; exit 1 ;;
esac

mkdir -p "$(dirname "$shot")"
screen=$(mktemp)
trap 'rm -f "$screen"' EXIT
fail() {
    echo "FAILED: $1" >&2
    adb exec-out screencap -p >"$shot" || true
    grep -o 'content-desc="[^"]\+"' "$screen" >&2 || true
    adb logcat -d -t 200 >&2 || true
    exit 1
}
# Waits for a part of the app whose spoken name begins with $1. A line break
# in it is "&#10;" in the file. The part's line stays in $found.
wait_for() {
    for _ in $(seq 1 30); do
        if adb shell uiautomator dump /sdcard/window.xml >/dev/null 2>&1 &&
            adb shell cat /sdcard/window.xml | tr '>' '\n' |
            grep "package=\"$app\"" >"$screen" &&
            found=$(grep -F "content-desc=\"$1" "$screen" | head -n 1) &&
            [ -n "$found" ]; then
            return
        fi
        sleep 2
    done
    fail "not on the screen: $1"
}
tap() {
    wait_for "$1"
    # bounds="[left,top][right,bottom]"
    place=$(echo "$found" |
        sed -n 's/.*bounds="\[\([0-9]*\),\([0-9]*\)\]\[\([0-9]*\),\([0-9]*\)\]".*/\1 \2 \3 \4/p')
    [ -n "$place" ] || fail "no place on the screen: $1"
    # shellcheck disable=SC2086 # four numbers
    set -- $place
    adb shell input tap $((($1 + $3) / 2)) $((($2 + $4) / 2))
}
start() {
    adb shell am start -W -n "$app/.MainActivity"
}

adb shell pm clear "$app"
start
# test/screens/cook_test.dart checks these texts and numbers, "the texts that
# tools/meal-test.sh waits for".
tap 'Onion"'
wait_for 'Type in the grams"'
adb shell input text 160
tap 'Put it in the pot"'
wait_for 'Onion&#10;160 g&#10;54 kcal"'
echo "a meal is open"

adb shell am force-stop "$app"
start
tap 'Go on with your meal&#10;1 food, 54 kcal so far"'
wait_for 'Onion&#10;160 g&#10;54 kcal"'
wait_for 'One portion (the whole pot) has 54 kcal"'
adb exec-out screencap -p >"$shot"
adb shell am force-stop "$app"
echo "killed, and the meal is still there"
