#!/bin/bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR/.."

# Import the release signing identity from SIRCHR_SIGNING_P12_BASE64 and
# SIRCHR_SIGNING_P12_PASSWORD into a temporary keychain. Sets
# SIRCHR_CODESIGN_IDENTITY and SIRCHR_CODESIGN_KEYCHAIN for Scripts/make-app.sh.
# Does not fall back to ad-hoc signing. Never prints secret values.

if [[ -z "${SIRCHR_SIGNING_P12_BASE64:-}" ]]; then
  echo "error: SIRCHR_SIGNING_P12_BASE64 is missing. Refusing to sign a release." >&2
  exit 1
fi
if [[ -z "${SIRCHR_SIGNING_P12_PASSWORD:-}" ]]; then
  echo "error: SIRCHR_SIGNING_P12_PASSWORD is missing. Refusing to sign a release." >&2
  exit 1
fi

if [[ -n "${GITHUB_ACTIONS:-}" ]]; then
  echo "::add-mask::${SIRCHR_SIGNING_P12_PASSWORD}"
  echo "::add-mask::${SIRCHR_SIGNING_P12_BASE64}"
fi

decode_base64() {
  if printf '' | base64 -D >/dev/null 2>&1; then
    base64 -D
  else
    base64 --decode
  fi
}

# security create-keychain, unlock-keychain, import, and
# set-key-partition-list read a password from stdin when -p / -P / -k
# is omitted. They do not treat "-" as stdin, and the help text marks
# the argv password flags as insecure. Feed the password on stdin and
# start a new session so a local TTY cannot take over the prompt.
# The keychain password is a runtime random value, separate from the
# p12 password, so the repository secret is not reused as the keychain
# password.
security_with_password() {
  local password="$1"
  shift
  # Pass the password as an argument to this function only. Do not put it
  # on the security argv. A trailing newline is required; command
  # substitution would strip it, so the pipe is built here.
  printf '%s\n' "$password" | python3 -c 'import os, sys; os.setsid(); os.execvp(sys.argv[1], sys.argv[1:])' "$@"
}

security_with_password_twice() {
  local password="$1"
  shift
  printf '%s\n%s\n' "$password" "$password" | python3 -c 'import os, sys; os.setsid(); os.execvp(sys.argv[1], sys.argv[1:])' "$@"
}

STATE_FILE="${SIRCHR_RELEASE_SIGNING_STATE:-${TMPDIR:-/tmp}/sirchr-release-signing.state}"
WORKDIR="$(mktemp -d "${TMPDIR:-/tmp}/sirchr-release-signing.XXXXXX")"
chmod 700 "$WORKDIR"
KEYCHAIN="$WORKDIR/signing.keychain-db"
P12_PATH="$WORKDIR/signing.p12"
KEYCHAIN_PASSWORD="$(openssl rand -base64 32 | tr -d '\n')"

# Record cleanup state before mutating the keychain search list.
ORIGINAL_KEYCHAINS_FILE="$WORKDIR/original-keychains.txt"
security list-keychains -d user | sed -e 's/^[[:space:]]*"//' -e 's/"$//' > "$ORIGINAL_KEYCHAINS_FILE"

{
  printf 'WORKDIR=%q\n' "$WORKDIR"
  printf 'KEYCHAIN=%q\n' "$KEYCHAIN"
  printf 'ORIGINAL_KEYCHAINS_FILE=%q\n' "$ORIGINAL_KEYCHAINS_FILE"
} > "$STATE_FILE"
chmod 600 "$STATE_FILE"

if [[ -n "${GITHUB_ENV:-}" ]]; then
  {
    echo "SIRCHR_CODESIGN_KEYCHAIN=$KEYCHAIN"
    echo "SIRCHR_RELEASE_SIGNING_STATE=$STATE_FILE"
  } >> "$GITHUB_ENV"
fi

cleanup_on_import_failure() {
  local status=$?
  if [[ "$status" -ne 0 ]]; then
    bash "$SCRIPT_DIR/cleanup-release-signing.sh" || true
  fi
}
trap cleanup_on_import_failure EXIT

# Strip whitespace/newlines that secret stores sometimes insert.
printf '%s' "$SIRCHR_SIGNING_P12_BASE64" | tr -d ' \t\r\n' | decode_base64 > "$P12_PATH"
chmod 600 "$P12_PATH"
if [[ ! -s "$P12_PATH" ]]; then
  echo "error: SIRCHR_SIGNING_P12_BASE64 did not decode to a PKCS#12 file." >&2
  exit 1
fi

security_with_password_twice "$KEYCHAIN_PASSWORD" \
  security create-keychain "$KEYCHAIN"
security set-keychain-settings -lut 21600 "$KEYCHAIN"
security_with_password "$KEYCHAIN_PASSWORD" \
  security unlock-keychain "$KEYCHAIN"

