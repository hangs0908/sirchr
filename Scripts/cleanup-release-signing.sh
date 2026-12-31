#!/bin/bash
set -euo pipefail

# Delete the temporary release signing keychain and restore the user
# keychain search list. Safe to run more than once.

STATE_FILE="${SIRCHR_RELEASE_SIGNING_STATE:-${TMPDIR:-/tmp}/sirchr-release-signing.state}"

if [[ ! -f "$STATE_FILE" ]]; then
  echo "No temporary release signing keychain to clean up."
  exit 0
fi

WORKDIR=""
KEYCHAIN=""
ORIGINAL_KEYCHAINS_FILE=""
# The state file is written by import-release-signing.sh and contains paths only.
# shellcheck disable=SC1090
source "$STATE_FILE"

if [[ -n "${ORIGINAL_KEYCHAINS_FILE:-}" && -f "$ORIGINAL_KEYCHAINS_FILE" ]]; then
  KEYCHAIN_ARGS=()
  while IFS= read -r existing; do
    if [[ -n "$existing" ]]; then
      KEYCHAIN_ARGS+=("$existing")
    fi
  done < "$ORIGINAL_KEYCHAINS_FILE"
  if [[ "${#KEYCHAIN_ARGS[@]}" -gt 0 ]]; then
    security list-keychains -d user -s "${KEYCHAIN_ARGS[@]}" || true
  fi
fi

if [[ -n "${KEYCHAIN:-}" ]]; then
  security delete-keychain "$KEYCHAIN" >/dev/null 2>&1 || true
fi

if [[ -n "${WORKDIR:-}" && -d "$WORKDIR" ]]; then
  rm -rf "$WORKDIR"
fi

rm -f "$STATE_FILE"
echo "Removed the temporary release signing keychain."
