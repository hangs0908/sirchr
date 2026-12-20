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

# TCC stores the designated requirement of the signed app. Ad-hoc signatures
# use the cdhash, which changes whenever the bundle contents change, so a
# rebuilt sirchr.app loses Accessibility. A certificate identity keeps the
# requirement on the bundle id and the leaf certificate instead.
DEFAULT_IDENTITY="Neat Local Development"
REQUESTED_IDENTITY="${SIRCHR_CODESIGN_IDENTITY:-$DEFAULT_IDENTITY}"

identity_present() {
  local needle="$1"
  local listing
  listing="$(security find-identity -p codesigning 2>/dev/null || true)"
  if [[ "$needle" =~ ^[0-9A-Fa-f]{40}$ ]]; then
    printf '%s\n' "$listing" | grep -qi -- "$needle"
  else
    printf '%s\n' "$listing" | grep -F -- "\"$needle\"" >/dev/null
  fi
}

sign_app() {
  local identity="$1"
  local -a args=(--force --deep --sign "$identity" --identifier com.sirchr.app)
  if [[ -n "${SIRCHR_CODESIGN_KEYCHAIN:-}" ]]; then
    args+=(--keychain "$SIRCHR_CODESIGN_KEYCHAIN")
  fi
  codesign "${args[@]}" "$APP"
}

if identity_present "$REQUESTED_IDENTITY"; then
  echo "Signing with identity: $REQUESTED_IDENTITY"
  sign_app "$REQUESTED_IDENTITY"
elif [[ -n "${SIRCHR_CODESIGN_IDENTITY:-}" ]]; then
  echo "error: code signing identity '$SIRCHR_CODESIGN_IDENTITY' was requested but not found" >&2
  exit 1
else
  echo "Code signing identity '$DEFAULT_IDENTITY' not found; signing ad-hoc."
  echo "Ad-hoc signatures tie the designated requirement to the cdhash, so Accessibility permission will not survive a rebuild."
  sign_app "-"
fi

echo "Built $APP"
echo "Designated requirement:"
codesign -d -r- "$APP"
