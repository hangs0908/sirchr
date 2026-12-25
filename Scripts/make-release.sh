#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

# Package an already built and signed dist/sirchr.app into the two release
# assets: sirchr-<version>.zip for Homebrew and the in-app updater, and
# sirchr-<version>.dmg for drag-and-drop install. This script does not
# build, sign, or re-sign the app.

APP="dist/sirchr.app"
if [[ ! -d "$APP" ]]; then
  echo "error: $APP not found. Build and sign it with Scripts/make-app.sh first." >&2
  exit 1
fi

if ! codesign --verify "$APP" >/dev/null 2>&1; then
  echo "error: $APP is not signed. Build and sign it with Scripts/make-app.sh first." >&2
  exit 1
fi

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
if [[ -z "$VERSION" ]]; then
  echo "error: CFBundleShortVersionString is missing in $APP/Contents/Info.plist" >&2
  exit 1
fi

ZIP="dist/sirchr-${VERSION}.zip"
DMG="dist/sirchr-${VERSION}.dmg"

rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"
bash Scripts/make-dmg.sh "$APP" "$DMG"

echo "Release assets:"
echo "  $ZIP"
echo "  $DMG"
