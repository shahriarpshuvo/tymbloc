#!/bin/zsh
set -euo pipefail
cd "${0:A:h}/.."
app=build/Tymbloc.app
swift build -c release
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
bin="$(swift build -c release --show-bin-path)"
cp "$bin/Tymbloc" "$app/Contents/MacOS/Tymbloc"
for bundle in "$bin"/*.bundle(N); do ditto "$bundle" "$app/Contents/Resources/${bundle:t}"; done
swift scripts/icon.swift build/icon.iconset
iconutil -c icns build/icon.iconset -o "$app/Contents/Resources/icon.icns"
cat > "$app/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>dev.shuvo.tymbloc</string>
  <key>CFBundleName</key><string>Tymbloc</string>
  <key>CFBundleExecutable</key><string>Tymbloc</string>
  <key>CFBundleIconFile</key><string>icon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0.0</string>
  <key>CFBundleVersion</key><string>7</string>
  <key>NSMicrophoneUsageDescription</key><string>Tymbloc records voice notes for your journal.</string>
  <key>NSCalendarsFullAccessUsageDescription</key><string>Tymbloc shows your calendar events beside your time blocks.</string>
  <key>NSAppleEventsUsageDescription</key><string>Tymbloc plays your Spotify playlists while you focus.</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
P
codesign --force --sign - "$app"
if [[ "${1:-}" == "install" ]]; then
  osascript -e 'if application id "dev.shuvo.tymbloc" is running then tell application id "dev.shuvo.tymbloc" to quit' 2>/dev/null || true
  sleep 1
  rm -rf /Applications/Tymbloc.app
  ditto "$app" /Applications/Tymbloc.app
  open /Applications/Tymbloc.app
fi
echo "Built $app"
