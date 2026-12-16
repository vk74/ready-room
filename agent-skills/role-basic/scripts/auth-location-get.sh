#!/usr/bin/env bash
# version: 0.29.14
# Read the caller's location_id (GET /api/auth/location).
# File: auth-location-get.sh
#
# Changes in v0.29.14:
# - Initial script. Success code is LOC-SUC-001. data.location is a region item UUID, or null when it is unset.

set -euo pipefail

die() {
  echo "auth-location-get: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: auth-location-get.sh
       auth-location-get.sh --help

GET /api/auth/location
Success: 200 LOC-SUC-001
data.location is the caller's region item UUID, or null when location_id is unset.
A standard account and a bot may both read their own location.
Catalog endpoints return HTTP 428 CAT-ERR-002 until location_id resolves to a regions-dictionary item.
EOF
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

if [[ $# -eq 1 ]]; then
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
  esac
fi
[[ $# -eq 0 ]] || { usage >&2; exit 1; }

resolve_auth
bash "$AUTH_REQUEST_SCRIPT" GET /api/auth/location
