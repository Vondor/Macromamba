#!/bin/sh
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Hands the app a file with a recipe, as a messenger does, on the one connected
# emulator, which no test on a computer can. It looks
#   - whether Android finds the app for such a file, by its type or by its name,
#     and does not for a shared text
#   - whether the page comes, with the app closed, open, and ended by Android
#     behind another one
#   - that nothing is saved without a yes, and the recipe once with it
#   - that words in the start for Flutter itself change nothing
#   - that a path and an address at the app itself are refused, though there is a
#     good recipe behind both
# The app has to be installed (tools/smoke-test.sh) and Android set to English.
# Only on an emulator, because it begins with deleting the app's data.
# Usage: [APP_ID=id] tools/receive-test.sh [screenshot.png]
set -eu
cd "$(dirname "$0")/.."
shot=${1:-build/receive-test.png}
# shellcheck source=tools/app-on-device.sh
. tools/app-on-device.sh
only_on_an_emulator

# test/screens/receive_test.dart reads this line and checks the texts below, "the
# texts that tools/receive-test.sh waits for".
recipe='{"format":"macromamba-data","version":1,"saved_on":"2026-12-31","foods":[],"recipes":[{"id":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","name":"Borrowed soup","portions":1,"ingredients":[{"food_source":"basic","food_key":"X000003","food_name":"Borrowed onion","unit":"g","grams":100,"nutrients":{"ENERCC":321}}]}]}'
folder=/storage/emulated/0/Download
name=macromamba-receive-test.json
main=$app/io.github.vondor.macromamba.MainActivity
mkdir -p "$(dirname "$shot")"

# The shell may read what all apps share, and lends the app this one file with
# --grant-read-uri-permission. The app has no permission to read it otherwise.
# Android's list of files is the app at the other end.
file=$(mktemp)
trap 'rm -f "$screen" "$file"' EXIT
printf '%s' "$recipe" >"$file"
adb push "$file" "$folder/$name" >/dev/null
number=
for _ in $(seq 1 30); do
    # The older way and the newer one.
    adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d "file://$folder/$name" >/dev/null 2>&1 || true
    adb shell content call --uri content://media --method scan_file --arg "$folder/$name" >/dev/null 2>&1 || true
    number=$(adb shell "content query --uri content://media/external/file --projection _id:_data" |
        tr -d '\r' | sed -n "s/^Row: [0-9]* _id=\([0-9]*\), _data=.*\/$name\$/\1/p" | head -n 1)
    [ -z "$number" ] || break
    sleep 1
done
[ -n "$number" ] || fail "Android did not take the file into its list"
address=content://media/external/file/$number
echo "the file is at $address"

# What Android says to a start. Words such as "Error" don't make `am` fail.
begin() {
    answer=$(adb shell am start "$@" 2>&1 | tr -d '\r')
    case $answer in
        *Error* | *Exception* | *"unable to resolve"*) return 1 ;;
        *Starting*) return 0 ;;
        *) fail "unexpected answer to am start $*: $answer" ;;
    esac
}
# With -p Android itself looks for a page of the app that takes the file, as it
# does for the list that somebody picks from.
hand_over() { begin --grant-read-uri-permission -p "$app" "$@" || fail "not taken: $* ($answer)"; }
# The app, as somebody finds it who has just installed it or has closed it.
is_empty() {
    tap 'Recipes'
    wait_for 'No recipes yet"'
}

adb shell pm clear "$app"
hand_over -a android.intent.action.VIEW -d "$address" -t application/json
wait_for 'Someone sent you"'
wait_for 'Borrowed soup"'
wait_for '321 kcal per portion"'
wait_for 'Keep it"'
adb exec-out screencap -p >"$shot"
tap 'No thanks"'
is_empty
echo "opened as the very first thing, and nothing is saved without a yes"

# The app is open now. The address stands in the file's place for a type that
# says nothing, and in the shared one it is where a messenger puts it.
hand_over -a android.intent.action.VIEW -d "$address" -t application/octet-stream
wait_for 'Someone sent you"'
adb shell input keyevent 4
wait_for 'No recipes yet"'
hand_over -a android.intent.action.SEND -d "$address" -t application/json --eu android.intent.extra.STREAM "$address"
wait_for 'Someone sent you"'
echo "opened and shared while the app is open"

