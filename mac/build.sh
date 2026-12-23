#!/bin/bash
# Builds Clawd on your Mac, tests him, puts him in ~/Applications and starts him.
# Add --dmg <file> to make a .dmg to share instead of installing.
set -euo pipefail
cd "$(dirname "$0")"

if [ "$(uname)" != "Darwin" ]; then echo "This only works on a Mac."; exit 1; fi
if ! xcode-select -p >/dev/null 2>&1; then
  echo "Your Mac needs Apple's free command line tools first. Run this, click Install,"
  echo "and when it has finished run this script again:"
  echo
  echo "  xcode-select --install"
  exit 1
fi

out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT
app="$out/Clawd.app"
mkdir -p "$app/Contents/MacOS"
echo "Building..."
# One app for both Apple and Intel Macs.
for chip in arm64 x86_64; do
  xcrun swiftc -O -swift-version 5 -parse-as-library -target "$chip-apple-macos11.0" -o "$out/$chip" Clawd.swift
done
xcrun lipo -create "$out/arm64" "$out/x86_64" -output "$app/Contents/MacOS/Clawd"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Clawd</string>
  <key>CFBundleExecutable</key><string>Clawd</string>
  <key>CFBundleIdentifier</key><string>local.clawd.pet</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>11.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$app"
echo "Testing..."
"$app/Contents/MacOS/Clawd" --self-test
if [ "${1:-}" = "--dmg" ]; then
  mkdir "$out/disk"
  mv "$app" "$out/disk/"
  ln -s /Applications "$out/disk/Applications"
  hdiutil create -volname Clawd -srcfolder "$out/disk" -format UDZO -ov "${2:?Say where to put the .dmg}"
  exit 0
fi

home="$HOME/Applications/Clawd.app"
if pgrep -xU "$(id -u)" Clawd >/dev/null; then
  echo "Clawd is running. Right-click him, choose Quit, then run this again."
  exit 1
fi
if [ -e "$home" ] && [ "$(defaults read "$home/Contents/Info" CFBundleIdentifier 2>/dev/null)" != "local.clawd.pet" ]; then
  echo "There is already a different app at $home, so nothing was installed."
  exit 1
fi
mkdir -p "$HOME/Applications"
rm -rf "$home"
mv "$app" "$home"
open "$home"
echo "Done. Clawd is on your screen, and in the menu bar as \"Clawd\"."
