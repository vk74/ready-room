#!/usr/bin/env bash
# version: 0.29.18
# Delete an unused non-system reference dictionary.
# File: reference-dictionary-delete.sh
#
# Changes in v0.29.18:
# - Initial script: DELETE /api/reference/dictionaries/:id (REF_DCT-SUC-003).
# - Refuses to run unless --confirm is present.

set -euo pipefail

die() {
  printf '%s\n' "reference-dictionary-delete: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: reference-dictionary-delete.sh --id <uuid> --confirm

DELETE /api/reference/dictionaries/:id
Success: 200 REF_DCT-SUC-003
Permission: reference:dictionaries:delete (delete:all).
A dictionary owner without that grant receives 403 AZN-ERR-403.

--confirm is required. Without it this script does not call the API.
A system dictionary or a dictionary still bound to a form version is
409 REF_DCT-ERR-006. After the row is gone, visibility ACL rows are removed.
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

DICTIONARY_ID=""
CONFIRM=0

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
    --confirm)
      CONFIRM=1
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

[[ -n "$DICTIONARY_ID" ]] || die "--id is required"
is_uuid "$DICTIONARY_ID" || die "dictionary id must be a UUID"
[[ "$CONFIRM" -eq 1 ]] || die "refusing to delete without --confirm"

printf '%s\n' "reference-dictionary-delete: warning: destructive — deletes dictionary ${DICTIONARY_ID} and its Visibility ACL rows" >&2

resolve_auth
bash "$AUTH_REQUEST_SCRIPT" DELETE "/api/reference/dictionaries/${DICTIONARY_ID}"