# Behind another app Android may end it. It comes back with the same page.
adb shell input keyevent 3
gone=no
for _ in $(seq 1 30); do
    sleep 1
    # Without a user, Android 7 looks for the app at user "all" and finds none.
    adb shell am kill --user 0 "$app"
    if [ -z "$(process_of "$app")" ]; then
        gone=yes
        break
    fi
done
[ "$gone" = yes ] || fail "Android did not end the app in the background"
begin -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -n "$main" || fail "no start: $answer"
wait_for 'Someone sent you"'
wait_for 'Borrowed soup"'
tap 'No thanks"'
is_empty
adb shell am force-stop "$app"
begin -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -n "$main" || fail "no start: $answer"
wait_for 'What are you cooking?"'
is_empty
echo "there again after Android has ended the app, and gone once it was closed"

# Plain text only with the name of such a file, which this address has not. A
# shared text never.
for wrong in "-a android.intent.action.SEND -t text/plain" \
    "-a android.intent.action.VIEW -t text/plain -d $address" \
    "-a android.intent.action.VIEW -t image/png -d $address" \
    "-a android.intent.action.VIEW -t application/json -d file://$folder/$name"; do
    # shellcheck disable=SC2086 # several words
    if begin -p "$app" $wrong; then
        fail "the app offers itself for $wrong"
    fi
done
# By its name whatever the type is, also with other dots in it. Nobody is at this
# address, so the page says that it can't be opened.
hand_over -a android.intent.action.VIEW -t text/plain -d content://nobody.example/a/My.soup.v2.json
wait_for 'We can'
grep -qF 'open this file"' "$screen" || fail "another page than the one for a file that can't be opened"
tap 'OK"'
is_empty
echo "offered for these files and no others"

# Another app can start this one without asking Android who takes the file. The
# file lies where the app keeps those that it sends, and is a good one.
own=/data/data/$app/cache/sent/test
adb push "$file" /data/local/tmp/$name >/dev/null
# By number: the chown of Android 7 does not know the name of an app.
owner=$(adb shell "su 0 stat -c %u:%g /data/data/$app" | tr -d '\r')
[ -n "$owner" ] || fail "nobody owns the app's data"
adb shell "su 0 sh -c 'mkdir -p $own && cp /data/local/tmp/$name $own/$name && chown -R $owner /data/data/$app/cache/sent && restorecon -R /data/data/$app/cache/sent'"
adb shell "su 0 cat $own/$name" | grep -qF 'Borrowed soup' || fail "the file is not in the app's folder"
for wrong in "content://$app.files/sent/test/$name" "content://0@$app.files/sent/test/$name" "file://$own/$name"; do
    begin -a android.intent.action.VIEW -t application/json -d "$wrong" -n "$main" || fail "no start: $answer"
    wait_for 'We can'
    grep -qF 'open this file"' "$screen" || fail "another page than the one for a file that can't be opened: $wrong"
    if grep -qF 'Borrowed' "$screen"; then
        fail "the app has read its own file: $wrong"
    fi
    tap 'OK"'
    is_empty
done
echo "no path, and no address at the app itself"

# Words that Flutter takes as orders, from an app that means no good.
for order in "background_mode nonsense" "cached_engine_id nobody" \
    "cached_engine_group_id nobody" "dart_entrypoint nothing"; do
    adb shell am force-stop "$app"
    # shellcheck disable=SC2086 # a name and its value
    begin -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -n "$main" --es $order ||
        fail "no start: $answer"
    wait_for 'What are you cooking?"'
done
is_empty
echo "no orders from other apps"

hand_over -a android.intent.action.VIEW -d "$address" -t application/json
tap 'Keep it"'
wait_for 'One portion has 321 kcal"'
hand_over -a android.intent.action.VIEW -d "$address" -t application/json
wait_for 'You have the same one already.'
if grep -qF 'content-desc="Keep it"' "$screen"; then
    fail "the same recipe can be kept twice"
fi
adb shell am force-stop "$app"
start
tap 'Recipes'
wait_for 'Borrowed soup'
[ "$(grep -c 'content-desc="Borrowed soup' "$screen")" = 1 ] || fail "the recipe is there more than once"
adb shell am force-stop "$app"
adb shell rm -f "$folder/$name" /data/local/tmp/$name
echo "kept once"
