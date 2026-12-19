#!/bin/bash
# Builds app-shifter and checks it without a shifter and without opening anything. Used by CI too.
set -euo pipefail
cd "$(dirname "$0")/.."
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0
ok() { pass=$((pass + 1)); echo "ok    $1"; }
fail() { echo "FAIL  $1"; echo "$2" | sed 's/^/      /'; exit 1; }
expect() { # name, text to find, command...
  local name=$1 want=$2; shift 2
  local out; out=$("$@" 2>&1) || true
  grep -qF -- "$want" <<<"$out" && ok "$name" || fail "$name" "$out"
}

echo "== build"
xcrun swiftc -O src/app-shifter.swift -o "$T/app-shifter"
S="$T/app-shifter"
/usr/bin/python3 -m json.tool gears.example.json >/dev/null && ok "example settings are valid JSON"

echo "== settings"
expect "example: 8 gears, no problems" "gear R  button 8  Music" "$S" --config gears.example.json --check
"$S" --config gears.example.json --check >/dev/null && ok "example: --check exits 0" || fail "example exit" ""

cat > "$T/mixed.json" <<'J'
{ "device": { "vendor": 1103, "product": "0xB660" },
  "gears": {
    "1": { "name": "Docs", "open": "https://example.com/docs?a=1&b=2" },
    "2": { "open": "~/Downloads" },
    "3": { "name": "Trigger", "open": "hammerspoon://hello", "background": true },
    "4": { "name": "Folder", "open": "/Applications" },
    "5": { "name": "Two words", "open": "System Settings" },
    "6": { "name": "Moved", "open": "Notes", "button": 12 },
    "_note": "ignored"
  } }
J
expect "a link is passed as is" "WOULD gear=1 open https://example.com/docs?a=1&b=2" "$S" --config "$T/mixed.json" --gear 1 --dry-run
expect "~ becomes the home folder" "WOULD gear=2 open $HOME/Downloads" "$S" --config "$T/mixed.json" --gear 2 --dry-run
expect "background opens with -g" "WOULD gear=3 open -g hammerspoon://hello" "$S" --config "$T/mixed.json" --gear 3 --dry-run
expect "a path is opened as a path" "WOULD gear=4 open /Applications" "$S" --config "$T/mixed.json" --gear 4 --dry-run
expect "an app name can have spaces" "WOULD gear=5 open -a System Settings" "$S" --config "$T/mixed.json" --gear 5 --dry-run
expect "a gear can use another button" "gear 6  button 12  Moved" "$S" --config "$T/mixed.json" --check
expect "IDs in decimal or hex" "device:   044f:b660" "$S" --config "$T/mixed.json" --check
expect "a gear with nothing on it" "no gear 7 in the settings" "$S" --config "$T/mixed.json" --gear 7 --dry-run
expect "r and R are the same gear" "no gear R in the settings" "$S" --config "$T/mixed.json" --gear r --dry-run

cat > "$T/bad.json" <<'J'
{ "gears": { "1": { "open": "" }, "2": { "open": "Notes" }, "X": { "open": "Mail" }, "3": { "open": "Mail", "button": 2 } } }
J
expect "empty open is caught" "gear 1: nothing to open" "$S" --config "$T/bad.json" --check
expect "an unknown gear needs a button" "gear X: add \"button\"" "$S" --config "$T/bad.json" --check
expect "two gears on one button are caught" "both use button 2" "$S" --config "$T/bad.json" --check
"$S" --config "$T/bad.json" --check >/dev/null && fail "bad settings should exit 1" "" || ok "bad settings: --check exits 1"
echo '{ not json' > "$T/broken.json"
expect "broken JSON is caught" "isn't valid JSON" "$S" --config "$T/broken.json" --check
expect "a missing file is caught" "can't read" "$S" --config "$T/none.json" --check

echo "== running"
expect "--list works with or without a shifter" "The settings look for" "$S" --config gears.example.json --list
# Run as the login item does (no terminal), waiting for a device that can't exist, with a full log.
echo '{ "device": { "vendor": 1, "product": 1 }, "gears": { "1": { "open": "Notes" } } }' > "$T/nodevice.json"
head -c 600000 /dev/zero | tr '\0' 'x' > "$T/app-shifter.log"
APPSHIFTER_LOG="$T/app-shifter.log" "$S" --config "$T/nodevice.json" </dev/null >/dev/null 2>&1 &
pid=$!; sleep 2; kill $pid 2>/dev/null || true; wait $pid 2>/dev/null || true
size=$(stat -f %z "$T/app-shifter.log")
[ "$size" -lt 1000 ] && grep -q "WAITING for 0001:0001  1:Notes" "$T/app-shifter.log" && ok "logs to its file, starting over past 512 KB ($size bytes)" || fail "log" "$(head -c 300 "$T/app-shifter.log")"

bash -n install.sh uninstall.sh && ok "install scripts parse"
echo "== all $pass passed"
