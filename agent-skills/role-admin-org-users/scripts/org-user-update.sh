#!/usr/bin/env bash
# version: 0.29.7
# Update one standard or system account (PUT /api/admin/org/user/<uuid>).
# File: org-user-update.sh
#
# Changes in v0.29.7:
# - Initial script: PUT /api/admin/org/user/<user_uuid> from a JSON file or stdin.
# - Sends the body unchanged so omitted keys stay omitted and JSON null stays null.

set -euo pipefail

die() {
  echo "org-user-update: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-user-update.sh <user_uuid> <payload.json>
       org-user-update.sh <user_uuid> -

PUT /api/admin/org/user/<user_uuid>
Success code: ADM_ORG-SUC-002 (data is omitted)
Permission: adminOrg:users:update or adminOrg:users:manage_status
Content-Type: application/json

Partial update. Omitted keys are preserved. manager_user_id and
organization_id use three-way JSON: omitted preserves, null clears, a UUID sets.
expires_at is the same: a present null clears it. replaceExisting is camelCase.
Status-only bodies are allowed with users:manage_status. Other fields need
users:update. The script does not print the body.
EOF
}

# Locate role-request.sh: REQUEST_SCRIPT, vendored _lib, then the monorepo role-basic copy.
resolve_request() {
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  AUTH_REQUEST_SCRIPT="${REQUEST_SCRIPT:-}"
  if [[ -z "$AUTH_REQUEST_SCRIPT" ]]; then
    for candidate in "${SCRIPT_DIR}/_lib/role-request.sh" "${SCRIPT_DIR}/../../role-basic/scripts/role-request.sh"; do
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

# Read a JSON object from a file path or from stdin when the source is "-".
read_json_object() {
  local src="$1"
  if [[ "$src" == "-" ]]; then
    PAYLOAD="$(cat)"
  else
    [[ -f "$src" ]] || die "payload file not found: ${src}"
    PAYLOAD="$(cat -- "$src")"
  fi
  [[ -n "$PAYLOAD" ]] || die "payload is empty"
  printf '%s' "$PAYLOAD" | jq -e 'type == "object"' >/dev/null 2>&1 || die "payload must be a JSON object"
}

if [[ $# -eq 1 ]]; then
  case "$1" in
    --help|-h)
      print_usage
      exit 0
      ;;
  esac
fi
if [[ $# -ne 2 ]]; then
  print_usage >&2
  die "expected <user_uuid> and a JSON file or -"
fi
case "$1" in
  --help|-h) die "--help does not take other arguments" ;;
esac

USER_ID="$(printf '%s' "$1" | xargs | tr '[:upper:]' '[:lower:]')"
is_uuid "$USER_ID" || die "user uuid must be a UUID"

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
read_json_object "$2"
resolve_request

printf '%s' "$PAYLOAD" | bash "$AUTH_REQUEST_SCRIPT" PUT "/api/admin/org/user/${USER_ID}" \
  -H "Content-Type: application/json" \
  --data-binary @-
