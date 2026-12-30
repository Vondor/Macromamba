#!/bin/sh
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# What tools/build-apk.sh and tools/build-aab.sh share: a release build of the
# app with the version of the checked-out commit (tools/build-version.sh, D-004).
# Usage: tools/build-app.sh apk|appbundle [arguments for `flutter build`]
set -eu
cd "$(dirname "$0")/.."
kind=${1:-}
case $kind in
    apk | appbundle) shift ;;
    *) echo "usage: tools/build-app.sh apk|appbundle [arguments for flutter build]" >&2; exit 1 ;;
esac

if [ "$(git rev-parse --is-shallow-repository)" != false ]; then
    echo "the version counts commits: get the full history with git fetch --unshallow" >&2
    exit 1
fi
name=$(sh tools/build-version.sh)
[ -n "$name" ] || { echo "no version: is this a git checkout with history?" >&2; exit 1; }
code=$(sh tools/version-code.sh "$name")
echo "version $name, version code $code"

flutter pub get --enforce-lockfile
# The last --target counts, so no argument can put another entry point, such as
# tools/ci/store_check.dart, into the app. The app shows MACROMAMBA_VERSION on
# the page More.
flutter build "$kind" --release --no-pub --build-name="$name" --build-number="$code" "$@" \
    --dart-define=MACROMAMBA_VERSION="$name" --target lib/main.dart
