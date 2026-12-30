#!/bin/sh
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Ends and starts the app's activity on the one connected emulator again and
# again, in the same process, while the first start creates the store and later
# ones open it. Each time the first page has to come up in the end. The app has
# to be installed (tools/smoke-test.sh) and Android set to English. Only on an
# emulator, because it deletes the app's data. The moment of a restart is
# chance here; tools/store-check.sh has one in the middle of a write for sure.
# Usage: [APP_ID=id] tools/restart-test.sh [screenshot.png]
set -eu
cd "$(dirname "$0")/.."
shot=${1:-build/restart-test.png}
# shellcheck source=tools/app-on-device.sh
. tools/app-on-device.sh
only_on_an_emulator

# cookTitle in lib/l10n/app_en.arb; the page about a problem has another one.
first_page='What are you cooking?"'

clear_log() { adb logcat -b main -b system -b crash -b events -c; }
# Reads Android's own list of what happened to the activity in this round:
# $made is how often it was begun, $anew how often of them by a changed setting,
# and $up is yes if the last one is there. The names begin with "am" up to
# Android 10 and with "wm" later.
activities() {
    adb logcat -d -b events >"$events" || fail "the events can't be read"
    made=$(grep -E '[aw]m_(create|relaunch|relaunch_resume)_activity' "$events" | grep -cF "$app/" || true)
    anew=$(grep -E '[aw]m_(relaunch|relaunch_resume)_activity' "$events" | grep -cF "$app/" || true)
    up=$(awk -v app="$app/" '
        /[aw]m_(create|relaunch|relaunch_resume)_activity/ && index($0, app) { up = "no" }
        /[aw]m_on_resume_called/ && /macromamba\.MainActivity/ { up = "yes" }
        END { print up }' "$events")
}

mkdir -p "$(dirname "$shot")"
# Android's font weight, from Android 12 on, is a setting that makes every
# activity anew. Older ones ignore it.
version=$(adb shell getprop ro.build.version.sdk | tr -d '\r')
weight=0
by_setting=0
events=$(mktemp)
trap 'rm -f "$screen" "$events"; adb shell settings delete secure font_weight_adjustment >/dev/null 2>&1 || true' EXIT
for pause in 0 0.1 0.2 0.3 0.5 0.8; do
    # A log that is in use is sometimes not cleared at once.
    clear_log || { sleep 2; clear_log; } || fail "the log can't be cleared"
    adb shell pm clear "$app" || fail "the app's data can't be deleted"
    start || fail "the app does not start"
    before=$(process_of "$app")
    [ -n "$before" ] || fail "the app has no process"
    sleep "$pause"
    start_anew || fail "the app does not start anew"
    sleep "$pause"
    start_anew || fail "the app does not start anew a second time"
    sleep "$pause"
    weight=$((300 - weight))
    adb shell settings put secure font_weight_adjustment "$weight" ||
        fail "the font weight can't be set"
    # Not before the last activity is there: the page could be that of an
    # earlier one. The setting works a little later, and not on an activity
    # that is only beginning, so its turn may be missing in a round.
    for _ in $(seq 1 15); do
        activities
        if [ "$up" = yes ] && { [ "$version" -lt 31 ] || [ "$anew" -gt 0 ]; }; then break; fi
        sleep 1
    done
    [ "$made" -ge 3 ] || fail "the activity was begun $made times instead of 3, so this tested nothing"
    [ "$up" = yes ] || fail "the last activity did not come up"
    by_setting=$((by_setting + anew))
    wait_for "$first_page"
    [ "$(process_of "$app")" = "$before" ] || fail "another process, so this tested nothing"
    adb logcat -d -b main -b crash >"$events" || fail "the log can't be read"
    [ -s "$events" ] || fail "the log is empty"
    if grep -E '(E flutter *|E/flutter.*):' "$events"; then fail "an error of Flutter in the log"; fi
    echo "started anew after $pause s, $made activities in one process"
done
[ "$version" -lt 31 ] || [ "$by_setting" -gt 0 ] ||
    fail "no activity was made anew by the font weight, so that was not tested"
adb exec-out screencap -p >"$shot"
adb shell am force-stop "$app"
echo "the first page came up each time"
