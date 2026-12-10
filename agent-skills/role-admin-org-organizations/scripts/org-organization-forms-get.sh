#!/usr/bin/env bash
# version: 0.29.7
# Read regional organization form context (GET /api/admin/org/organization-forms).
# File: org-organization-forms-get.sh
#
# Changes in v0.29.7:
# - Initial script: GET /api/admin/org/organization-forms.

set -euo pipefail

die() {
  echo "org-organization-forms-get: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-organization-forms-get.sh

GET /api/admin/org/organization-forms
Success code: ADM_ORG-SUC-032
Permission: adminOrg:organizations:read

Returns data.regions, data.active_forms, and data.default_definition.
Pick regionId and custom answers from the active form for that region before
create. Form field keys are snake_case. The create body is camelCase
(orgName, orgStatus, regionId, address, contactEmail, contactPhone, website,
notes, answers). Do not POST the response document.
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

if [[ $# -eq 1 ]]; then
  case "$1" in
    --help|-h) usage ;;
  esac
fi

if [[ $# -ne 0 ]]; then
  die "unexpected argument: $1 (this command takes no arguments)"
fi

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
resolve_request

bash "$AUTH_REQUEST_SCRIPT" GET "/api/admin/org/organization-forms"
