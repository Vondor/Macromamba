#!/bin/sh
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Signs the app bundle of tools/build-aab.sh with the upload key, in place of the
# debug key of the computer that built it. The key comes in four environment
# variables, as in .github/workflows/google-play.yml:
#   SIGNING_KEYSTORE_B64    the keystore as base64, PKCS12 or JKS
#   SIGNING_STORE_PASSWORD  its password
#   SIGNING_KEY_ALIAS       the name of the key in it
#   SIGNING_KEY_PASSWORD    the key's password; in PKCS12 the same as the store's
# It is a file only while this runs, in a folder that only this user can read,
# and nothing about it is printed. With --throwaway a new key is made instead and
# is gone afterwards: enough to try all of this, but Google would refuse it.
# The SHA-256 of the key's certificate, which is no secret, goes into
# certificate.sha256 beside the bundle.
# Usage: tools/sign-aab.sh [--throwaway] BUNDLE.aab
set -eu
umask 077
throwaway=no
if [ "${1:-}" = --throwaway ]; then
    throwaway=yes
    shift
fi
[ $# = 1 ] || { echo "usage: tools/sign-aab.sh [--throwaway] BUNDLE.aab" >&2; exit 1; }
bundle=$1
[ -f "$bundle" ] || { echo "no app bundle at $bundle: run tools/build-aab.sh first" >&2; exit 1; }

key=$(mktemp -d)
trap 'rm -rf "$key"' EXIT
trap 'exit 1' HUP INT TERM
store=$key/keystore

if [ "$throwaway" = yes ]; then
    SIGNING_STORE_PASSWORD=$(od -An -N 24 -tx1 /dev/urandom | tr -d ' \n')
    SIGNING_KEY_PASSWORD=$SIGNING_STORE_PASSWORD
    SIGNING_KEY_ALIAS=throwaway
    export SIGNING_STORE_PASSWORD SIGNING_KEY_PASSWORD
    keytool -genkeypair -storetype PKCS12 -keystore "$store" -alias "$SIGNING_KEY_ALIAS" \
        -storepass:env SIGNING_STORE_PASSWORD -keyalg RSA -keysize 3072 -validity 2 \
        -dname "CN=Throwaway" >/dev/null 2>&1 || { echo "no throwaway key could be made" >&2; exit 1; }
else
    missing=
    [ -n "${SIGNING_KEYSTORE_B64:-}" ] || missing="$missing SIGNING_KEYSTORE_B64"
    [ -n "${SIGNING_STORE_PASSWORD:-}" ] || missing="$missing SIGNING_STORE_PASSWORD"
    [ -n "${SIGNING_KEY_ALIAS:-}" ] || missing="$missing SIGNING_KEY_ALIAS"
    [ -n "${SIGNING_KEY_PASSWORD:-}" ] || missing="$missing SIGNING_KEY_PASSWORD"
    if [ -n "$missing" ]; then
        echo "The upload key is not complete. Missing:$missing" >&2
        echo "In GitHub these are secrets of the environment play (docs/google-play.md)." >&2
        exit 1
    fi
    printf '%s' "$SIGNING_KEYSTORE_B64" | base64 -d >"$store" 2>/dev/null ||
        { echo "SIGNING_KEYSTORE_B64 is not base64" >&2; exit 1; }
    # No program started from here on needs it.
    unset SIGNING_KEYSTORE_B64
fi

# Java finds out by itself whether the file is PKCS12 or JKS.
keytool -list -keystore "$store" -storepass:env SIGNING_STORE_PASSWORD >/dev/null 2>&1 || {
    echo "the keystore can't be opened: is SIGNING_KEYSTORE_B64 a whole PKCS12 or JKS file, and does SIGNING_STORE_PASSWORD fit?" >&2
    exit 1
}
keytool -exportcert -keystore "$store" -alias "$SIGNING_KEY_ALIAS" \
    -storepass:env SIGNING_STORE_PASSWORD >"$key/certificate" 2>/dev/null ||
    { echo "the keystore has no key with the name in SIGNING_KEY_ALIAS" >&2; exit 1; }

# A bundle can hold several signatures side by side, so the old one goes first.
cp "$bundle" "$key/bundle.aab"
zip -qd "$key/bundle.aab" META-INF/MANIFEST.MF 'META-INF/*.SF' 'META-INF/*.RSA' \
    'META-INF/*.DSA' 'META-INF/*.EC' >/dev/null 2>&1 || true
jarsigner -keystore "$store" -storepass:env SIGNING_STORE_PASSWORD \
    -keypass:env SIGNING_KEY_PASSWORD -sigfile UPLOAD -digestalg SHA-256 \
    "$key/bundle.aab" "$SIGNING_KEY_ALIAS" >/dev/null 2>&1 || {
    echo "$bundle could not be signed: does SIGNING_KEY_PASSWORD fit? In a PKCS12 file it is the same as SIGNING_STORE_PASSWORD" >&2
    exit 1
}
# Only now, so that a bundle that could not be signed stays as it was.
cat "$key/bundle.aab" >"$bundle"
sha256sum <"$key/certificate" | cut -d ' ' -f 1 >"$(dirname "$bundle")/certificate.sha256"
echo "signed $bundle"
