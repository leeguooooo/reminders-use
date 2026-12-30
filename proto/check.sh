#!/bin/sh
# check.sh <op> : run the CLI from this terminal, a launchd job and another app
set -eu
cd "$(dirname "$0")"
op=${1:-status}; w=$(mktemp -d); cli="$HOME/Library/Application Support/reminders-use/probe-cli"
quit() { "$cli" quit >/dev/null 2>&1 || true; sleep 1; }
# Each caller starts the host itself, so each one is tested as the launcher.
quit; printf 'terminal '; "$cli" "$op"
quit
label=com.leeguooooo.reminders-use.probe-job
cat > "$w/job.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>Label</key><string>$label</string>
<key>ProgramArguments</key><array><string>$cli</string><string>$op</string></array>
<key>RunAtLoad</key><true/><key>StandardOutPath</key><string>$w/job.out</string><key>StandardErrorPath</key><string>$w/job.out</string>
</dict></plist>
P
launchctl bootstrap "gui/$(id -u)" "$w/job.plist"
i=0; while [ ! -s "$w/job.out" ] && [ $i -lt 100 ]; do sleep 0.3; i=$((i+1)); done
launchctl bootout "gui/$(id -u)/$label" || true
printf 'launchd  '; cat "$w/job.out"
quit
c="$w/Caller.app/Contents"; mkdir -p "$c/MacOS"; cp build/caller "$c/MacOS/caller"
cat > "$c/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>com.leeguooooo.reminders-use.probe-caller</string><key>CFBundleExecutable</key><string>caller</string><key>CFBundlePackageType</key><string>APPL</string><key>LSUIElement</key><true/></dict></plist>
P
codesign --force --sign - "$w/Caller.app" 2>/dev/null
open -g -W "$w/Caller.app" --args "$cli" "$op" "$w/app.out"
printf 'app      '; cat "$w/app.out"
rm -rf "$w"
