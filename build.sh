#!/bin/zsh
# Compila MiniClip e crea build/MiniClip.app
set -euo pipefail
cd "$(dirname "$0")"
APP=build/MiniClip.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
swiftc -O -swift-version 5 -target arm64-apple-macos13.0 \
  -framework AppKit -framework Carbon \
  Sources/main.swift -o "$APP/Contents/MacOS/MiniClip"
cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>MiniClip</string>
  <key>CFBundleIdentifier</key><string>local.miniclip</string>
  <key>CFBundleName</key><string>MiniClip</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
EOF
codesign --force --sign - "$APP"
echo "OK: $PWD/$APP"
