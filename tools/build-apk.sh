#!/bin/sh
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Builds the release APK with the version of the checked-out commit
# (tools/build-version.sh, D-004). Further arguments go to `flutter build apk`.
# The APK: build/app/outputs/flutter-apk/app-release.apk
set -eu
cd "$(dirname "$0")/.."

if [ "$(git rev-parse --is-shallow-repository)" != false ]; then
    echo "the version counts commits: get the full history with git fetch --unshallow" >&2
    exit 1
fi
name=$(sh tools/build-version.sh)
[ -n "$name" ] || { echo "no version: is this a git checkout with history?" >&2; exit 1; }
# Android wants a whole number that only grows: MAJOR.YYMMDD.N becomes
# MAJOR * 100000000 + YYMMDD * 100 + N.
major=${name%%.*}
rest=${name#*.}
day=${rest%.*}
count=${rest#*.}
[ "$count" -le 99 ] || { echo "more than 100 builds on $day: the version code has no room" >&2; exit 1; }
code=$((major * 100000000 + day * 100 + count))
echo "version $name, version code $code"

flutter pub get --enforce-lockfile
# The last --target counts, so no argument can put another entry point, such as
# tools/ci/store_check.dart, into this APK. The app shows MACROMAMBA_VERSION on
# the page More.
flutter build apk --release --no-pub --build-name="$name" --build-number="$code" "$@" \
    --dart-define=MACROMAMBA_VERSION="$name" --target lib/main.dart
