#!/usr/bin/env bash
# version: 0.29.7
# Load one organization group (GET /api/admin/org/group/<group_uuid>).
# File: org-group-get.sh
#
# Changes in v0.29.7:
# - Initial script: GET /api/admin/org/group/<group_uuid>.

set -euo pipefail

die() {
  printf '%s\n' "org-group-get: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-group-get.sh <group_uuid>

GET /api/admin/org/group/<group_uuid>
Success code: ADM_ORG-SUC-010
Permission: adminOrg:groups:read:all

A missing group is HTTP 404 ADM_ORG-ERR-002. A non-UUID is refused here.
The payload uses group_created_at (not the list field created_at) and includes
group_owner, owner_username, is_system, group_description, and group_email.
display_name and max_members are not on this payload. Read the list for
display_name and the active member count.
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
if [[ ! "$GROUP_ID" =~ ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$ ]]; then
  die "not a UUID: ${GROUP_ID}"
fi

resolve_auth
bash "$AUTH_REQUEST_SCRIPT" GET "/api/admin/org/group/${GROUP_ID}"
