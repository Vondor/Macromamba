#!/bin/sh
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Looks whether the newer of two signed test versions is one that phones can
# take as an update of the older one: id and name of the test version, a higher
# version code, and both signed with one key, the expected one and not a debug
# key. Prints the SHA-256 of the key's certificate. What else is in the APK is
# checked by tools/check-apk.sh.
# Usage: tools/check-test-apk.sh OLDER.apk NEWER.apk certificate.sha256
set -eu
[ $# = 3 ] || { echo "usage: tools/check-test-apk.sh OLDER.apk NEWER.apk certificate.sha256" >&2; exit 1; }
[ -n "${ANDROID_HOME:-}" ] || { echo "set ANDROID_HOME to the Android SDK" >&2; exit 1; }
aapt2=$(find "$ANDROID_HOME/build-tools" -name aapt2 -type f | sort -V | tail -n 1)
[ -n "$aapt2" ] || { echo "no aapt2 in $ANDROID_HOME/build-tools" >&2; exit 1; }
apksigner=$(dirname "$aapt2")/apksigner
expected=$(cat "$3")
echo "$expected" | grep -Eqx '[0-9a-f]{64}' || { echo "no SHA-256 in $3" >&2; exit 1; }

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
last=0
for apk in "$1" "$2"; do
    "$aapt2" dump badging "$apk" >"$tmp/badging"
    grep -q "^package: name='io\.github\.vondor\.macromamba\.test' " "$tmp/badging" ||
        { echo "$apk does not have the id of the test version" >&2; exit 1; }
    # One line for each language.
    grep '^application-label' "$tmp/badging" >"$tmp/names" || { echo "$apk has no name" >&2; exit 1; }
    if grep -v ":'Macromamba Test'\$" "$tmp/names" >&2; then
        echo "$apk does not have the name of the test version" >&2
        exit 1
    fi
    code=$(sed -n "s/^package: .* versionCode='\([0-9]*\)'.*/\1/p" "$tmp/badging")
    [ "$code" -gt "$last" ] || { echo "the version code of $apk is not above $last" >&2; exit 1; }
    last=$code

    "$apksigner" verify --print-certs "$apk" >"$tmp/certificates" ||
        { echo "the signature of $apk is not valid" >&2; exit 1; }
    if grep -q 'CN=Android Debug' "$tmp/certificates"; then
        echo "$apk is signed with a debug key" >&2
        exit 1
    fi
    found=$(sed -n 's/.*certificate SHA-256 digest: //p' "$tmp/certificates" | sort -u)
    [ "$found" = "$expected" ] || { echo "$apk is signed with another key" >&2; exit 1; }
    echo "$apk: test version, version code $code, signed with the expected key"
done
echo "SHA-256 of the certificate: $expected"
