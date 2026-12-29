#!/bin/sh
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Every package in pubspec.lock must have a licence on the allowlist in
# docs/THIRD_PARTY.md, and every direct one a row there.
set -eu
cd "$(dirname "$0")/.."
flutter pub get --enforce-lockfile
dart run tools/check_licenses.dart
