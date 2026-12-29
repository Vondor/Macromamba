#!/bin/sh
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Builds the test version for phones (docs/TEST_BUILD.md): the release build with
# an id and a name of its own. Builds it twice, the second time with a version
# code lower by one, so that tools/update-test.sh has something to update.
# Neither can be handed out before tools/sign-test-apk.sh has signed it.
# Further arguments go to `flutter build apk`.
# The APKs: build/test-build/newer.apk and build/test-build/older.apk
set -eu
cd "$(dirname "$0")/.."
[ -n "${ANDROID_HOME:-}" ] || { echo "set ANDROID_HOME to the Android SDK" >&2; exit 1; }
aapt2=$(find "$ANDROID_HOME/build-tools" -name aapt2 -type f | sort -V | tail -n 1)
[ -n "$aapt2" ] || { echo "no aapt2 in $ANDROID_HOME/build-tools" >&2; exit 1; }

# Gradle writes it where the app itself goes. Nothing of it stays there, not
# even if the build stops.
gradle=build/app/outputs/apk/release/app-release.apk
flutter=build/app/outputs/flutter-apk/app-release.apk
trap 'rm -f "$gradle" "$flutter" "$flutter.sha1"' EXIT
rm -rf build/test-build
mkdir -p build/test-build

sh tools/build-apk.sh --android-project-arg=macromambaTestBuild=true "$@"
mv "$flutter" build/test-build/newer.apk
code=$("$aapt2" dump badging build/test-build/newer.apk |
    sed -n "s/^package: .* versionCode='\([0-9]*\)'.*/\1/p")
[ -n "$code" ] || { echo "no version code in the APK" >&2; exit 1; }
echo "once more, with version code $((code - 1))"
sh tools/build-apk.sh --android-project-arg=macromambaTestBuild=true "$@" \
    --build-number="$((code - 1))"
mv "$flutter" build/test-build/older.apk
