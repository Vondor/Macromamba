#!/bin/sh
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Saves a recipe on the one connected emulator and sends it as far as Android's
# own window with the apps, which no test on a computer has. Then it looks
# whether the file is there and only who is allowed to can read it, closes the
# window, and starts the app anew, which has to delete the file once it is old.
# The app has to be installed (tools/smoke-test.sh) and Android set to English.
# Only on an emulator, because it begins with deleting the app's data.
# Usage: [APP_ID=id] tools/send-test.sh [screenshot.png]
set -eu
cd "$(dirname "$0")/.."
shot=${1:-build/send-test.png}
# shellcheck source=tools/app-on-device.sh
. tools/app-on-device.sh
only_on_an_emulator

folder=/data/data/$app/cache/sent
# The files for others, each in a folder of its own.
sent() { adb shell "su 0 sh -c 'find $folder -type f 2>/dev/null'" | tr -d '\r' || true; }
# What is in front, by Android's own word. The lines are named otherwise in
# each version.
in_front() {
    adb shell dumpsys activity activities | tr -d '\r' |
        grep -E '(mResumedActivity|topResumedActivity|ResumedActivity)[:=]' || true
}

mkdir -p "$(dirname "$shot")"
adb shell pm clear "$app"
start
# test/screens/send_test.dart checks these texts, "the texts that
# tools/send-test.sh waits for".
tap 'Onion"'
wait_for 'How much?"'
tap 'Grams"'
wait_for 'In grams: less"'
adb shell input text 160
scroll_down
tap 'Put it in the pot"'
wait_for 'One portion (the whole pot) has 54 kcal"'
tap 'Save"'
wait_for 'Save recipe"'
adb shell input text Soup
scroll_down
tap 'Save"'
tap 'More for this recipe"'
tap 'Send to someone"'
wait_for 'Not in the file"'
[ -z "$(sent)" ] || fail "a file is there before anybody has picked an app"
tap 'Pick a messenger"'
is_open=no
for _ in $(seq 1 30); do
    if in_front | grep -Eq 'ChooserActivity|ResolverActivity'; then
        is_open=yes
        break
    fi
    sleep 1
done
adb exec-out screencap -p >"$shot"
[ "$is_open" = yes ] || fail "the window with the apps is not there: $(in_front)"
file=$(sent)
[ "$(basename "$file")" = Macromamba-Soup.json ] || fail "another file was made: $file"
adb shell "su 0 cat $file" | grep -qF '"name":"Soup"' || fail "the recipe is not in the file"
echo "the window with the apps is open"

# The shell stands for an app that nobody gave the file to. Every other answer
# is a failure, also one that says that this could not be tried.
place=content://$app.files/sent/$(basename "$(dirname "$file")")/Macromamba-Soup.json
answer=$(adb shell content read --uri "$place" 2>&1 || true)
case $answer in
    *"Permission Denial"* | *"not exported"*) echo "nobody else can read the file" ;;
    *) fail "reading the file without a permission was not refused: $answer" ;;
esac
# Android lets root read whatever is lent, in the way that the picked app reads
# it. So the address leads to the file, and it is whole.
answer=$(adb shell "su 0 content read --uri $place" 2>&1 || true)
case $answer in
    *'"name":"Soup"'*) echo "whoever is allowed to can read the file" ;;
    *) fail "the file can't be read through its address: $answer" ;;
esac

# A slow Android 7 may miss a key while its window is still moving, so the key
# comes again, but only as long as that window is in front.
for _ in $(seq 1 10); do
    in_front | grep -Eq 'ChooserActivity|ResolverActivity' || break
    adb shell input keyevent 4
    sleep 2
done
echo "in front after going back: $(in_front | head -1)"
wait_for 'Pick a messenger"'
[ "$(sent)" = "$file" ] || fail "the file is gone while another app may still read it"
# Not at the next start: a messenger may still need it. After a day it goes.
adb shell am force-stop "$app"
start
wait_for 'What are you cooking?"'
[ "$(sent)" = "$file" ] || fail "the file is gone at the next start, while another app may still read it"
adb shell am force-stop "$app"
# As old as Android itself: the touch of Android 7 refuses a date.
adb shell "su 0 touch -r /system/build.prop $(dirname "$file")"
start
wait_for 'What are you cooking?"'
for _ in $(seq 1 10); do
    [ -n "$(sent)" ] || break
    sleep 1
done
[ -z "$(sent)" ] || fail "the old file is still there: $(sent)"
adb shell am force-stop "$app"
echo "back without sending, and the file is there at the next start and gone after a day"
