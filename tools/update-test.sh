#!/bin/sh
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Installs an older test version on the one connected emulator, cooks a meal of
# two portions with a finished weight, installs a newer version over it and
# looks whether the page of the meal is still the same, word for word. Removes
# the test version afterwards. Android has to be set to English.
# Usage: tools/update-test.sh OLDER.apk NEWER.apk [screenshot.png]
set -eu
cd "$(dirname "$0")/.."
[ $# -ge 2 ] || { echo "usage: tools/update-test.sh OLDER.apk NEWER.apk [screenshot.png]" >&2; exit 1; }
older=$1
newer=$2
shot=${3:-build/update-test.png}
export APP_ID=io.github.vondor.macromamba.test
# shellcheck source=tools/app-on-device.sh
. tools/app-on-device.sh
only_on_an_emulator
mkdir -p "$(dirname "$shot")"

pages=$(mktemp -d)
trap 'rm -rf "$screen" "$pages"' EXIT

version_code() {
    code=$(adb shell dumpsys package "$app" |
        sed -n 's/.*versionCode=\([0-9]*\).*/\1/p' | head -n 1)
    [ -n "$code" ] || fail "no version code of $app"
}
# Starts the app, goes to the meal and writes every name and typed text of the
# page into the file $1.
read_meal() {
    adb shell am force-stop "$app"
    start
    # test/screens/cook_test.dart checks these texts and numbers, "the texts
    # that tools/update-test.sh waits for".
    tap 'Go on with your meal&#10;1 food, 54 kcal so far"'
    wait_for 'Onion&#10;160 g&#10;54 kcal"'
    wait_for 'Finished weight&#10;150 g, 36 kcal per 100 g"'
    wait_for 'One of 2 portions has 27 kcal"'
    grep -oE ' (text|content-desc)="[^"]+"' "$screen" >"$1" || fail "an empty page"
}

# On Android 7 the emulator once never answered an update that adb streams to it.
# Then what Android did is printed, and the file is copied there first, which is
# the older way. The data of the app is the same in both.
install_over() {
    timeout 120 adb install -r "$1" && return
    echo "::warning::adb gave no answer or refused the update; trying without streaming"
    adb logcat -d -t 400 | grep -iE 'package|install|dex2oat|Finsky|ANR|fatal' | tail -n 60 || true
    timeout 180 adb install -r --no-streaming "$1" || fail "the update could not be installed"
}

if adb shell pm list packages "$app" | tr -d '\r' | grep -qx "package:$app"; then
    adb uninstall "$app"
fi
sh tools/smoke-test.sh "$older" "$pages/start.png"
sh tools/meal-test.sh "$pages/meal.png"

start
tap 'Go on with your meal&#10;1 food, 54 kcal so far"'
tap 'Portions: more"'
wait_for 'One of 2 portions has 27 kcal"'
tap 'See all values"'
tap 'Weigh the finished meal"'
wait_for 'Type in the grams"'
adb shell input text 150
wait_for '100 g of it have 36 kcal"'
scroll_down
tap 'Done"'
wait_for 'Finished weight&#10;150 g, 36 kcal per 100 g"'
read_meal "$pages/before"
version_code
before=$code
adb shell am force-stop "$app"
echo "a weighed meal is in version code $before"

install_over "$newer"
version_code
[ "$code" -gt "$before" ] || fail "version code $code is not above $before"
read_meal "$pages/after"
adb exec-out screencap -p >"$shot"
diff "$pages/before" "$pages/after" >&2 || fail "the page of the meal is not the same"
adb uninstall "$app"
echo "updated from $before to $code, and the meal is the same"
