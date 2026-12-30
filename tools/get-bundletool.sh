#!/bin/sh
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Prints where Google's bundletool lies, with which tools/check-aab.sh looks into
# an app bundle. Downloads the pinned version from the project's releases if it
# is not there yet, and compares its SHA-256 every time (docs/THIRD_PARTY.md).
set -eu
cd "$(dirname "$0")/.."
version=1.18.3
sha256=a099cfa1543f55593bc2ed16a70a7c67fe54b1747bb7301f37fdfd6d91028e29

jar=build/bundletool/bundletool-all-$version.jar
if [ ! -f "$jar" ]; then
    mkdir -p build/bundletool
    curl -sSfL --retry 5 --retry-all-errors -o "$jar.tmp" \
        "https://github.com/google/bundletool/releases/download/$version/bundletool-all-$version.jar" >&2
    mv "$jar.tmp" "$jar"
fi
echo "$sha256  $jar" | sha256sum -c - >/dev/null 2>&1 || {
    rm -f "$jar"
    echo "bundletool is not the expected file; it was deleted, try again" >&2
    exit 1
}
echo "$jar"
