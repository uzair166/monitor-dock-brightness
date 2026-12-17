#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
plist_version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
code_version="$(sed -n 's/.*version = "\(.*\)".*/\1/p' Sources/BrightnessKit/BuildInfo.swift)"
[[ "$plist_version" == "$code_version" ]] || { echo "version mismatch: Info.plist $plist_version, BuildInfo $code_version"; exit 1; }
xcrun swift build -Xswiftc -warnings-as-errors
xcrun swift test -Xswiftc -warnings-as-errors 2>&1 | tail -n 25
echo "check: all deterministic checks passed"
