#!/usr/bin/env bash
# version: 0.29.14
# Read one catalog service (GET /api/catalog/services/:serviceId).
# File: catalog-service-get.sh
#
# Changes in v0.29.14:
# - Initial script. serviceId is svc- plus 5 hex characters, or the row UUID.
# - Success code is CAT-SUC-005. This route does not require location_id.

set -euo pipefail

die() {
  printf '%s\n' "catalog-service-get: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: catalog-service-get.sh <service_id> [--language LANG]
       catalog-service-get.sh --help

GET /api/catalog/services/:serviceId
Success: 200 CAT-SUC-005

service_id is the public id svc- plus 5 hex characters, or the row UUID.
Section cards put the row UUID in service_id. The script sends the id in lowercase.
A maintenance status (planned_maintenance, emergency_maintenance) is readable.
Not visible is HTTP 404 CAT-ERR-001. The services module must be enabled.
EOF
}

resolve_auth() {
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  AUTH_REQUEST_SCRIPT="${REQUEST_SCRIPT:-}"
  if [[ -z "$AUTH_REQUEST_SCRIPT" ]]; then
    for candidate in \
      "${SCRIPT_DIR}/role-request.sh" \
      "${SCRIPT_DIR}/_lib/role-request.sh" \
      "${SCRIPT_DIR}/../../role-basic/scripts/role-request.sh"
    do
      if [[ -f "$candidate" ]]; then
        AUTH_REQUEST_SCRIPT="$candidate"
        break
      fi
    done
  fi
  [[ -n "$AUTH_REQUEST_SCRIPT" && -f "$AUTH_REQUEST_SCRIPT" ]] || die "cannot locate role-request.sh (set REQUEST_SCRIPT or restore scripts/_lib/)"
}

trim() {
  printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
}

require_service_ref() {
  local value
  value="$(printf '%s' "$(trim "$1")" | tr '[:upper:]' '[:lower:]')"
  if is_uuid "$value"; then
    [[ "$value" == "00000000-0000-0000-0000-000000000000" ]] && die "not a service id: $1"
    printf '%s' "$value"
    return 0
  fi
  if [[ "$value" =~ ^svc-[0-9a-f]{5}$ ]]; then
    printf '%s' "$value"
    return 0
  fi
  die "service id must be a UUID or svc- plus 5 hex characters: $1"
}

if [[ $# -eq 1 && ( "$1" == "--help" || "$1" == "-h" ) ]]; then
  usage
  exit 0
fi

SERVICE_ID=""
LANG_VALUE=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      die "--help must be the only argument"
      ;;
    --language)
      shift
      [[ $# -gt 0 ]] || die "missing value after --language"
      [[ -z "$LANG_VALUE" ]] || die "--language was given twice"
      LANG_VALUE="$(trim "$1")"
      [[ -n "$LANG_VALUE" ]] || die "--language is empty"
      ;;
    --*)
      die "unknown argument: $1"
      ;;
    *)
      [[ -z "$SERVICE_ID" ]] || die "unexpected argument: $1"
      SERVICE_ID="$(require_service_ref "$1")"
      ;;
  esac
  shift
done

[[ -n "$SERVICE_ID" ]] || { usage >&2; exit 1; }

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
resolve_auth

ENC_ID="$(printf '%s' "$SERVICE_ID" | jq -sRr @uri)"
PATH_PART="/api/catalog/services/${ENC_ID}"
if [[ -n "$LANG_VALUE" ]]; then
  ENC_LANG="$(printf '%s' "$LANG_VALUE" | jq -sRr @uri)"
  PATH_PART="${PATH_PART}?language=${ENC_LANG}"
fi
bash "$AUTH_REQUEST_SCRIPT" GET "$PATH_PART"
