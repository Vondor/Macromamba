#!/bin/sh
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Says whether a change is more than documentation, so that CI builds and tries
# the app only then:
#
#   sh tools/ci/app-changed.sh <base commit> <head commit>   -> app=true
#
# Every file counts as app code unless it is listed here.
set -eu

# Without --no-renames, code moved into docs/ would only show its new place.
changed=$(git diff --no-renames --name-only "$1...$2")
# The licence check and its test read this one.
if echo "$changed" | grep -qx docs/THIRD_PARTY.md; then
    echo app=true
elif echo "$changed" | grep -qvE '^docs/|^[^/]*\.md$|^\.github/(ISSUE_TEMPLATE/|PULL_REQUEST_TEMPLATE\.md$)|^CODEOWNERS$|^$'; then
    echo app=true
else
    echo app=false
fi
