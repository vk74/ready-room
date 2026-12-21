#!/usr/bin/env bash
# version: 0.29.18
# Fetch reference_dictionary Visibility ACL for the read action.
# File: reference-dictionary-acl-get.sh
#
# Changes in v0.29.18:
# - Initial script: GET /api/core/visibility/fetch for entity_type
#   reference_dictionary, action read (VIS-SUC-001).

set -euo pipefail

die() {
  printf '%s\n' "reference-dictionary-acl-get: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: reference-dictionary-acl-get.sh --id <uuid>

GET /api/core/visibility/fetch
Success: 200 VIS-SUC-001
Query: entity_type=reference_dictionary, entity_id=<uuid>, action=read.

Requires the dictionary owner or reference:dictionaries:manage_acl:all.
reference:dictionaries:read:all does not grant ACL fetch.
A missing dictionary is 404 VIS-ERR-404.
A caller who cannot manage this ACL is 403 AZN-ERR-403.

Response names are snake_case: audience, allowed_groups, allowed_users,
denied_groups, denied_users. Users are usernames. Groups are group names.
Allowed audiences for reference_dictionary read: custom, staff, registered.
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

is_nil_uuid() {
  local lower
  lower="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
  [[ "$lower" == "00000000-0000-0000-0000-000000000000" ]]
}

if [[ $# -eq 1 && ( "$1" == "--help" || "$1" == "-h" ) ]]; then
  usage
  exit 0
fi

DICTIONARY_ID=""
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
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

[[ -n "$DICTIONARY_ID" ]] || die "--id is required"
is_uuid "$DICTIONARY_ID" || die "dictionary id must be a UUID"
is_nil_uuid "$DICTIONARY_ID" && die "dictionary id must be a non-nil UUID"

resolve_auth
bash "$AUTH_REQUEST_SCRIPT" GET /api/core/visibility/fetch \
  --get \
  --data-urlencode "entity_id=${DICTIONARY_ID}" \
  --data-urlencode "entity_type=reference_dictionary" \
  --data-urlencode "action=read"
