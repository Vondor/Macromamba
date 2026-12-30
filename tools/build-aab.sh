#!/bin/sh
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Builds the app bundle for Google Play (docs/google-play.md): the same release
# build as tools/build-apk.sh, in the form Google makes the APKs of. Gradle signs
# it with this computer's debug key, which Google refuses; tools/sign-aab.sh puts
# the upload key in its place.
# The bundle: build/google-play/macromamba.aab
set -eu
cd "$(dirname "$0")/.."
rm -rf build/google-play
sh tools/build-app.sh appbundle "$@"
mkdir -p build/google-play
mv build/app/outputs/bundle/release/app-release.aab build/google-play/macromamba.aab
echo "built build/google-play/macromamba.aab"
