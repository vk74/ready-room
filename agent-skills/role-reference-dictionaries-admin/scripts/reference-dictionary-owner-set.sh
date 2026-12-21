#!/usr/bin/env bash
# version: 0.29.18
# Assign a new owner to a reference dictionary.
# File: reference-dictionary-owner-set.sh
#
# Changes in v0.29.18:
# - Initial script: PUT /api/reference/dictionaries/:id/owner (REF_DCT-SUC-004).
# - Owner cannot be cleared. ownerId or ownerUsername is required.

set -euo pipefail

die() {
  printf '%s\n' "reference-dictionary-owner-set: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: reference-dictionary-owner-set.sh --id <uuid> --owner-id <uuid>
       reference-dictionary-owner-set.sh --id <uuid> --owner-username <name>

PUT /api/reference/dictionaries/:id/owner
Success: 200 REF_DCT-SUC-004
Permission: reference:dictionaries:change_owner (change_owner:all).
A dictionary owner without that grant receives 403 AZN-ERR-403.

Body is camelCase: ownerId or ownerUsername. One of them is required.
The handler cannot clear the owner. --clear-owner is rejected here.
A missing user is 400 REF_DCT-ERR-003. A missing dictionary is 404 REF_DCT-ERR-002.
EOF
}

resolve_auth() {
  local script_dir candidate
  script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  AUTH_REQUEST_SCRIPT="${REQUEST_SCRIPT:-}"
  if [[ -z "$AUTH_REQUEST_SCRIPT" ]]; then
    for candidate in "${script_dir}/_lib/role-request.sh" "${script_dir}/../../role-basic/scripts/role-request.sh"; do
      if [[ -f "$candidate" ]]; then
        AUTH_REQUEST_SCRIPT="$candidate"
        break
      fi
    done
  fi
  [[ -n "$AUTH_REQUEST_SCRIPT" && -f "$AUTH_REQUEST_SCRIPT" ]] || die "cannot locate role-request.sh (set REQUEST_SCRIPT or restore scripts/_lib/)"
}

trim_text() {
  printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
}

if [[ $# -eq 1 && ( "$1" == "--help" || "$1" == "-h" ) ]]; then
  usage
  exit 0
fi

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

DICTIONARY_ID=""
OWNER_ID=""
OWNER_USERNAME=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      die "--help does not take other arguments"
      ;;
    --id)
      shift
      [[ $# -gt 0 ]] || die "missing value after --id"
      DICTIONARY_ID="$(trim_text "$1")"
      ;;
    --owner-id)
      shift
      [[ $# -gt 0 ]] || die "missing value after --owner-id"
      OWNER_ID="$(trim_text "$1")"
      ;;
    --owner-username)
      shift
      [[ $# -gt 0 ]] || die "missing value after --owner-username"
      OWNER_USERNAME="$(trim_text "$1")"
      ;;
    --clear-owner)
      die "PUT /api/reference/dictionaries/:id/owner cannot clear the owner; ownerId or ownerUsername is required"
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

[[ -n "$DICTIONARY_ID" ]] || die "--id is required"
is_uuid "$DICTIONARY_ID" || die "dictionary id must be a UUID"
if [[ -n "$OWNER_ID" && -n "$OWNER_USERNAME" ]]; then
  die "use --owner-id or --owner-username, not both"
fi
if [[ -z "$OWNER_ID" && -z "$OWNER_USERNAME" ]]; then
  die "provide --owner-id or --owner-username"
fi
if [[ -n "$OWNER_ID" ]]; then
  is_uuid "$OWNER_ID" || die "--owner-id must be a UUID"
fi

if [[ -n "$OWNER_ID" ]]; then
  REQUEST_BODY="$(jq -cn --arg ownerId "$OWNER_ID" '{ownerId: $ownerId}')"
else
  REQUEST_BODY="$(jq -cn --arg ownerUsername "$OWNER_USERNAME" '{ownerUsername: $ownerUsername}')"
fi

resolve_auth
printf '%s' "$REQUEST_BODY" | bash "$AUTH_REQUEST_SCRIPT" PUT "/api/reference/dictionaries/${DICTIONARY_ID}/owner" \
  -H "Content-Type: application/json" \
  --data-stdin
