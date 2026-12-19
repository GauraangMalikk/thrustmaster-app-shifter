#!/bin/bash
# Installs App Shifter for your user: builds the helper, starts it now and at every login.
# Needs: macOS 13 or later and Apple's command line tools (xcode-select --install).
# Your gears.json is kept when you run this again after an update.
set -euo pipefail
cd "$(dirname "$0")"
DIR="$HOME/Library/Application Support/AppShifter"
LOGS="$HOME/Library/Logs/AppShifter"
LABEL=com.gauraangmalik.appshifter
AGENT="$HOME/Library/LaunchAgents/$LABEL.plist"

[ "$(uname)" = Darwin ] || { echo "This is for macOS."; exit 1; }
xcrun --find swiftc >/dev/null 2>&1 || { echo "Needs Apple's command line tools. Run  xcode-select --install  then run this again."; exit 1; }

mkdir -p "$DIR" "$LOGS" "$HOME/Library/LaunchAgents"
echo "Building app-shifter…"
xcrun swiftc -O src/app-shifter.swift -o "$DIR/app-shifter.new"
codesign -s - -f "$DIR/app-shifter.new" >/dev/null 2>&1 || true
mv -f "$DIR/app-shifter.new" "$DIR/app-shifter"
if [ -f "$DIR/gears.json" ]; then echo "Kept your gears.json."; else cp gears.example.json "$DIR/gears.json"; echo "Made gears.json from the example."; fi

cat > "$AGENT" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key><array><string>$DIR/app-shifter</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>ThrottleInterval</key><integer>5</integer>
  <key>ProcessType</key><string>Interactive</string>
  <key>LimitLoadToSessionType</key><string>Aqua</string>
  <key>StandardErrorPath</key><string>$LOGS/errors.log</string>
</dict>
</plist>
PLIST
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$AGENT"

echo
"$DIR/app-shifter" --check || true
echo
echo "Running. Shift into a gear to try it."
echo "Change what each gear opens in:  $DIR/gears.json  (no restart needed)"
echo "Log: $LOGS/app-shifter.log     Remove: ./uninstall.sh"
