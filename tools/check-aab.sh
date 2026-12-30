#!/bin/sh
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Looks whether a signed app bundle is one that Google Play may get:
#   - wholly signed with one key, the expected one and not a debug key
#   - a valid bundle of one module, so that nothing is loaded later
#   - id and name of the store version, not of the test version
#   - version and version code of the checked-out commit
#   - not open to a debugger, and not marked as for tests only
#   - all that tools/check-apk.sh looks at: permissions, cloud backup, the app
#     itself, the foods
# For the last three it lets Google's bundletool make one APK of the bundle that
# holds everything. That APK, signed with a key that is thrown away, is left in
# UNIVERSAL.apk, so that an emulator can try what is in the bundle.
# Usage: tools/check-aab.sh BUNDLE.aab certificate.sha256 [UNIVERSAL.apk]
#        (needs ANDROID_HOME with build-tools, and Java)
set -eu
cd "$(dirname "$0")/.."
if [ $# -lt 2 ] || [ $# -gt 3 ]; then
    echo "usage: tools/check-aab.sh BUNDLE.aab certificate.sha256 [UNIVERSAL.apk]" >&2
    exit 1
fi
bundle=$1
[ -f "$bundle" ] || { echo "no app bundle at $bundle" >&2; exit 1; }
expected=$(cat "$2")
echo "$expected" | grep -Eqx '[0-9a-f]{64}' || { echo "no SHA-256 in $2" >&2; exit 1; }
[ -n "${ANDROID_HOME:-}" ] || { echo "set ANDROID_HOME to the Android SDK" >&2; exit 1; }
aapt2=$(find "$ANDROID_HOME/build-tools" -name aapt2 -type f | sort -V | tail -n 1)
[ -n "$aapt2" ] || { echo "no aapt2 in $ANDROID_HOME/build-tools" >&2; exit 1; }
bundletool=$(sh tools/get-bundletool.sh)

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Java's messages are read below, so they have to be English. Without -strict
# jarsigner calls a file that is not signed at all a success.
jarsigner -J-Duser.language=en -verify "$bundle" >"$tmp/verified" 2>&1 ||
    { echo "the signature of $bundle is not valid" >&2; exit 1; }
grep -q '^jar verified\.' "$tmp/verified" || { echo "$bundle is not signed" >&2; exit 1; }
if grep -qi 'unsigned entries' "$tmp/verified"; then
    echo "something was put into $bundle after it was signed" >&2
    exit 1
fi
keytool -J-Duser.language=en -printcert -jarfile "$bundle" >"$tmp/certificates" 2>/dev/null ||
    { echo "no certificate in $bundle" >&2; exit 1; }
if grep -q 'CN=Android Debug' "$tmp/certificates"; then
    echo "$bundle is signed with a debug key" >&2
    exit 1
fi
found=$(sed -n 's/^[[:space:]]*SHA256: //p' "$tmp/certificates" | tr -d ':' | tr 'A-F' 'a-f' | sort -u)
[ "$found" = "$expected" ] || { echo "$bundle is signed with another key" >&2; exit 1; }
echo "signed with the expected key"

java -jar "$bundletool" validate --bundle="$bundle" >"$tmp/validated" 2>&1 ||
    { cat "$tmp/validated" >&2; echo "$bundle is not a valid app bundle" >&2; exit 1; }
# What is not a module: metadata for Google, and the signature.
modules=$(unzip -Z1 "$bundle" | sed -n 's|/.*||p' | grep -vxE 'BUNDLE-METADATA|META-INF' | sort -u)
[ "$modules" = base ] || { echo "$bundle has other modules than the app: $modules" >&2; exit 1; }

# Without a key bundletool would take a debug key if it finds one, or none.
printf 'throwaway' >"$tmp/password"
keytool -genkeypair -storetype PKCS12 -keystore "$tmp/key.p12" -alias throwaway \
    -storepass:file "$tmp/password" -keyalg RSA -keysize 3072 -validity 2 \
    -dname "CN=Throwaway" >/dev/null 2>&1 || { echo "no throwaway key could be made" >&2; exit 1; }
java -jar "$bundletool" build-apks --mode=universal --bundle="$bundle" --output="$tmp/all.apks" \
    --ks="$tmp/key.p12" --ks-key-alias=throwaway --ks-pass="file:$tmp/password" \
    --key-pass="file:$tmp/password" >"$tmp/built" 2>&1 ||
    { cat "$tmp/built" >&2; echo "no APK could be made of $bundle" >&2; exit 1; }
unzip -p "$tmp/all.apks" universal.apk >"$tmp/universal.apk"

"$aapt2" dump badging "$tmp/universal.apk" >"$tmp/badging"
grep -q "^package: name='de\.serpentsoftware\.macromamba' " "$tmp/badging" ||
    { echo "$bundle does not have the id of the store version" >&2; exit 1; }
# One line for each language.
grep '^application-label' "$tmp/badging" >"$tmp/names" || { echo "$bundle has no name" >&2; exit 1; }
if grep -v ":'Macromamba'\$" "$tmp/names" >&2; then
    echo "$bundle does not have the name of the store version" >&2
    exit 1
fi
version=$(sh tools/build-version.sh)
code=$(sh tools/version-code.sh "$version")
grep -q "^package: .* versionCode='$code' versionName='$version'" "$tmp/badging" || {
    head -n 1 "$tmp/badging" >&2
    echo "$bundle is not version $version with version code $code, those of this commit" >&2
    exit 1
}
if grep -E '^(application-debuggable|testOnly)' "$tmp/badging" >&2; then
    echo "$bundle is open to a debugger or for tests only" >&2
    exit 1
fi
echo "store version $version, version code $code, not open to a debugger"

sh tools/check-apk.sh "$tmp/universal.apk"
if [ -n "${3:-}" ]; then
    cp "$tmp/universal.apk" "$3"
fi
echo "SHA-256 of the certificate: $expected"
