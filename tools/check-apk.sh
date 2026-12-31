#!/bin/sh
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Looks at the built APK, so at the manifest merged from the app and all its
# packages:
#   - the permissions in it are exactly those in tools/permissions.txt
#   - a phone without a camera can have it, and it asks for nothing of Google
#     Play services
#   - Android's cloud backup is off
#   - other apps can read nothing of it but one file that the user sends
#   - it offers itself for files that can be recipes, and for no others
#   - it is the app itself, not the one of tools/build-store-check.sh
#   - the app can show its version: the number Android has is in its code too
#   - Flutter's icon font is not in it (docs/THIRD_PARTY.md)
#   - the basic foods and their everyday names are in it, unchanged
# Usage: tools/check-apk.sh [APK]   (needs ANDROID_HOME with build-tools)
set -eu
cd "$(dirname "$0")/.."
apk=${1:-build/app/outputs/flutter-apk/app-release.apk}
[ -f "$apk" ] || { echo "no APK at $apk: run tools/build-apk.sh first" >&2; exit 1; }
[ -n "${ANDROID_HOME:-}" ] || { echo "set ANDROID_HOME to the Android SDK" >&2; exit 1; }
aapt2=$(find "$ANDROID_HOME/build-tools" -name aapt2 -type f | sort -V | tail -n 1)
[ -n "$aapt2" ] || { echo "no aapt2 in $ANDROID_HOME/build-tools" >&2; exit 1; }

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# The app's own code, compiled; each processor has its copy. The app's name has
# to be found in it, or this would look in the wrong place.
unzip -p "$apk" 'lib/*/libapp.so' >"$tmp/code" || { echo "no app code in $apk" >&2; exit 1; }
if grep -aq 'STORE CHECK' "$tmp/code"; then
    echo "this is the store check for CI, not the app: run tools/build-apk.sh" >&2
    exit 1
fi
grep -aq 'Macromamba' "$tmp/code" || { echo "unexpected app code in $apk" >&2; exit 1; }
echo "the app itself"

# Without its number the page More says "unknown".
"$aapt2" dump badging "$apk" >"$tmp/badging"
version=$(sed -n "s/^package: .* versionName='\([^']*\)'.*/\1/p" "$tmp/badging")
[ -n "$version" ] || { echo "no version name in $apk" >&2; exit 1; }
grep -aqF "$version" "$tmp/code" ||
    { echo "the app does not know its version $version: run tools/build-apk.sh" >&2; exit 1; }
echo "version $version, also in the app"

# The app's own font has to be in the list, or this would look in the wrong place.
unzip -l "$apk" >"$tmp/files"
grep -q 'flutter_assets/.*Figtree' "$tmp/files" || { echo "no fonts found in $apk" >&2; exit 1; }
if grep -iE 'MaterialIcons|CupertinoIcons' "$tmp/files" >&2; then
    echo "an icon font is in the APK: its licence is not on the allowlist" >&2
    exit 1
fi
echo "no icon font"

for foods in basic-foods everyday-names kitchen-weights polish-names; do
    foods=assets/foods/$foods.tsv
    unzip -p "$apk" "assets/flutter_assets/$foods" >"$tmp/foods" || true
    cmp "$foods" "$tmp/foods" >&2 || { echo "the foods in $apk are not those of $foods" >&2; exit 1; }
done
echo "the basic foods, their everyday and Polish names and their kitchen weights"

# `dump permissions` prints "package: <id>" and one line per permission the
# APK declares or asks for. A line without a name in it counts as unexpected.
"$aapt2" dump permissions "$apk" >"$tmp/dump"
grep -q '^package: ' "$tmp/dump" || { echo "unexpected output of aapt2" >&2; exit 1; }
sed -e '/^package: /d' -e '/^[[:space:]]*$/d' -e "s/.*name='\([^']*\)'.*/\1/" "$tmp/dump" |
    sort -u >"$tmp/found"
sed -e 's/#.*//' -e 's/[[:space:]]//g' -e '/^$/d' tools/permissions.txt |
    sort -u >"$tmp/expected"
if ! diff -u "$tmp/expected" "$tmp/found" >"$tmp/diff"; then
    echo "The permissions in the APK differ from tools/permissions.txt" >&2
    echo "(lines with + are in the APK only, lines with - in the list only):" >&2
    cat "$tmp/diff" >&2
    exit 1
fi
echo "permissions as listed: $(wc -l <"$tmp/found")"

# Google Play hides the app from phones that lack what it says it needs.
if grep -E "uses-(implied-)?feature: name='android.hardware.camera" "$tmp/badging" >&2; then
    echo "the app can't be installed without a camera" >&2
    exit 1
fi
grep -q "uses-feature-not-required: name='android.hardware.camera'" "$tmp/badging" ||
    { echo "unexpected features of $apk" >&2; exit 1; }
echo "no camera needed"

"$aapt2" dump xmltree --file AndroidManifest.xml "$apk" >"$tmp/manifest"
if grep -F 'com.google.android.gms' "$tmp/manifest" >&2; then
    echo "a part for Google Play services is in the APK" >&2
    exit 1
fi
echo "no Google Play services"
if ! grep -Eq 'android:allowBackup\(0x[0-9a-f]+\)=false' "$tmp/manifest" ||
    ! grep -q 'android:dataExtractionRules' "$tmp/manifest"; then
    echo "cloud backup is not off: allowBackup=false and dataExtractionRules are needed" >&2
    exit 1
fi
# The rules themselves: everything excluded, nothing included. The build renames
# the file, so its path comes from the resource table.
"$aapt2" dump resources "$apk" >"$tmp/resources"
rules=$(grep -A 1 ' xml/data_extraction_rules$' "$tmp/resources" |
    sed -n 's/.*(file) \([^ ]*\) .*/\1/p')
