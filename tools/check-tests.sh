#!/bin/sh
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Runs all tests.
set -eu
cd "$(dirname "$0")/.."
flutter pub get --enforce-lockfile
flutter test --no-pub
