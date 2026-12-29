#!/bin/sh
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Fails if a Dart file is not formatted. To fix: dart format lib test tools
set -eu
cd "$(dirname "$0")/.."
flutter pub get --enforce-lockfile
git ls-files -co --exclude-standard -z '*.dart' |
    xargs -0 dart format --output=none --set-exit-if-changed
