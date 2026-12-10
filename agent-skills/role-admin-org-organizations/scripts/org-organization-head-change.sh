#!/usr/bin/env bash
# version: 0.29.7
# Change an organization hierarchy head (PUT /api/admin/org/organization/:id/head).
# File: org-organization-head-change.sh
#
# Changes in v0.29.7:
# - Initial script: PUT /api/admin/org/organization/:id/head with {"new_head_id":"..."}.

set -euo pipefail

die() {
  echo "org-organization-head-change: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-organization-head-change.sh <org_uuid> <new_head_uuid>

PUT /api/admin/org/organization/<org_uuid>/head
Success code: ADM_ORG-SUC-038
Permission: adminOrg:organizations:change_head, or adminOrg:users:transfer_root
for the system organization.

Body: {"new_head_id":"<user uuid>"}
The field name is snake_case. The second argument is a user id, not another
organization id.

The new head must already be a standard member of this organization. A bot, a
system account, a missing user, or a user who is not staff here is
ADM_ORG-ERR-046. An external head leave that is blocked is ADM_ORG-ERR-045.
A system-organization change that would not leave exactly one standard staff
root is ADM_ORG-ERR-033.

PUT /organization/:id does not change the head. Read is_system with
org-organization-get.sh first. An organization operator cannot change the
system organization head.
EOF
}

usage() {
  print_usage
  exit 0
}

resolve_request() {
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  AUTH_REQUEST_SCRIPT="${REQUEST_SCRIPT:-}"
  if [[ -z "$AUTH_REQUEST_SCRIPT" ]]; then
    local candidate
    for candidate in "${SCRIPT_DIR}/_lib/role-request.sh" "${SCRIPT_DIR}/../../role-basic/scripts/role-request.sh"; do
      if [[ -f "$candidate" ]]; then
        AUTH_REQUEST_SCRIPT="$candidate"
        break
      fi
    done
  fi
  [[ -n "$AUTH_REQUEST_SCRIPT" && -f "$AUTH_REQUEST_SCRIPT" ]] || die "cannot locate role-request.sh (set REQUEST_SCRIPT or restore scripts/_lib/)"
}

trim() {
  printf '%s' "$1" | xargs
}

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
}

if [[ $# -eq 1 ]]; then
  case "$1" in
    --help|-h) usage ;;
  esac
fi

if [[ $# -ne 2 ]]; then
  print_usage >&2
  die "expected an organization UUID and a new head user UUID"
fi

ORG_ID="$(printf '%s' "$(trim "$1")" | tr '[:upper:]' '[:lower:]')"
NEW_HEAD_ID="$(printf '%s' "$(trim "$2")" | tr '[:upper:]' '[:lower:]')"
is_uuid "$ORG_ID" || die "organization id is not a UUID: ${ORG_ID}"
is_uuid "$NEW_HEAD_ID" || die "new head id is not a UUID: ${NEW_HEAD_ID}"

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
resolve_request

REQUEST_BODY="$(jq -nc --arg id "$NEW_HEAD_ID" '{new_head_id: $id}')"

printf '%s' "$REQUEST_BODY" | bash "$AUTH_REQUEST_SCRIPT" PUT "/api/admin/org/organization/${ORG_ID}/head" \
  -H "Content-Type: application/json" \
  --data-binary @-
