#!/usr/bin/env bash
# version: 0.29.14
# Set the caller's location_id (POST /api/auth/location/update).
# File: auth-location-update.sh
#
# Changes in v0.29.14:
# - Initial script. Validates the region item UUID, then sends {"location":"<uuid>"} with Content-Type application/json through --data-stdin. Success code is LOC-SUC-001.

set -euo pipefail

die() {
  echo "auth-location-update: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: auth-location-update.sh <region_item_uuid>
       auth-location-update.sh --help

POST /api/auth/location/update
Content-Type: application/json
Body: {"location":"<uuid>"}
Success: 200 LOC-SUC-001
data.location is the stored region item UUID.

The UUID is checked before the request. It must be one of data.regions from
auth-location-regions.sh. An empty, unknown, or non-selectable value is
HTTP 400 VAL-ERR-400. A standard account and a bot may both set their own
location_id. Catalog endpoints return HTTP 428 CAT-ERR-002 until location_id
resolves to a regions-dictionary item.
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

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
}

if [[ $# -ge 1 ]]; then
  case "$1" in
    --help|-h)
      if [[ $# -ne 1 ]]; then
        die "--help does not take other arguments"
      fi
      usage
      exit 0
      ;;
  esac
fi
[[ $# -eq 1 ]] || { usage >&2; exit 1; }

REGION_ID="$(printf '%s' "$1" | xargs)"
is_uuid "$REGION_ID" || die "region item id must be a UUID"

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
BODY="$(jq -n --arg location "$REGION_ID" '{location: $location}')"

resolve_auth
printf '%s' "$BODY" | bash "$AUTH_REQUEST_SCRIPT" POST /api/auth/location/update \
  -H "Content-Type: application/json" \
  --data-stdin
