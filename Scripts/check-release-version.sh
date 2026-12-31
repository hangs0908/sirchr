#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

# Fail unless the git tag (v1.1) matches CFBundleShortVersionString (1.1).
# Usage: bash Scripts/check-release-version.sh [tag] [Info.plist]
# Tag defaults to SIRCHR_RELEASE_TAG, then GITHUB_REF_NAME.

TAG="${1:-${SIRCHR_RELEASE_TAG:-${GITHUB_REF_NAME:-}}}"
PLIST="${2:-App/Info.plist}"

if [[ -z "$TAG" ]]; then
  echo "error: release tag is missing. Pass v<version> or set SIRCHR_RELEASE_TAG." >&2
  exit 1
fi

if [[ "$TAG" != v* ]]; then
  echo "error: release tag '$TAG' must start with 'v'." >&2
  exit 1
fi

TAG_VERSION="${TAG#v}"
if [[ -z "$TAG_VERSION" ]]; then
  echo "error: release tag '$TAG' has an empty version." >&2
  exit 1
fi

if [[ ! -f "$PLIST" ]]; then
  echo "error: Info.plist not found: $PLIST" >&2
  exit 1
fi

BUNDLE_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$PLIST")"
if [[ -z "$BUNDLE_VERSION" ]]; then
  echo "error: CFBundleShortVersionString is missing in $PLIST" >&2
  exit 1
fi

if [[ "$TAG_VERSION" != "$BUNDLE_VERSION" ]]; then
  echo "error: tag $TAG (version $TAG_VERSION) does not match CFBundleShortVersionString $BUNDLE_VERSION" >&2
  exit 1
fi

echo "Release version $BUNDLE_VERSION matches tag $TAG"
