#!/bin/zsh
# Builds, Developer ID signs and notarizes the app through Xcode's signed-in account, then zips it.
# Usage: scripts/release.sh            (needs Xcode signed in to the team; prints the zip path and SHA-256)
set -euo pipefail
cd "${0:A:h:h}"
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
build_number="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' Resources/Info.plist)"
bundle_id="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' Resources/Info.plist)"
# Developer ID export needs a paid membership; only paid teams have Apple Distribution certificates. The team is
# the certificate's OU (the bracketed code in a Development certificate's name is a personal ID, not the team),
# and the archive is signed with a development identity whose certificate has the same OU.
cert_team() { security find-certificate -a -Z -p -c "$1" 2>/dev/null | awk -v h="$2" '
    /^SHA-1 hash:/ { keep = ($3 == h) } keep { print } /END CERTIFICATE/ { if (keep) exit }' \
    | openssl x509 -noout -subject -nameopt multiline 2>/dev/null | awk -F' = ' '/organizationalUnitName/ {print $2; exit}'; }
valid="$(security find-identity -v -p codesigning | grep -v REVOKED)"
team="${TEAM_ID:-}"
if [[ -z "$team" ]]; then
    hash="$(echo "$valid" | awk '/"Apple Distribution/ {print $2; exit}')"
    [[ -n "$hash" ]] && team="$(cert_team "Apple Distribution" "$hash")"
fi
identity=""
for hash in $(echo "$valid" | awk '/"Apple Development/ {print $2}'); do
    [[ "$(cert_team "Apple Development" "$hash")" == "$team" ]] && { identity="$hash"; break; }
done
[[ -n "$identity" && -n "$team" ]] || { echo "no Apple Development identity/team found"; exit 1; }

out="$PWD/build/release"
rm -rf "$out"
mkdir -p "$out"
SIGN_IDENTITY="$identity" scripts/build.sh release >/dev/null

archive="$out/MonitorDockBrightness.xcarchive"
mkdir -p "$archive/Products/Applications"
cp -R "build/Monitor Dock Brightness.app" "$archive/Products/Applications/"
cat > "$archive/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>ArchiveVersion</key><integer>2</integer>
  <key>CreationDate</key><date>$(date -u +%Y-%m-%dT%H:%M:%SZ)</date>
  <key>Name</key><string>MonitorDockBrightness</string>
  <key>SchemeName</key><string>MonitorDockBrightness</string>
  <key>ApplicationProperties</key><dict>
    <key>ApplicationPath</key><string>Applications/Monitor Dock Brightness.app</string>
    <key>CFBundleIdentifier</key><string>$bundle_id</string>
    <key>CFBundleShortVersionString</key><string>$version</string>
    <key>CFBundleVersion</key><string>$build_number</string>
    <key>SigningIdentity</key><string>Apple Development</string>
    <key>Team</key><string>$team</string>
    <key>Architectures</key><array><string>arm64</string></array>
  </dict>
</dict></plist>
PLIST
cat > "$out/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>developer-id</string>
  <key>destination</key><string>upload</string>
  <key>signingStyle</key><string>automatic</string>
  <key>teamID</key><string>$team</string>
</dict></plist>
PLIST

xcodebuild -exportArchive -archivePath "$archive" -exportOptionsPlist "$out/ExportOptions.plist" \
    -exportPath "$out/upload" -allowProvisioningUpdates > "$out/upload.log" 2>&1 || { tail -20 "$out/upload.log"; exit 1; }
echo "submitted for notarization; waiting for Apple…"
for attempt in {1..60}; do
    if xcodebuild -exportNotarizedApp -archivePath "$archive" -exportPath "$out/notarized" > "$out/notarized.log" 2>&1; then
        break
    fi
    sleep 20
done
app="$out/notarized/Monitor Dock Brightness.app"
[[ -d "$app" ]] || { tail -20 "$out/notarized.log"; exit 1; }

xcrun stapler validate "$app"
codesign --verify --deep --strict "$app"
spctl --assess --type execute --verbose=2 "$app"

zip="$out/MonitorDockBrightness-$version.zip"
ditto -c -k --sequesterRsrc --keepParent "$app" "$zip"
echo "$zip"
shasum -a 256 "$zip"
