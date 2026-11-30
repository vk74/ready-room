#!/usr/bin/env bash
# version: 0.28.13
# Read one reference dictionary and its items (GET /api/reference/dictionaries/:id/items).
# File: reference-dictionary-items.sh
#
# Changes in v0.28.13:
# - Initial script. Success code is REF_DCT-SUC-008. Items include inactive rows; filter is_active when needed.

set -euo pipefail

die() {
  echo "reference-dictionary-items: $*" >&2
  exit 1
}

usage() {
  echo "Usage: reference-dictionary-items.sh <dictionary_uuid>" >&2
  exit 1
}

resolve_auth() {
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  AUTH_REQUEST_SCRIPT="${REQUEST_SCRIPT:-}"
  if [[ -z "$AUTH_REQUEST_SCRIPT" ]]; then
    for candidate in "${SCRIPT_DIR}/role-request.sh" "${SCRIPT_DIR}/_lib/role-request.sh"; do
      if [[ -f "$candidate" ]]; then
        AUTH_REQUEST_SCRIPT="$candidate"
        break
      fi
    done
  fi
  [[ -n "$AUTH_REQUEST_SCRIPT" && -f "$AUTH_REQUEST_SCRIPT" ]] || die "cannot locate role-request.sh (set REQUEST_SCRIPT or restore scripts/_lib/)"
}

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
}

[[ $# -eq 1 ]] || usage
case "$1" in
  --help|-h) usage ;;
esac
DICTIONARY_ID="$(printf '%s' "$1" | xargs)"
is_uuid "$DICTIONARY_ID" || die "dictionary id must be a UUID"

resolve_auth
bash "$AUTH_REQUEST_SCRIPT" GET "/api/reference/dictionaries/${DICTIONARY_ID}/items"
