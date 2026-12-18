#!/bin/zsh
# Clicks the app's menu bar icon like a person would, then saves a screenshot of the popover window.
# Usage: scripts/ui/open-popover.sh <output.png>
set -euo pipefail
here="${0:A:h}"
out="$1"
pid="$(pgrep -x MonitorDockBrightness)"
read -r x y w h <<< "$(osascript -e 'tell application "System Events" to tell process "MonitorDockBrightness" to get {position, size} of (first menu bar item of last menu bar whose description is "Monitor Dock Brightness")' | tr -d ',')"
# Never click unless the icon was actually found: an empty lookup would otherwise click at (0, 0).
[[ "$x" =~ ^-?[0-9]+$ && "$y" =~ ^-?[0-9]+$ && "${w:-0}" -gt 0 && "${h:-0}" -gt 0 ]] || { echo "menu bar icon not found; not clicking"; exit 1; }
xcrun swift "$here/click.swift" $((x + w / 2)) $((y + h / 2))
sleep 0.8
window="$(xcrun swift "$here/windows.swift" "$pid" | awk '$2 == 300 || ($2 > 250 && $2 < 360) {print $1; exit}')"
[[ -n "$window" ]] || { echo "popover did not open"; xcrun swift "$here/windows.swift" "$pid"; exit 1; }
screencapture -x -o -l "$window" "$out"
echo "popover window $window saved to $out"
