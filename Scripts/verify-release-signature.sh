#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

# Verify a signed release app. The designated requirement must match
# SIRCHR_EXPECTED_DESIGNATED_REQUIREMENT after whitespace normalization,
# and codesign --verify --strict --deep must succeed. Ad-hoc signatures
# fail this check.

APP="${1:-dist/sirchr.app}"
EXPECTED="${SIRCHR_EXPECTED_DESIGNATED_REQUIREMENT:-}"

normalize_requirement() {
  # Trim leading/trailing whitespace and collapse internal runs to one space.
  printf '%s' "$1" | awk '{$1=$1; print}'
}

if [[ -z "$EXPECTED" ]]; then
  echo "error: SIRCHR_EXPECTED_DESIGNATED_REQUIREMENT is missing." >&2
  exit 1
fi

if [[ ! -d "$APP" ]]; then
  echo "error: app bundle not found: $APP" >&2
  exit 1
fi

if ! codesign --verify --strict --deep "$APP"; then
  echo "error: codesign --verify --strict --deep failed for $APP" >&2
  exit 1
fi

# codesign -d -r- writes the requirement to stderr.
REQUIREMENT_DUMP="$(codesign -d -r- "$APP" 2>&1)"
ACTUAL="$(printf '%s\n' "$REQUIREMENT_DUMP" | sed -n 's/^designated => //p')"

if [[ -z "$ACTUAL" ]]; then
  echo "error: could not read the designated requirement of $APP" >&2
  printf '%s\n' "$REQUIREMENT_DUMP" >&2
  exit 1
fi

NORMALIZED_EXPECTED="$(normalize_requirement "$EXPECTED")"
NORMALIZED_ACTUAL="$(normalize_requirement "$ACTUAL")"

if [[ "$NORMALIZED_ACTUAL" != "$NORMALIZED_EXPECTED" ]]; then
  echo "error: designated requirement mismatch; refusing to release." >&2
  echo "expected: $NORMALIZED_EXPECTED" >&2
  echo "actual:   $NORMALIZED_ACTUAL" >&2
  exit 1
fi

echo "Signature verified."
echo "Designated requirement: $NORMALIZED_ACTUAL"
