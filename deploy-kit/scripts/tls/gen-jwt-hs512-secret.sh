#!/usr/bin/env bash
#
# Version: 0.29.24
# Purpose: Generate an HS512 keyring for JWT access-token signing.
# Deployment file: gen-jwt-hs512-secret.sh
# Logic: Writes <out_dir>/<out_file> (default jwt_secret.json) with mode 600 as
#   {"current":{"kid":"<16 hex>","secret":"<base64 of 64 random bytes>"},"previous":null}.
#   The file is written through a temporary file and moved into place, so an
#   existing keyring is replaced atomically. install.sh and update phase 4 mount
#   the result in the backend as a Podman secret.
# Usage: gen-jwt-hs512-secret.sh <out_dir> [out_file]
# Exit codes: 0 success; 1 bad arguments, missing openssl, or generation failure.
#
# Changes in v0.29.24:
# - Initial HS512 keyring generator. Replaces gen-jwt-rs256-keypair.sh.
#

set -euo pipefail

OUT_DIR="${1:?usage: gen-jwt-hs512-secret.sh <out_dir> [out_file]}"
OUT_FILE="${2:-jwt_secret.json}"

if ! command -v openssl >/dev/null 2>&1; then
  echo "ERROR: openssl not found." >&2
  exit 1
fi

SECRET="$(openssl rand -base64 64 | tr -d '\n')"
KID="$(openssl rand -hex 8)"

# 64 bytes encode to 88 base64 characters.
if [[ "${#SECRET}" -ne 88 || ! "${KID}" =~ ^[0-9a-f]{16}$ ]]; then
  echo "ERROR: failed to generate JWT secret material." >&2
  exit 1
fi

mkdir -p "${OUT_DIR}"
umask 077
TMP_FILE="$(mktemp "${OUT_DIR}/.jwt-secret.XXXXXX")"
trap 'rm -f "${TMP_FILE}"' EXIT

printf '{"current":{"kid":"%s","secret":"%s"},"previous":null}\n' "${KID}" "${SECRET}" > "${TMP_FILE}"
chmod 600 "${TMP_FILE}"
mv -f "${TMP_FILE}" "${OUT_DIR}/${OUT_FILE}"

echo "OK: generated ${OUT_DIR}/${OUT_FILE}"
