#!/usr/bin/env bash
# version: 0.29.7
# Change the owner of one group (PUT /api/admin/org/group/<group_uuid>/owner).
# File: org-group-owner-change.sh
#
# Changes in v0.29.7:
# - Initial script: PUT /api/admin/org/group/<group_uuid>/owner with {"new_owner_id":"<uuid>"}.

set -euo pipefail

die() {
  printf '%s\n' "org-group-owner-change: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-group-owner-change.sh <group_uuid> <new_owner_uuid>

PUT /api/admin/org/group/<group_uuid>/owner
Success code: ADM_ORG-SUC-008
Route permission: adminOrg:groups:change_owner or adminOrg:groups:manage_system.
A regular group then requires adminOrg:groups:change_owner. A system group
requires adminOrg:groups:manage_system. The sysadmins group also requires the
caller to be an active member of the active sysadmins group (ADM_ORG-ERR-037).

Body: {"new_owner_id":"<uuid>"}. * and all are refused here.

A regular-group owner must exist and must not be a bot (a bot is
ADM_ORG-ERR-001; a missing user is ADM_ORG-ERR-005). When AdminOrgMgmt
add.only.active.users.to.groups is boolean true, that owner must be active
(ADM_ORG-ERR-009). The new owner is inserted as a member when not already
one, which can return ADM_ORG-ERR-018 when the group is full.

A system-group owner must be an active standard staff user (ADM_ORG-ERR-047).
For sysadmins, that user must also be an active member. A system-group owner
change does not insert a membership row. Find candidates with
org-group-search-users.sh; that search does not apply the owner rules.
EOF
}

resolve_auth() {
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
  [[ "$1" =~ ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$ ]]
}

refuse_wildcard() {
  if [[ "$1" == "all" || "$1" == "*" ]]; then
    die "refusing '${1}': pass explicit UUIDs, not a wildcard or all"
  fi
}

for arg in "$@"; do
  case "$arg" in
    --help|-h)
      print_usage
      exit 0
      ;;
  esac
done

[[ $# -eq 2 ]] || die "expected a group UUID and a new owner UUID"

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

GROUP_ID="$(printf '%s' "$1" | xargs | tr '[:upper:]' '[:lower:]')"
OWNER_ID="$(printf '%s' "$2" | xargs | tr '[:upper:]' '[:lower:]')"
[[ -n "$GROUP_ID" && -n "$OWNER_ID" ]] || die "empty UUID argument"
refuse_wildcard "$GROUP_ID"
refuse_wildcard "$OWNER_ID"
is_uuid "$GROUP_ID" || die "group id is not a UUID: ${GROUP_ID}"
is_uuid "$OWNER_ID" || die "new owner id is not a UUID: ${OWNER_ID}"

REQUEST_BODY="$(jq -n --arg id "$OWNER_ID" '{new_owner_id: $id}')"

resolve_auth
printf '%s' "$REQUEST_BODY" | bash "$AUTH_REQUEST_SCRIPT" PUT "/api/admin/org/group/${GROUP_ID}/owner" \
  -H "Content-Type: application/json" \
  --data-binary @-
