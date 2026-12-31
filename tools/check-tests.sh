#!/bin/sh
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Runs all tests. The one of tools/make_foods.py needs Python 3; building the
# app does not.
#
# Usage: tools/check-tests.sh          runs everything
#        tools/check-tests.sh 2 3      runs the second of three parts (CI)
#        tools/check-tests.sh 2 3 list only names the test files of that part
# The parts deal out the test files in turn, so together they are all files.
set -eu
cd "$(dirname "$0")/.."
part=${1:-1}
parts=${2:-1}
case "$part$parts" in *[!0-9]*) echo "The part and the number of parts must be numbers." >&2; exit 2 ;; esac
if [ "$part" -lt 1 ] || [ "$part" -gt "$parts" ]; then
  echo "There is no part $part of $parts." >&2
  exit 2
fi
files=$(find test -name '*_test.dart' | LC_ALL=C sort | awk -v p="$part" -v n="$parts" 'NR % n == p % n')
if [ -z "$files" ]; then
  echo "Part $part of $parts has no test files." >&2
  exit 1
fi
if [ "${3:-}" = list ]; then
  echo "$files"
  exit 0
fi
flutter pub get --enforce-lockfile
# The file names hold no spaces, so they may be split here.
# shellcheck disable=SC2086
flutter test --no-pub $files
if [ "$part" -eq 1 ]; then
  python3 -I test/make_foods_test.py
fi
