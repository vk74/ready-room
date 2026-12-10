#!/usr/bin/env bash
# version: 0.29.7
# Apply one bulk command to many accounts (POST /api/admin/org/users/bulk).
# File: org-users-bulk.sh
#
# Changes in v0.29.7:
# - Initial script: POST /api/admin/org/users/bulk from a JSON file or stdin.
# - Checks command, user_ids (1..100 unique), and group_ids (1..10) before sending.

set -euo pipefail

die() {
  echo "org-users-bulk: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-users-bulk.sh <payload.json>
       org-users-bulk.sh -

POST /api/admin/org/users/bulk
Success code: ADM_ORG-SUC-033
Permission: one of users:update, users:manage_status, bots:update,
bots:manage_status, users:manage_groups, users:manage_roles.
The command then narrows that set. See references/api-contract.md.
Content-Type: application/json

command is one of: status, manager, add_groups, remove_groups, organization,
expiration.
user_ids is 1..100 unique UUIDs.
add_groups and remove_groups also require group_ids of length 1..10.
status requires account_status.
manager requires manager_user_id (null clears).
organization requires organization_id (null clears).
expiration requires expires_at (null clears).
Omitting the command field is VAL-ERR-001, not a preserve.

An accepted body returns HTTP 200 even when some rows fail. Read
data.total_errors and data.errors[].code. There is no wildcard.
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

# Check command, user_ids, and the fields that command requires. Do not print the body.
validate_bulk_payload() {
  printf '%s' "$PAYLOAD" | jq -e '
    def is_uuid:
      type == "string"
      and test("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$");
    def statuses:
      ["active", "disabled", "requires_user_action", "expired", "pending", "awaiting_activation"];
    type == "object"
    and (.command | . == "status" or . == "manager" or . == "add_groups" or . == "remove_groups" or . == "organization" or . == "expiration")
    and (.user_ids | type == "array" and all(is_uuid) and (unique | length) >= 1 and (unique | length) <= 100)
    and (
      if .command == "status" then
        (.account_status | type == "string" and (statuses | index(.) != null))
      elif .command == "manager" then
        has("manager_user_id") and (.manager_user_id == null or (.manager_user_id | is_uuid))
      elif .command == "organization" then
        has("organization_id") and (.organization_id == null or (.organization_id | is_uuid))
      elif .command == "expiration" then
        has("expires_at") and (.expires_at == null or ((.expires_at | type) == "string" and (.expires_at | length) > 0))
      else
        (.group_ids | type == "array" and length >= 1 and length <= 10 and all(is_uuid))
      end
    )
  ' >/dev/null 2>&1 || die "payload must have command (status|manager|add_groups|remove_groups|organization|expiration), user_ids (1..100 unique UUIDs), and the fields that command requires"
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

if [[ "$1" == "-" ]]; then
  PAYLOAD="$(cat)"
else
  [[ -f "$1" ]] || die "payload file not found: $1"
  PAYLOAD="$(cat -- "$1")"
fi
[[ -n "$PAYLOAD" ]] || die "payload is empty"
validate_bulk_payload
resolve_request

printf '%s' "$PAYLOAD" | bash "$AUTH_REQUEST_SCRIPT" POST "/api/admin/org/users/bulk" \
  -H "Content-Type: application/json" \
  --data-binary @-
