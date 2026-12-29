#!/bin/sh
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Installs the pinned Flutter into DIR/flutter (Linux x86-64) from Flutter's own
# download server and checks the file's SHA-256, as listed in
# releases_linux.json there. Used by CI; on a developer's computer any Flutter
# of the pinned version will do.
# Usage: tools/ci/install-flutter.sh DIR
set -eu
# Keep in step with `flutter:` in pubspec.yaml and the cache key in ci.yml.
version=3.50.4
sha256=42e2c5ae1fb14b1653570b17d5f7b30d11cc3fb412d03e695ef8150bb8abf468

dir=$1
mkdir -p "$dir"
if [ ! -x "$dir/flutter/bin/flutter" ]; then
    archive=$dir/flutter.tar.xz
    curl -sSfL --retry 5 --retry-all-errors -o "$archive" \
        "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_$version-stable.tar.xz"
    echo "$sha256  $archive" | sha256sum -c -
    tar -xJf "$archive" -C "$dir"
    rm "$archive"
fi
"$dir/flutter/bin/flutter" --disable-analytics >/dev/null
"$dir/flutter/bin/dart" --disable-analytics >/dev/null
"$dir/flutter/bin/flutter" --version
