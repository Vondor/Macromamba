#!/bin/sh
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Runs all tests. The one of tools/make_foods.py needs Python 3; building the
# app does not.
set -eu
cd "$(dirname "$0")/.."
flutter pub get --enforce-lockfile
flutter test --no-pub
python3 -I test/make_foods_test.py
