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

process() { adb shell pidof "$app" | tr -d '\r'; }
# cookTitle in lib/l10n/app_en.arb; the page about a problem has another one.
first_page='What are you cooking?"'

mkdir -p "$(dirname "$shot")"
adb logcat -c
# Android's font weight, from Android 12 on, is a setting that makes every
# activity anew. Older ones ignore it.
weight=0
trap 'rm -f "$screen"; adb shell settings delete secure font_weight_adjustment >/dev/null 2>&1 || true' EXIT
for pause in 0 0.1 0.2 0.3 0.5 0.8; do
    adb shell pm clear "$app"
    start
    before=$(process)
    [ -n "$before" ] || fail "the app has no process"
    sleep "$pause"
    start_anew
    sleep "$pause"
    start_anew
    sleep "$pause"
    weight=$((300 - weight))
    adb shell settings put secure font_weight_adjustment "$weight"
    wait_for "$first_page"
    [ "$(process)" = "$before" ] || fail "another process, so this tested nothing"
    echo "started anew after $pause s"
done
adb exec-out screencap -p >"$shot"
adb shell am force-stop "$app"
echo "the first page came up each time"
