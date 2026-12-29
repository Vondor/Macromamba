#!/bin/sh
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Signs APKs of tools/build-test-apk.sh with the test key, in place of the debug
# key of the computer that built them. The key comes in two environment
# variables, as in .github/workflows/test-build.yml:
#   TEST_KEYSTORE_BASE64    the PKCS12 file as base64, alias macromamba-test
#   TEST_KEYSTORE_PASSWORD  its password
# It is a file only while this runs, in a folder that only this user can read,
# and nothing about it is printed. With --throwaway a new key is made instead and
# is gone afterwards: enough to try an update, useless on a phone.
# The SHA-256 of the key's certificate, which is no secret, goes into
# certificate.sha256 beside the first APK.
# Usage: tools/sign-test-apk.sh [--throwaway] APK...
set -eu
umask 077
throwaway=no
if [ "${1:-}" = --throwaway ]; then
    throwaway=yes
    shift
fi
[ $# -ge 1 ] || { echo "usage: tools/sign-test-apk.sh [--throwaway] APK..." >&2; exit 1; }
[ -n "${ANDROID_HOME:-}" ] || { echo "set ANDROID_HOME to the Android SDK" >&2; exit 1; }
apksigner=$(find "$ANDROID_HOME/build-tools" -name apksigner | sort -V | tail -n 1)
[ -n "$apksigner" ] || { echo "no apksigner in $ANDROID_HOME/build-tools" >&2; exit 1; }

key=$(mktemp -d)
trap 'rm -rf "$key"' EXIT
trap 'exit 1' HUP INT TERM
store=$key/key.p12
alias=macromamba-test

if [ "$throwaway" = yes ]; then
    TEST_KEYSTORE_PASSWORD=$(od -An -N 24 -tx1 /dev/urandom | tr -d ' \n')
    export TEST_KEYSTORE_PASSWORD
    keytool -genkeypair -storetype PKCS12 -keystore "$store" -alias "$alias" \
        -storepass:env TEST_KEYSTORE_PASSWORD -keyalg RSA -keysize 3072 -validity 2 \
        -dname "CN=Throwaway" >/dev/null 2>&1 || { echo "no throwaway key could be made" >&2; exit 1; }
else
    if [ -z "${TEST_KEYSTORE_BASE64:-}" ] || [ -z "${TEST_KEYSTORE_PASSWORD:-}" ]; then
        echo "The test key is missing. In GitHub it is made of the two repository secrets" >&2
        echo "MACROMAMBA_TEST_KEYSTORE_BASE64 and MACROMAMBA_TEST_KEYSTORE_PASSWORD" >&2
        echo "(docs/TEST_BUILD.md)." >&2
        exit 1
    fi
    printf '%s' "$TEST_KEYSTORE_BASE64" | base64 -d >"$store" 2>/dev/null ||
        { echo "the test key is not base64" >&2; exit 1; }
    # No program started from here on needs it.
    unset TEST_KEYSTORE_BASE64
fi

keytool -exportcert -storetype PKCS12 -keystore "$store" -alias "$alias" \
    -storepass:env TEST_KEYSTORE_PASSWORD >"$key/certificate" 2>/dev/null || {
    echo "the test key can't be opened: is it a PKCS12 file with the alias $alias, and does the password fit?" >&2
    exit 1
}
sha256sum <"$key/certificate" | cut -d ' ' -f 1 >"$(dirname "$1")/certificate.sha256"

for apk in "$@"; do
    "$apksigner" sign --ks "$store" --ks-type PKCS12 --ks-key-alias "$alias" \
        --ks-pass env:TEST_KEYSTORE_PASSWORD --v4-signing-enabled false "$apk" >/dev/null 2>&1 ||
        { echo "$apk could not be signed" >&2; exit 1; }
    echo "signed $apk"
done
