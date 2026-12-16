#!/bin/zsh
# Builds build/Monitor Dock Brightness.app (ad-hoc signed). Usage: scripts/build.sh [debug|release]
set -euo pipefail
cd "${0:A:h:h}"
configuration="${1:-debug}"
app="$PWD/build/Monitor Dock Brightness.app"

xcrun swift build -c "$configuration" --product MonitorDockBrightness
xcrun swift build -c "$configuration" --product monitor-dock-brightness
bin="$(xcrun swift build -c "$configuration" --show-bin-path)"

mkdir -p build
if [[ ! -f build/AppIcon.icns || scripts/draw-icon.swift -nt build/AppIcon.icns ]] && [[ -f scripts/draw-icon.swift ]]; then
    rm -rf build/AppIcon.iconset
    xcrun swift scripts/draw-icon.swift build/AppIcon.iconset
    iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
fi

# Assemble in a staging folder so a running copy is never modified mid-build.
stage="$(mktemp -d "$PWD/build/.stage-XXXXXX")"
trap 'rm -rf "$stage"' EXIT
staged="$stage/Monitor Dock Brightness.app"
mkdir -p "$staged/Contents/MacOS" "$staged/Contents/Resources"
cp "$bin/MonitorDockBrightness" "$staged/Contents/MacOS/"
cp "$bin/monitor-dock-brightness" "$staged/Contents/MacOS/"
cp Resources/Info.plist "$staged/Contents/Info.plist"
[[ -f build/AppIcon.icns ]] && cp build/AppIcon.icns "$staged/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$staged/Contents/MacOS/monitor-dock-brightness"
codesign --force --sign - "$staged"
codesign --verify --strict "$staged"
rm -rf "$app"
mv "$staged" "$app"
echo "$app"
