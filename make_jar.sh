#!/bin/bash
# Build "Marble Jar.app" and install it in ~/Applications. Run from anywhere. --no-install only builds it in build/.
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release --product MarbleJar
APP="build/Marble Jar.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/MarbleJar "$APP/Contents/MacOS/MarbleJar"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Marble Jar</string>
  <key>CFBundleIdentifier</key><string>io.github.barrynauta.marblejar</string>
  <key>CFBundleExecutable</key><string>MarbleJar</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
# signed as make_app.sh does it
ID="${SIGN_IDENTITY:-Barry Local Code Signing}"
if security find-identity -p codesigning | grep -q "\"$ID\""; then SIGN="$ID"; else SIGN="-"; fi
codesign --force --sign "$SIGN" "$APP" >/dev/null 2>&1
echo "Built $APP"
if [ "${1:-}" = "--no-install" ]; then exit 0; fi
mkdir -p ~/Applications
pkill -x MarbleJar 2>/dev/null || true
rm -rf ~/Applications/"Marble Jar.app"
cp -R "$APP" ~/Applications/
open ~/Applications/"Marble Jar.app"
echo "Installed and started ~/Applications/Marble Jar.app"
