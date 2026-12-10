#!/usr/bin/env bash
# version: 0.29.7
# Load one organization (GET /api/admin/org/organization/:id).
# File: org-organization-get.sh
#
# Changes in v0.29.7:
# - Initial script: GET /api/admin/org/organization/:id.

set -euo pipefail

die() {
  echo "org-organization-get: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-organization-get.sh <org_uuid>

GET /api/admin/org/organization/<org_uuid>
Success code: ADM_ORG-SUC-023
Permission: adminOrg:organizations:read

Response data.organization is snake_case, including is_system, head_user_id,
form_version_id, active_form_version_id, and has_newer_form_version.
Do not send those keys to create or update. Write names are camelCase.
Read is_system before update, delete, staff changes, or a head change.
A missing organization is ADM_ORG-ERR-012.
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

if [[ $# -ne 1 ]]; then
  print_usage >&2
  die "expected one organization UUID"
fi

ORG_ID="$(printf '%s' "$(trim "$1")" | tr '[:upper:]' '[:lower:]')"
is_uuid "$ORG_ID" || die "not a UUID: ${ORG_ID}"

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
resolve_request

bash "$AUTH_REQUEST_SCRIPT" GET "/api/admin/org/organization/${ORG_ID}"
