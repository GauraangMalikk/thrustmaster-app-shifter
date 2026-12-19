#!/bin/bash
# Stops App Shifter and removes it. Your gears.json is kept unless you add --all.
set -euo pipefail
DIR="$HOME/Library/Application Support/AppShifter"
LABEL=com.gauraangmalik.appshifter
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/$LABEL.plist" "$DIR/app-shifter"
rm -rf "$HOME/Library/Logs/AppShifter"
if [ "${1:-}" = --all ]; then rm -rf "$DIR"; echo "Removed, settings too."
else echo "Removed. Your settings are still in $DIR/gears.json (./uninstall.sh --all removes them too)."; fi
