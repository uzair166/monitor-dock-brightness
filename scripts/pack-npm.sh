#!/bin/zsh
# Copies the notarized release zip into the npm package and pins its digest. Run after scripts/release.sh.
set -euo pipefail
cd "${0:A:h:h}"
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
zip="build/release/MonitorDockBrightness-$version.zip"
[[ -f "$zip" ]] || { echo "missing $zip; run scripts/release.sh first"; exit 1; }
rm -rf npm/vendor && mkdir -p npm/vendor
cp "$zip" npm/vendor/
printf '{\n  "version": "%s",\n  "zip": "%s",\n  "sha256": "%s"\n}\n' "$version" "${zip:t}" "$(shasum -a 256 "$zip" | awk '{print $1}')" > npm/release.json
cp README.md npm/README.md
sed -i '' "s/\"version\": \"[^\"]*\"/\"version\": \"$version\"/" npm/package.json
(cd npm && npm test >/dev/null && npm pack --dry-run 2>&1 | tail -4)
