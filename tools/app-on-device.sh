# shellcheck shell=sh
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# What the scripts share that use the app on an emulator by its spoken names.
# To be read with `.` by them, not to be run. APP_ID is the app's id, for the
# test version io.github.vondor.macromamba.test. The caller sets $shot, where
# the picture of a failure goes.
app=${APP_ID:-de.serpentsoftware.macromamba}
if [ -n "${ANDROID_HOME:-}" ]; then
    PATH=$PATH:$ANDROID_HOME/platform-tools
fi
command -v adb >/dev/null || { echo "no adb: set ANDROID_HOME to the Android SDK" >&2; exit 1; }

screen=$(mktemp)
trap 'rm -f "$screen"' EXIT

only_on_an_emulator() {
    # Older Android versions have the first name, newer ones the second.
    case "$(adb shell getprop ro.kernel.qemu)$(adb shell getprop ro.boot.qemu)" in
        *1*) ;;
        *) echo "FAILED: not an emulator; this would delete the data of the app" >&2; exit 1 ;;
    esac
}
process_of() { adb shell pidof "$1" 2>/dev/null | tr -d '\r' || true; }
system=$(process_of system_server)
# Asks Java for all threads of the app and prints those that matter: a hang is
# only understood from what they wait for. Works on emulators, which have a root.
threads() {
    pid=$(process_of "$app")
    [ -n "$pid" ] || { echo "the app has no process"; return; }
    adb shell su 0 kill -3 "$pid" || return
    sleep 3
    adb shell "su 0 sh -c 'cat \$(ls -t /data/anr/* | head -n 1)'" | tr -d '\r' |
        awk -v RS= -v ORS='\n\n' -v pid="$pid" '
            /----- pid / { ours = $0 ~ ("----- pid " pid " ") }
            ours && /(^|\n)"(main|Sqflite|[0-9]+\.)|sqlite|macromamba/' | head -n 300
}
fail() {
    now=$(process_of system_server)
    if [ "$now" = "$system" ]; then
        echo "FAILED: $1" >&2
    else
        echo "FAILED: the emulator's own system died (system_server was $system, is ${now:-gone}), so this says nothing about the app. Seen as: $1" >&2
    fi
    # shellcheck disable=SC2154 # set by the caller
    adb exec-out screencap -p >"$shot" || true
    grep -o 'content-desc="[^"]\+"' "$screen" >&2 || true
    echo "the app's threads:" >&2
    threads >&2 || true
    # What the app itself says, such as "The store did not open", and when its
    # activities came and went. The other lines are mostly uiautomator's.
    echo "the app's log:" >&2
    pid=$(process_of "$app")
    if [ -n "$pid" ]; then
        adb logcat -d -b main -b crash --pid="$pid" | tail -n 200 >&2 || true
    fi
    adb logcat -d -b main -b crash | grep -E '[IE][ /]flutter|[EF][ /]AndroidRuntime' | tail -n 50 >&2 || true
    echo "the app's activities:" >&2
    adb logcat -d -b events | grep -F MainActivity | tail -n 50 >&2 || true
    echo "the end of the whole log:" >&2
    adb logcat -d -t 100 >&2 || true
    exit 1
}
# Waits for a part of the app whose spoken name begins with $1. A line break
# in it is "&#10;" in the file. The part's line stays in $found, the page in the
# file $screen.
wait_for() {
    for _ in $(seq 1 30); do
        # uiautomator doesn't say when it fails, and leaves the last page there.
        adb shell rm -f /sdcard/window.xml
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
# Scrolls to the end of a page, as a person does when the open keyboard covers
# its button. It starts above the keyboard and does nothing on a page that fits.
scroll_down() {
    # The changed size, if there is one, stands last.
    size=$(adb shell wm size | tr -d '\r' | sed -n 's/.*: *\([0-9]*\)x\([0-9]*\)$/\1 \2/p' | tail -n 1)
    [ -n "$size" ] || fail "no screen size"
    # shellcheck disable=SC2086 # two numbers
    set -- $size
    adb shell input swipe $(($1 / 2)) $(($2 * 45 / 100)) $(($1 / 2)) $(($2 * 10 / 100)) 300
    sleep 1
}
start() {
    # The Kotlin class keeps its name in every build, whatever the app's id is.
    adb shell am start -W -n "$app/io.github.vondor.macromamba.MainActivity"
}
# Ends the activity, and with it all Dart code, and starts a new one in the same
# process. Android does the same when it makes an activity anew.
start_anew() {
    adb shell am start --activity-clear-task -n "$app/io.github.vondor.macromamba.MainActivity"
}