[ -n "$rules" ] || { echo "no backup rules in the APK" >&2; exit 1; }
"$aapt2" dump xmltree --file "$rules" "$apk" >"$tmp/rules"
sed -n '/E: cloud-backup/,/E: device-transfer/p' "$tmp/rules" >"$tmp/cloud"
for domain in root file database sharedpref external \
    device_root device_file device_database device_sharedpref; do
    grep -A 1 "domain=\"$domain\"" "$tmp/cloud" | grep -q 'path="\."' ||
        { echo "cloud backup is not off: $domain is not excluded" >&2; exit 1; }
done
if grep -q 'E: include' "$tmp/cloud"; then
    echo "cloud backup is not off: the rules include something" >&2
    exit 1
fi
echo "cloud backup is off"

# The part that lends a file to a messenger (SentFiles.kt). The id of the app is
# in its name: two apps with the same one could not be on one phone.
id=$(sed -n "s/^package: name='\([^']*\)'.*/\1/p" "$tmp/badging")
[ -n "$id" ] || { echo "no id in $apk" >&2; exit 1; }
awk '/E: provider/ { if (part) print part; part = $0; next }
    /E: / && !/E: meta-data/ { if (part) print part; part = ""; next }
    part { part = part " " $0 }
    END { if (part) print part }' "$tmp/manifest" >"$tmp/providers"
grep -F '.SentFileProvider"' "$tmp/providers" >"$tmp/provider" || true
if [ "$(wc -l <"$tmp/provider")" -ne 1 ] ||
    ! grep -qF ":authorities(0x01010018)=\"$id.files\"" "$tmp/provider" ||
    ! grep -Eq ':exported\(0x[0-9a-f]+\)=false' "$tmp/provider" ||
    ! grep -Eq ':grantUriPermissions\(0x[0-9a-f]+\)=true' "$tmp/provider"; then
    echo "the part that lends sent files is not as it has to be:" >&2
    cat "$tmp/provider" >&2
    exit 1
fi
if grep -E ':exported\(0x[0-9a-f]+\)=true' "$tmp/providers" >&2; then
    echo "other apps can ask this provider for data" >&2
    exit 1
fi
paths=$(grep -A 1 ' xml/sent_files$' "$tmp/resources" |
    sed -n 's/.*(file) \([^ ]*\) .*/\1/p')
[ -n "$paths" ] || { echo "no list of what can be lent in the APK" >&2; exit 1; }
"$aapt2" dump xmltree --file "$paths" "$apk" |
    sed -n -e 's/.*E: \([a-z-]*\) .*/\1/p' -e 's/.*A: \([a-z]*\)="\([^"]*\)".*/\1=\2/p' |
    tr '\n' ' ' >"$tmp/paths"
if [ "$(cat "$tmp/paths")" != 'paths cache-path name=sent path=sent/ ' ]; then
    echo "more than the folder for sent files can be lent: $(cat "$tmp/paths")" >&2
    exit 1
fi
echo "only a file that is sent can be read by another app"

# What the app offers itself for (D-046). One line for each filter of the page,
# with everything in it; a type or an address more would put the app into the
# lists of other files too.
awk '/E: activity / { is_main = 0; is_page = 1; next }
    /E: (activity-alias|service|receiver|provider)/ { is_page = 0 }
    is_page && /:name\(0x[0-9a-f]+\)=".*\.MainActivity"/ { is_main = 1 }
    /E: intent-filter/ { if (line) print line; line = is_page && is_main ? "filter" : ""; next }
    /E: / && !/E: (action|category|data) / { if (line) print line; line = "" }
    line && /A: / {
        sub(/ \(Raw: .*/, "")
        sub(/^ *A: (http:[^ (]*:)?/, "")
        sub(/\(0x[0-9a-f]+\)/, "")
        line = line " " $0
    }
    END { if (line) print line }' "$tmp/manifest" >"$tmp/filters"
cat >"$tmp/expected-filters" <<'END'
filter name="android.intent.action.MAIN" name="android.intent.category.LAUNCHER"
filter name="android.intent.action.VIEW" name="android.intent.category.DEFAULT" scheme="content" mimeType="application/json" mimeType="text/json" mimeType="application/octet-stream"
filter name="android.intent.action.VIEW" name="android.intent.category.DEFAULT" scheme="content" host="*" mimeType="*/*" pathSuffix=".json" pathPattern=".*\.json" pathPattern=".*\..*\.json" pathPattern=".*\..*\..*\.json" pathPattern=".*\..*\..*\..*\.json" pathPattern=".*\..*\..*\..*\..*\.json"
filter name="android.intent.action.SEND" name="android.intent.category.DEFAULT" mimeType="application/json" mimeType="text/json" mimeType="application/octet-stream"
END
if ! diff -u "$tmp/expected-filters" "$tmp/filters" >&2; then
    echo "the app offers itself for other files than it should" >&2
    exit 1
fi
# 2 is singleTask: a second one of the page would not know what the first one
# changes.
awk '/E: / { is_page = /E: activity / } is_page' "$tmp/manifest" >"$tmp/pages"
grep -Eq ':launchMode\(0x[0-9a-f]+\)=2$' "$tmp/pages" ||
    { echo "a file from another app would open the app a second time" >&2; exit 1; }
grep -A 1 'flutter_deeplinking_enabled' "$tmp/manifest" | grep -Eq ':value\(0x[0-9a-f]+\)=false' ||
    { echo "Flutter would take the address of a file for a page" >&2; exit 1; }
echo "offered for files with recipes only"
