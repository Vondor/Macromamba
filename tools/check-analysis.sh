#!/bin/sh
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Static analysis; infos and warnings fail as well as errors.
set -eu
cd "$(dirname "$0")/.."
flutter pub get --enforce-lockfile
flutter analyze --no-pub --fatal-infos --fatal-warnings