# -f pkcs12 is required for import to read the p12 password from stdin.
# Without it, security ignores the pipe and waits on a GUI prompt.
if ! security_with_password "$SIRCHR_SIGNING_P12_PASSWORD" \
  security import "$P12_PATH" -k "$KEYCHAIN" -f pkcs12 -T /usr/bin/codesign -T /usr/bin/security; then
  echo "error: failed to import the signing certificate into the temporary keychain." >&2
  exit 1
fi

# Allow codesign to use the imported key without a UI prompt.
security_with_password "$KEYCHAIN_PASSWORD" \
  security set-key-partition-list -S apple-tool:,apple:,codesign: -s "$KEYCHAIN" >/dev/null

# make-app.sh looks up identities on the user search list, so the temp
# keychain must be on that list. codesign also receives --keychain.
# bash 3.2 has no mapfile.
KEYCHAIN_ARGS=("$KEYCHAIN")
while IFS= read -r existing; do
  if [[ -n "$existing" && "$existing" != "$KEYCHAIN" ]]; then
    KEYCHAIN_ARGS+=("$existing")
  fi
done < "$ORIGINAL_KEYCHAINS_FILE"
security list-keychains -d user -s "${KEYCHAIN_ARGS[@]}"
security_with_password "$KEYCHAIN_PASSWORD" \
  security unlock-keychain "$KEYCHAIN"

IDENTITY_LISTING="$(security find-identity -p codesigning "$KEYCHAIN")"
IDENTITY_COUNT="$(printf '%s\n' "$IDENTITY_LISTING" | awk '/^[[:space:]]*[0-9]+\)/ { count++ } END { print count+0 }')"
if [[ "${IDENTITY_COUNT:-0}" -eq 0 ]]; then
  echo "error: no code signing identity found in the temporary keychain after import." >&2
  exit 1
fi

IDENTITY="${SIRCHR_CODESIGN_IDENTITY:-}"
if [[ -z "$IDENTITY" ]]; then
  if [[ "$IDENTITY_COUNT" -ne 1 ]]; then
    echo "error: temporary keychain contains $IDENTITY_COUNT identities; set SIRCHR_CODESIGN_IDENTITY." >&2
    exit 1
  fi
  IDENTITY="$(printf '%s\n' "$IDENTITY_LISTING" | awk '/^[[:space:]]*[0-9]+\)/ { print $2; exit }')"
fi

if [[ -z "$IDENTITY" ]]; then
  echo "error: could not determine the code signing identity." >&2
  exit 1
fi

# Confirm the requested identity is actually in the temp keychain.
if [[ "$IDENTITY" =~ ^[0-9A-Fa-f]{40}$ ]]; then
  if ! printf '%s\n' "$IDENTITY_LISTING" | grep -i -- "$IDENTITY" >/dev/null; then
    echo "error: code signing identity '$IDENTITY' was not found in the temporary keychain." >&2
    exit 1
  fi
else
  if ! printf '%s\n' "$IDENTITY_LISTING" | grep -F -- "\"$IDENTITY\"" >/dev/null; then
    echo "error: code signing identity '$IDENTITY' was not found in the temporary keychain." >&2
    exit 1
  fi
fi

# Persist the keychain password only in the 0600 work dir so later steps
# can unlock the keychain. Do not print it.
printf '%s\n' "$KEYCHAIN_PASSWORD" > "$WORKDIR/keychain.pass"
chmod 600 "$WORKDIR/keychain.pass"

ENV_FILE="$WORKDIR/signing.env"
{
  printf 'SIRCHR_CODESIGN_IDENTITY=%q\n' "$IDENTITY"
  printf 'SIRCHR_CODESIGN_KEYCHAIN=%q\n' "$KEYCHAIN"
  printf 'SIRCHR_RELEASE_SIGNING_STATE=%q\n' "$STATE_FILE"
  printf 'SIRCHR_RELEASE_SIGNING_WORKDIR=%q\n' "$WORKDIR"
} > "$ENV_FILE"
chmod 600 "$ENV_FILE"

if [[ -n "${GITHUB_ENV:-}" ]]; then
  {
    echo "SIRCHR_CODESIGN_IDENTITY=$IDENTITY"
    echo "SIRCHR_CODESIGN_KEYCHAIN=$KEYCHAIN"
    echo "SIRCHR_RELEASE_SIGNING_STATE=$STATE_FILE"
    echo "SIRCHR_RELEASE_SIGNING_WORKDIR=$WORKDIR"
  } >> "$GITHUB_ENV"
fi

# Drop the decoded p12 as soon as it is imported.
rm -f "$P12_PATH"

trap - EXIT
echo "Imported release signing identity into a temporary keychain."
echo "SIRCHR_CODESIGN_IDENTITY=$IDENTITY"
echo "SIRCHR_CODESIGN_KEYCHAIN=$KEYCHAIN"
echo "SIRCHR_RELEASE_SIGNING_ENV=$ENV_FILE"
