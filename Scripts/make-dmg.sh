#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

# Package an already built and signed sirchr.app into a compressed read-only
# DMG. This script does not build, sign, or re-sign the app.

APP="${1:-dist/sirchr.app}"
if [[ ! -d "$APP" ]]; then
  echo "error: app bundle not found: $APP" >&2
  echo "usage: bash Scripts/make-dmg.sh [path/to/sirchr.app] [output.dmg]" >&2
  exit 1
fi

APP="$(cd "$(dirname "$APP")" && pwd)/$(basename "$APP")"
INFO="$APP/Contents/Info.plist"
if [[ ! -f "$INFO" ]]; then
  echo "error: Info.plist not found in $APP" >&2
  exit 1
fi

if ! codesign --verify "$APP" >/dev/null 2>&1; then
  echo "error: $APP is not signed. Build and sign it with Scripts/make-app.sh first." >&2
  exit 1
fi

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$INFO")"
if [[ -z "$VERSION" ]]; then
  echo "error: CFBundleShortVersionString is missing in $INFO" >&2
  exit 1
fi

OUT="${2:-dist/sirchr-${VERSION}.dmg}"
mkdir -p "$(dirname "$OUT")"
OUT="$(cd "$(dirname "$OUT")" && pwd)/$(basename "$OUT")"

STAGE="$(mktemp -d "${TMPDIR:-/tmp}/sirchr-dmg.XXXXXX")"
cleanup() {
  rm -rf "$STAGE"
}
trap cleanup EXIT

# ditto keeps the existing code signature. Do not codesign here.
ditto "$APP" "$STAGE/sirchr.app"
ln -s /Applications "$STAGE/Applications"

rm -f "$OUT"
hdiutil create \
  -volname "sirchr" \
  -srcfolder "$STAGE" \
  -ov \
  -format UDZO \
  -fs HFS+ \
  "$OUT"

echo "Built $OUT"
