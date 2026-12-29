#!/bin/sh
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Installs an APK on the one connected device or emulator, over an older
# version if there is one. On the Android 7 emulator adb sometimes waits
# forever for an answer. So the first try has a time limit, and the second one
# copies the file to the device first. If that fails too, this fails.
# Usage: tools/install-apk.sh APK
set -eu
if [ $# -ne 1 ] || [ ! -f "$1" ]; then
    echo "usage: tools/install-apk.sh APK" >&2
    exit 2
fi
if [ -n "${ANDROID_HOME:-}" ]; then
    PATH=$PATH:$ANDROID_HOME/platform-tools
fi
command -v adb >/dev/null || { echo "no adb: set ANDROID_HOME to the Android SDK" >&2; exit 1; }

timeout "${INSTALL_LIMIT:-120}" adb install -r "$1" && exit
echo "::warning::adb gave no answer or refused the app; trying without streaming"
timeout 20 adb logcat -d -t 400 | grep -iE 'package|install|dex2oat|Finsky|ANR|fatal' | tail -n 60 || true
timeout 180 adb install -r --no-streaming "$1" || {
    echo "FAILED: the app could not be installed: $1" >&2
    exit 1
}
