#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
BIN=".build/release/sirchr"
APP="dist/sirchr.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/sirchr"
cp "App/Info.plist" "$APP/Contents/Info.plist"
cp "AppIcon/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
cp "App/MenuBarIcon.png" "$APP/Contents/Resources/MenuBarIcon.png"
cp "App/MenuBarIcon18.png" "$APP/Contents/Resources/MenuBarIcon18.png"
codesign --force --deep --sign - "$APP"
echo "Built $APP"
