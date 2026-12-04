#!/bin/zsh
set -e
cd "${0:A:h}"
app=~/Applications/"Screen Annotate.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
swiftc -O main.swift -o "$app/Contents/MacOS/ScreenAnnotate"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Screen Annotate</string>
  <key>CFBundleIdentifier</key><string>local.screenannotate</string>
  <key>CFBundleExecutable</key><string>ScreenAnnotate</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign - "$app"
