#!/bin/sh
# bundle.sh <version> <binary> : dist/reminders-use.app, signed.
# The bundle id and the team are what macOS ties the Reminders grant to: never change them.
set -eu
cd "$(dirname "$0")/.."
v=$1 bin=$2 app=dist/reminders-use.app
rm -rf "$app"; mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin" "$app/Contents/MacOS/reminders-use"
sed "s/@VERSION@/$v/g" packaging/Info.plist > "$app/Contents/Info.plist"
for l in en zh-Hans ja es; do mkdir -p "$app/Contents/Resources/$l.lproj"; cp "packaging/$l.strings" "$app/Contents/Resources/$l.lproj/InfoPlist.strings"; done
cp LICENSE install.sh skills/reminders-use/SKILL.md "$app/Contents/Resources/"
codesign --force --options runtime --timestamp --entitlements packaging/entitlements.plist --sign "${SIGN_IDENTITY:-Developer ID Application}" "$app"
codesign --verify --strict "$app"
