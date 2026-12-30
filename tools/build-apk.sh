#!/bin/sh
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Builds the release APK with the version of the checked-out commit
# (tools/build-version.sh, D-004). Further arguments go to `flutter build apk`.
# The APK: build/app/outputs/flutter-apk/app-release.apk
set -eu
exec sh "$(dirname "$0")/build-app.sh" apk "$@"
