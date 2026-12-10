#!/usr/bin/env bash
# version: 0.29.7
# Delete one organization group by UUID (DELETE /api/admin/org/group/<group_uuid>).
# File: org-group-delete.sh
#
# Changes in v0.29.7:
# - Initial script: DELETE /api/admin/org/group/<group_uuid>. Refuses a wildcard.

set -euo pipefail

die() {
  printf '%s\n' "org-group-delete: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-group-delete.sh <group_uuid>

DESTRUCTIVE. Deletes the named group. There is no undo and no wildcard
(do not pass * or all). Membership rows cascade with the group. The group
publishes groups.group.deleted. Each active member publishes
users.user.removed_from_group or users.bot.removed_from_group. Confirm the
id with org-group-get.sh before calling this script.

DELETE /api/admin/org/group/<group_uuid>
Success code: ADM_ORG-SUC-011
Permission: adminOrg:groups:delete:all

A system group (is_system true), including sysadmins and every role.* group,
is refused by the server with HTTP 403 ADM_ORG-ERR-004. A missing group is
HTTP 404 ADM_ORG-ERR-002. This script sends one explicit UUID.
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

for arg in "$@"; do
  case "$arg" in
    --help|-h)
      print_usage
      exit 0
      ;;
  esac
done

[[ $# -eq 1 ]] || die "expected one group UUID"

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

GROUP_ID="$(printf '%s' "$1" | xargs | tr '[:upper:]' '[:lower:]')"
[[ -n "$GROUP_ID" ]] || die "empty UUID argument"
if [[ "$GROUP_ID" == "all" || "$GROUP_ID" == "*" ]]; then
  die "refusing '${GROUP_ID}': pass one explicit group UUID, not a wildcard or all"
fi
if [[ ! "$GROUP_ID" =~ ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$ ]]; then
  die "not a UUID: ${GROUP_ID}"
fi

resolve_auth
bash "$AUTH_REQUEST_SCRIPT" DELETE "/api/admin/org/group/${GROUP_ID}"
