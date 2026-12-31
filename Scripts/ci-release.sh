#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

# Local and CI entry point for the signed release assets:
# version check → import signing identity → build and sign → verify
# signature → zip and dmg → re-check the apps inside those assets.
# Does not create a git tag or GitHub release.
# Does not fall back to ad-hoc signing.

cleanup() {
  bash Scripts/cleanup-release-signing.sh || true
}
trap cleanup EXIT

TAG="${1:-${SIRCHR_RELEASE_TAG:-${GITHUB_REF_NAME:-}}}"
if [[ -z "$TAG" ]]; then
  echo "error: release tag is missing. Pass v<version> or set SIRCHR_RELEASE_TAG." >&2
  exit 1
fi

bash Scripts/check-release-version.sh "$TAG" App/Info.plist

if [[ -z "${SIRCHR_EXPECTED_DESIGNATED_REQUIREMENT:-}" ]]; then
  echo "error: SIRCHR_EXPECTED_DESIGNATED_REQUIREMENT is missing." >&2
  exit 1
fi

# Import fails clearly when secrets are missing. Do this before make-app.sh
# so a missing identity cannot fall through to ad-hoc signing.
IMPORT_OUTPUT="$(bash Scripts/import-release-signing.sh)"
printf '%s\n' "$IMPORT_OUTPUT"
ENV_FILE="$(printf '%s\n' "$IMPORT_OUTPUT" | sed -n 's/^SIRCHR_RELEASE_SIGNING_ENV=//p')"
if [[ -z "$ENV_FILE" || ! -f "$ENV_FILE" ]]; then
  echo "error: signing import did not produce an environment file." >&2
  exit 1
fi
# Paths and identity only; no certificate password.
# shellcheck disable=SC1090
source "$ENV_FILE"
export SIRCHR_CODESIGN_IDENTITY SIRCHR_CODESIGN_KEYCHAIN

if [[ -z "${SIRCHR_CODESIGN_IDENTITY:-}" || -z "${SIRCHR_CODESIGN_KEYCHAIN:-}" ]]; then
  echo "error: signing identity or keychain was not set after import." >&2
  exit 1
fi

# Unlock in case the keychain locked between steps.
# unlock-keychain reads the password from stdin when -p is omitted, so
# the runtime keychain password is not placed on argv.
WORKDIR="${SIRCHR_RELEASE_SIGNING_WORKDIR:-}"
if [[ -n "$WORKDIR" && -f "$WORKDIR/keychain.pass" ]]; then
  python3 -c 'import os, sys; os.setsid(); os.execvp(sys.argv[1], sys.argv[1:])' \
    security unlock-keychain "$SIRCHR_CODESIGN_KEYCHAIN" < "$WORKDIR/keychain.pass"
fi

bash Scripts/make-app.sh

bash Scripts/check-release-version.sh "$TAG" dist/sirchr.app/Contents/Info.plist
bash Scripts/verify-release-signature.sh dist/sirchr.app
bash Scripts/make-release.sh

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' dist/sirchr.app/Contents/Info.plist)"
ZIP="dist/sirchr-${VERSION}.zip"
DMG="dist/sirchr-${VERSION}.dmg"
if [[ ! -f "$ZIP" || ! -f "$DMG" ]]; then
  echo "error: expected release assets $ZIP and $DMG" >&2
  exit 1
fi

bash Scripts/verify-release-assets.sh "$VERSION"

echo "Signed release assets are ready:"
echo "  $ZIP"
echo "  $DMG"
