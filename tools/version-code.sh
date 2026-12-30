#!/bin/sh
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Prints Android's version code for a version of tools/build-version.sh (D-004).
# Android wants a whole number that only grows: MAJOR.YYMMDD.N becomes
# MAJOR * 100000000 + YYMMDD * 100 + N.
# Usage: tools/version-code.sh 0.261230.4   -> 26123004
set -eu
echo "${1:-}" | grep -Eqx '[0-9]+\.[0-9]{6}\.[0-9]+' ||
    { echo "not a version of tools/build-version.sh: ${1:-}" >&2; exit 1; }
major=${1%%.*}
rest=${1#*.}
day=${rest%.*}
count=${rest#*.}
[ "$count" -le 99 ] || { echo "more than 100 builds on $day: the version code has no room" >&2; exit 1; }
echo $((major * 100000000 + day * 100 + count))
