#!/bin/bash
# Build Stint.app and install it in ~/Applications, with the `stint` command linked into ~/.local/bin.
# Run from anywhere. --no-install only builds build/Stint.app.
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release
APP=build/Stint.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/StintApp "$APP/Contents/MacOS/StintApp"
cp .build/release/stint "$APP/Contents/MacOS/stint"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Stint</string>
  <key>CFBundleIdentifier</key><string>io.github.barrynauta.stint</string>
  <key>CFBundleExecutable</key><string>StintApp</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>CFBundleURLTypes</key>
  <array>
    <dict>
      <key>CFBundleURLName</key><string>io.github.barrynauta.stint</string>
      <key>CFBundleURLSchemes</key><array><string>stint</string></array>
    </dict>
  </array>
</dict>
</plist>
PLIST
# Sign with a local certificate if there is one ("Barry Local Code Signing" in the login keychain, or set
# SIGN_IDENTITY), as Focus Board does: macOS ties permissions to the signature, and an ad hoc signature
# changes with every build. Without the certificate: ad hoc.
ID="${SIGN_IDENTITY:-Barry Local Code Signing}"
if security find-identity -p codesigning | grep -q "\"$ID\""; then
  codesign --force --sign "$ID" "$APP/Contents/MacOS/stint" >/dev/null
  codesign --force --sign "$ID" "$APP" >/dev/null
else
  codesign --force --sign - "$APP/Contents/MacOS/stint" >/dev/null 2>&1 || true
  codesign --force --sign - "$APP" >/dev/null 2>&1 || true
fi
echo "Built $APP"
if [ "${1:-}" = "--no-install" ]; then exit 0; fi
mkdir -p ~/Applications ~/.local/bin
# stop a running copy before replacing it, and start the new one afterwards
was_running=0; pgrep -x StintApp >/dev/null && was_running=1
pkill -x StintApp 2>/dev/null || true
rm -rf ~/Applications/Stint.app
cp -R "$APP" ~/Applications/
ln -sf ~/Applications/Stint.app/Contents/MacOS/stint ~/.local/bin/stint
echo "Installed ~/Applications/Stint.app and ~/.local/bin/stint"
case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) echo "note: ~/.local/bin is not on your PATH";; esac
# register the stint:// links with Launch Services
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f ~/Applications/Stint.app || true
if [ $was_running = 1 ]; then open ~/Applications/Stint.app && echo "Restarted Stint"; fi
