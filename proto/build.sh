#!/bin/sh
# build.sh <version> : signed probe app in proto/build/<version>/
set -eu
cd "$(dirname "$0")"
v=$1; out=build/$v; app="$out/reminders-use.app"
id=${SIGN_IDENTITY:-Developer ID Application}
rm -rf "$out"; mkdir -p "$app/Contents/MacOS"
swiftc -O -swift-version 5 -target arm64-apple-macosx14.0 Sources/main.swift -o "$app/Contents/MacOS/reminders-use"
cat > "$app/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>com.leeguooooo.reminders-use</string>
<key>CFBundleName</key><string>reminders-use</string>
<key>CFBundleDisplayName</key><string>reminders-use</string>
<key>CFBundleExecutable</key><string>reminders-use</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$v</string>
<key>CFBundleVersion</key><string>$v</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSRemindersFullAccessUsageDescription</key><string>把待办写进自己建的列表，并看它们有没有被勾掉或改动。别的列表，你明说了才读写。 Adds to-dos to a list of its own and checks whether you completed or changed them. Your other lists are left alone unless you say so.</string>
</dict></plist>
P
cat > "$out/ent.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>com.apple.security.personal-information.calendars</key><true/></dict></plist>
P
codesign --force --options runtime --timestamp --entitlements "$out/ent.plist" --sign "$id" "$app"
codesign --verify --strict "$app"
