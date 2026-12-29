#!/bin/sh
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Builds the app of tools/ci/store_check.dart, which tries the database on a
# real Android, as a release build like the one people get. It has the app's
# id, so it replaces the app on a phone. Never give it to anyone.
# Further arguments go to `flutter build apk`.
# The APK: build/store-check.apk
set -eu
cd "$(dirname "$0")/.."
# Gradle writes it where the app itself goes. Nothing of it stays there, not
# even if the build stops.
gradle=build/app/outputs/apk/release/app-release.apk
flutter=build/app/outputs/flutter-apk/app-release.apk
trap 'rm -f "$gradle" "$flutter" "$flutter.sha1"' EXIT
rm -f build/store-check.apk

flutter pub get --enforce-lockfile
flutter build apk --release --no-pub "$@" --target tools/ci/store_check.dart
mv "$flutter" build/store-check.apk
echo "built build/store-check.apk"
