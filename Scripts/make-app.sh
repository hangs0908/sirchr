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

if [[ -n "${SIRCHR_SHORT_VERSION:-}" ]]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${SIRCHR_SHORT_VERSION}" "$APP/Contents/Info.plist"
fi

# TCC stores the designated requirement of the signed app. Ad-hoc signatures
# use the cdhash, which changes whenever the bundle contents change, so a
# rebuilt sirchr.app loses Accessibility. A certificate identity keeps the
# requirement on the bundle id and the leaf certificate instead.
# Local development stays on "Neat Local Development" so the MacBook
# requirement does not change. Distribution signing is opt-in through
# SIRCHR_CODESIGN_IDENTITY and uses Developer ID Application plus the
# hardened runtime. Certificates, private keys, passwords, and Apple
# account details stay out of this script, the repository, and CI.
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

identity_listing_line() {
  local needle="$1"
  local listing
  listing="$(security find-identity -p codesigning 2>/dev/null || true)"
  if [[ "$needle" =~ ^[0-9A-Fa-f]{40}$ ]]; then
    printf '%s\n' "$listing" | grep -i -- "$needle" | head -n 1 || true
  else
    printf '%s\n' "$listing" | grep -F -- "\"$needle\"" | head -n 1 || true
  fi
}

is_developer_id_application() {
  local identity="$1"
  local line
  if [[ "$identity" == Developer\ ID\ Application:* ]]; then
    return 0
  fi
  line="$(identity_listing_line "$identity")"
  [[ "$line" == *"Developer ID Application"* ]]
}

sign_item() {
  local identity="$1"
  local target="$2"
  local identifier="${3:-}"
  local -a args=(--force --sign "$identity")
  if [[ -n "$identifier" ]]; then
    args+=(--identifier "$identifier")
  fi
  if [[ "$identity" != "-" ]] && is_developer_id_application "$identity"; then
    args+=(--options runtime --timestamp)
  fi
  if [[ -n "${SIRCHR_CODESIGN_KEYCHAIN:-}" ]]; then
    args+=(--keychain "$SIRCHR_CODESIGN_KEYCHAIN")
  fi
  codesign "${args[@]}" "$target"
}

sign_app() {
  local identity="$1"
  # Sign nested code first, then the bundle. --deep is not used.
  sign_item "$identity" "$APP/Contents/MacOS/sirchr"
  sign_item "$identity" "$APP" "com.sirchr.app"
}

if identity_present "$REQUESTED_IDENTITY"; then
  echo "Signing with identity: $REQUESTED_IDENTITY"
  if is_developer_id_application "$REQUESTED_IDENTITY"; then
    echo "Using Developer ID Application with hardened runtime."
  fi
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
