#!/usr/bin/env bash
# version: 0.29.14
# List selectable location region item ids (GET /api/auth/location/regions).
# File: auth-location-regions.sh
#
# Changes in v0.29.14:
# - Initial script. Success code is LOC-SUC-001. data.regions holds selectable item UUIDs. data.dictionary is the regions dictionary, or null when it is missing.

set -euo pipefail

die() {
  echo "auth-location-regions: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: auth-location-regions.sh
       auth-location-regions.sh --help

GET /api/auth/location/regions
Success: 200 LOC-SUC-001
data.regions is the selectable region item UUIDs.
data.dictionary is the regions dictionary, or null when that dictionary is missing.
Pick an update id from data.regions. A standard account and a bot may both call this route.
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
bash "$AUTH_REQUEST_SCRIPT" GET /api/auth/location/regions
