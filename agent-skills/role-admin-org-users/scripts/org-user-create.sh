#!/usr/bin/env bash
# version: 0.29.7
# Create a standard account (POST /api/admin/org/user).
# File: org-user-create.sh
#
# Changes in v0.29.7:
# - Initial script: POST /api/admin/org/user from a JSON file or stdin.
# - The password stays inside the JSON body and is never a command argument.

set -euo pipefail

die() {
  echo "org-user-create: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-user-create.sh <payload.json>
       org-user-create.sh -

POST /api/admin/org/user
Success code: ADM_ORG-SUC-001
Permission: adminOrg:users:create (stored key adminOrg:users:create:all)
Content-Type: application/json

Creates account_type=standard. Required JSON fields: username, email,
password, first_name, last_name, account_status.
Optional: middle_name, mobile_phone, gender (m, f, or n), is_staff,
manager_user_id, organization_id, answers, expires_at.

Put password in the JSON file or on stdin. Do not pass it as a shell argument.
The script does not print the body.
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
if [[ $# -ne 1 ]]; then
  print_usage >&2
  die "pass a JSON file or - for stdin"
fi

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
read_json_object "$1"
resolve_request

printf '%s' "$PAYLOAD" | bash "$AUTH_REQUEST_SCRIPT" POST "/api/admin/org/user" \
  -H "Content-Type: application/json" \
  --data-binary @-
