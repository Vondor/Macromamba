#!/bin/sh
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Puts a food into a meal on the one connected emulator, kills the app, starts
# it again and looks whether the meal is still there. The app has to be
# installed (tools/smoke-test.sh) and Android set to English. Only on an
# emulator, because it begins with deleting the app's data.
# Usage: [APP_ID=id] tools/meal-test.sh [screenshot.png]
set -eu
cd "$(dirname "$0")/.."
shot=${1:-build/meal-test.png}
# shellcheck source=tools/app-on-device.sh
. tools/app-on-device.sh
only_on_an_emulator

mkdir -p "$(dirname "$shot")"
adb shell pm clear "$app"
start
# test/screens/cook_test.dart checks these texts and numbers, "the texts that
# tools/meal-test.sh waits for".
tap 'Onion"'
# Since step M3.2 an onion can also come in pieces. tools/update-test.sh runs
# this with older versions too, which ask for the grams at once.
wait_for 'How much?"'
if grep -qF 'content-desc="Grams"' "$screen"; then
    tap 'Grams"'
    # With the keyboard open the button is below the fold on a low screen.
    wait_for 'In grams: less"'
else
    wait_for 'Type in the grams"'
fi
adb shell input text 160
scroll_down
tap 'Put it in the pot"'
wait_for 'One portion (the whole pot) has 54 kcal"'
# The ingredients stand below the chart and the portions.
scroll_down
wait_for 'Onion&#10;160 g&#10;54 kcal"'
echo "a meal is open"

adb shell am force-stop "$app"
start
wait_for 'Go on with your meal'
# The tab is there since step M5.2; between its two words stands a no-break
# space. The day is read from the real store.
if grep -qF 'content-desc="My' "$screen"; then
    tap 'My'
    wait_for 'Nothing logged yet"'
    # Back leads to the first tab.
    adb shell input keyevent 4
fi
tap 'Go on with your meal&#10;1 food, 54 kcal so far"'
wait_for 'One portion (the whole pot) has 54 kcal"'
scroll_down
wait_for 'Onion&#10;160 g&#10;54 kcal"'
adb exec-out screencap -p >"$shot"
adb shell am force-stop "$app"
echo "killed, and the meal is still there"
