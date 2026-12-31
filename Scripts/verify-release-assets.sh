#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

# After zip and dmg are built, unpack the zip and mount the dmg, then
# re-check the app inside each asset with the same designated requirement
# and codesign --verify --strict --deep. A tampered archive fails here.

VERSION="${1:-}"
if [[ -z "$VERSION" ]]; then
  if [[ -f dist/sirchr.app/Contents/Info.plist ]]; then
    VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' dist/sirchr.app/Contents/Info.plist)"
  fi
fi
if [[ -z "$VERSION" ]]; then
  echo "error: release version is missing." >&2
  exit 1
fi

ZIP="dist/sirchr-${VERSION}.zip"
DMG="dist/sirchr-${VERSION}.dmg"
if [[ ! -f "$ZIP" ]]; then
  echo "error: $ZIP not found." >&2
  exit 1
fi
if [[ ! -f "$DMG" ]]; then
  echo "error: $DMG not found." >&2
  exit 1
fi

WORKDIR="$(mktemp -d "${TMPDIR:-/tmp}/sirchr-release-assets.XXXXXX")"
MOUNT="$WORKDIR/dmg"
UNPACK="$WORKDIR/zip"
mkdir -p "$MOUNT" "$UNPACK"

cleanup() {
  if [[ -d "$MOUNT" ]]; then
    hdiutil detach "$MOUNT" -quiet >/dev/null 2>&1 || hdiutil detach "$MOUNT" -force -quiet >/dev/null 2>&1 || true
  fi
  rm -rf "$WORKDIR"
}
trap cleanup EXIT

echo "Checking app inside $ZIP"
ditto -x -k "$ZIP" "$UNPACK"
ZIP_APP="$UNPACK/sirchr.app"
if [[ ! -d "$ZIP_APP" ]]; then
  echo "error: $ZIP does not contain sirchr.app" >&2
  exit 1
fi
bash Scripts/verify-release-signature.sh "$ZIP_APP"

echo "Checking app inside $DMG"
hdiutil attach -nobrowse -readonly -mountpoint "$MOUNT" "$DMG" >/dev/null
DMG_APP="$MOUNT/sirchr.app"
if [[ ! -d "$DMG_APP" ]]; then
  echo "error: $DMG does not contain sirchr.app" >&2
  exit 1
fi
bash Scripts/verify-release-signature.sh "$DMG_APP"

echo "Packaged zip and dmg apps match the expected signature."
